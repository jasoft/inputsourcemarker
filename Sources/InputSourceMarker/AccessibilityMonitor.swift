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
        
        let frame = getCaretFrame(element)

        if forceNotify || frame != lastFrame {
            lastFocusedElement = element
            lastFrame = frame
            delegate?.focusedElementChanged(frame: frame)
        }
    }
    
    private var lastFrame: NSRect?
    
    func getCaretFrame(_ element: AXUIElement) -> NSRect? {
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
