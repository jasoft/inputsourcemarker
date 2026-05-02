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
            DispatchQueue.main.async {
                self?.updateFocusedElement(forceNotify: true, preferMouseFallback: true)
            }
        }) {
            eventMonitors.append(mouseMonitor)
        }

        if let keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyUp], handler: { [weak self] _ in
            DispatchQueue.main.async {
                self?.updateFocusedElement(forceNotify: true)
            }
        }) {
            eventMonitors.append(keyMonitor)
        }

        // Timer for polling focus change as AXObserver can be finicky across apps
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateFocusedElement()
        }
    }
    
    func updateFocusedElement(forceNotify: Bool = false, preferMouseFallback: Bool = false) {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedElement)
        
        guard result == .success, let element = focusedElement as! AXUIElement? else {
            let frame = fallbackFrameAtMouseLocation()
            if forceNotify || lastFocusedElement != nil || frame != lastFrame {
                lastFocusedElement = nil
                lastFrame = frame
                delegate?.focusedElementChanged(frame: frame)
            }
            return
        }
        
        var frame = getElementFrame(element)
        if preferMouseFallback, shouldPreferMouseFallback(over: frame) {
            frame = fallbackFrameAtMouseLocation()
        }

        if forceNotify || lastFocusedElement != element || frame != lastFrame {
            lastFocusedElement = element
            lastFrame = frame
            delegate?.focusedElementChanged(frame: frame)
        }
    }
    
    private var lastFrame: NSRect?
    
    func getElementFrame(_ element: AXUIElement) -> NSRect? {
        // Try to get caret position first
        var rangeValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success {
            var rectValue: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue!, &rectValue) == .success {
                var rect = CGRect.zero
                if AXValueGetValue(rectValue as! AXValue, .cgRect, &rect) {
                    print("Caret position found: \(rect)")
                    return convertToCocoaCoords(rect)
                }
            }
        }
        
        // Fallback to element position
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        
        AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef)
        AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef)
        
        var position = CGPoint.zero
        var size = CGSize.zero
        
        if let pos = positionRef {
            AXValueGetValue(pos as! AXValue, .cgPoint, &position)
        }
        
        if let s = sizeRef {
            AXValueGetValue(s as! AXValue, .cgSize, &size)
        }
        
        if position != .zero || size != .zero {
            return convertToCocoaCoords(CGRect(origin: position, size: size))
        }
        
        return nil
    }

    private func shouldPreferMouseFallback(over frame: NSRect?) -> Bool {
        guard let frame else { return true }
        return frame.width > 80 || frame.height > 40
    }

    private func fallbackFrameAtMouseLocation() -> NSRect {
        let point = NSEvent.mouseLocation
        return NSRect(x: point.x, y: point.y, width: 1, height: 18)
    }
    
    private func convertToCocoaCoords(_ rect: CGRect) -> NSRect {
        let result = Self.convertAXRectToCocoa(rect, screens: NSScreen.screens)
        print("Coord conversion: AX \(rect) -> Cocoa \(result)")
        return result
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
