import AppKit

protocol AccessibilityMonitorDelegate: AnyObject {
    func focusedElementChanged(frame: NSRect?)
}

class AccessibilityMonitor {
    weak var delegate: AccessibilityMonitorDelegate?
    private var observer: AXObserver?
    private var lastFocusedElement: AXUIElement?
    private var eventMonitors: [Any] = []
    
    init() {
        checkPermissions()
        setupSystemWideObserver()
    }
    
    func checkPermissions() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
    
    private func setupSystemWideObserver() {
        // Monitor workspace for active app changes
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateFocusedElement()
        }
        
        if let mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self?.updateFocusedElement(forceNotify: true)
            }
        }) {
            eventMonitors.append(mouseMonitor)
        }

    }
    
    func updateFocusedElement(forceNotify: Bool = false) {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedElement)
        
        guard result == .success, let element = focusedElement as! AXUIElement? else {
            if forceNotify || lastFocusedElement != nil || lastFrame != nil {
                lastFocusedElement = nil
                lastFrame = nil
                delegate?.focusedElementChanged(frame: nil)
            }
            return
        }
        
        let frame = getCaretFrame(element) ?? getTextInputFallbackFrame(element)

        if forceNotify || frame != lastFrame {
            lastFocusedElement = element
            lastFrame = frame
            delegate?.focusedElementChanged(frame: frame)
        }
    }
    
    private var lastFrame: NSRect?
    
    func getCaretFrame(_ element: AXUIElement) -> NSRect? {
        if let rect = getWebCaretFrame(element) {
            return rect
        }

        return getNativeCaretFrame(element)
    }

    private func getWebCaretFrame(_ element: AXUIElement) -> NSRect? {
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, &rangeValue) == .success,
              let rangeValue else {
            return nil
        }

        var rectValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, "AXBoundsForTextMarkerRange" as CFString, rangeValue, &rectValue) == .success,
              let rectValue else {
            return nil
        }

        var rect = CGRect.zero
        guard AXValueGetValue(rectValue as! AXValue, .cgRect, &rect),
              rect.height > 0,
              rect != .zero else {
            return nil
        }

        return convertToCocoaCoords(rect)
    }

    private func getNativeCaretFrame(_ element: AXUIElement) -> NSRect? {
        var rangeValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success {
            var rectValue: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue!, &rectValue) == .success {
                var rect = CGRect.zero
                if AXValueGetValue(rectValue as! AXValue, .cgRect, &rect) {
                    guard rect.height > 0, rect != .zero else {
                        return nil
                    }

                    return convertToCocoaCoords(rect)
                }
            }
        }

        return nil
    }

    private func getTextInputFallbackFrame(_ element: AXUIElement) -> NSRect? {
        guard isTextInputElement(element), let frame = getElementFrame(element) else {
            return nil
        }

        return caretLikeFrame(in: frame)
    }

    private func isTextInputElement(_ element: AXUIElement) -> Bool {
        guard let role = stringAttribute(kAXRoleAttribute, of: element) else {
            return false
        }

        let textRoles = [
            kAXTextAreaRole as String,
            kAXTextFieldRole as String,
            kAXComboBoxRole as String
        ]

        guard textRoles.contains(role) else {
            return false
        }

        return supportsSelectedTextRange(element)
    }

    private func supportsSelectedTextRange(_ element: AXUIElement) -> Bool {
        var rangeValue: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success
    }

    private func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }

        return value as? String
    }

    private func getElementFrame(_ element: AXUIElement) -> NSRect? {
        if let parent = parentScrollArea(of: element), let parentFrame = getOwnFrame(parent) {
            return parentFrame
        }

        return getOwnFrame(element)
    }

    private func parentScrollArea(of element: AXUIElement) -> AXUIElement? {
        var parentRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parentRef) == .success,
              let parent = parentRef as! AXUIElement?,
              stringAttribute(kAXRoleAttribute, of: parent) == kAXScrollAreaRole as String else {
            return nil
        }

        return parent
    }

    private func getOwnFrame(_ element: AXUIElement) -> NSRect? {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?

        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionValue = positionRef,
              let sizeValue = sizeRef else {
            return nil
        }

        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size),
              size.width > 0,
              size.height > 0 else {
            return nil
        }

        return convertToCocoaCoords(CGRect(origin: position, size: size))
    }

    private func caretLikeFrame(in elementFrame: NSRect) -> NSRect? {
        guard elementFrame.width <= 1600, elementFrame.height <= 240 else {
            return nil
        }

        let insetX = min(max(elementFrame.width * 0.02, 6), 16)
        let caretHeight = min(max(elementFrame.height * 0.7, 16), 28)
        let caretY = elementFrame.midY - caretHeight / 2
        return NSRect(x: elementFrame.minX + insetX, y: caretY, width: 1, height: caretHeight)
    }
    
    private func convertToCocoaCoords(_ rect: CGRect) -> NSRect {
        Self.convertAXRectToCocoa(rect, screens: NSScreen.screens)
    }

    static func convertAXRectToCocoa(_ rect: CGRect, screens: [NSScreen]) -> NSRect {
        let fallbackHeight = screens.first?.frame.height ?? 0
        let displayScreens = screens.compactMap { screen -> (screen: NSScreen, bounds: CGRect)? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }

            let bounds = CGDisplayBounds(CGDirectDisplayID(number.uint32Value))
            return (screen, bounds)
        }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        if let match = displayScreens.first(where: { $0.bounds.contains(center) }) {
            return NSRect(
                x: match.screen.frame.minX + (rect.minX - match.bounds.minX),
                y: match.screen.frame.maxY - (rect.minY - match.bounds.minY) - rect.height,
                width: rect.width,
                height: rect.height
            )
        }

        return NSRect(
            x: rect.origin.x,
            y: fallbackHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }
}
