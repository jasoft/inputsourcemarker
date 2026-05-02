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
            delegate?.focusedElementChanged(frame: nil)
            return
        }
        
        if lastFocusedElement != element {
            lastFocusedElement = element
            let frame = getElementFrame(element)
            delegate?.focusedElementChanged(frame: frame)
        }
    }
    
    func getElementFrame(_ element: AXUIElement) -> NSRect? {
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
            // Convert to Cocoa coordinates (screen-based, bottom-left origin)
            if let screen = NSScreen.main {
                let y = screen.frame.height - position.y - size.height
                return NSRect(x: position.x, y: y, width: size.width, height: size.height)
            }
        }
        
        return nil
    }
}
