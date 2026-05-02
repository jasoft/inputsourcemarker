import AppKit

protocol AccessibilityMonitorDelegate: AnyObject {
    func focusedElementChanged(frame: NSRect?)
}

class AccessibilityMonitor {
    weak var delegate: AccessibilityMonitorDelegate?
    private var observer: AXObserver?
    private var lastFocusedElement: AXUIElement?
    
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
        
        // Timer for polling focus change as AXObserver can be finicky across apps
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateFocusedElement()
        }
    }
    
    func updateFocusedElement() {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedElement)
        
        guard result == .success, let element = focusedElement as! AXUIElement? else {
            if lastFocusedElement != nil {
                lastFocusedElement = nil
                delegate?.focusedElementChanged(frame: nil)
            }
            return
        }
        
        let frame = getElementFrame(element)
        if lastFocusedElement != element || frame != lastFrame {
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
    
    private func convertToCocoaCoords(_ rect: CGRect) -> NSRect {
        // Accessibility coordinates are top-left origin, screen-based.
        // AppKit coordinates are bottom-left origin.
        // We need to find which screen this rect is on to correctly convert Y.
        // Or more simply, use the first screen's height if we assume global coordinates.
        
        let screens = NSScreen.screens
        guard let primaryScreen = screens.first else { return rect }
        
        // In macOS, the primary screen (index 0) defines the coordinate system.
        // Its Y=0 is at the bottom.
        let y = primaryScreen.frame.height - rect.origin.y - rect.size.height
        return NSRect(x: rect.origin.x, y: y, width: rect.size.width, height: rect.size.height)
    }
}
