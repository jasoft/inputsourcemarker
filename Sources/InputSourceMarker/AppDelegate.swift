import AppKit

class AppDelegate: NSObject, NSApplicationDelegate, InputSourceMonitorDelegate, AccessibilityMonitorDelegate {
    private var statusItem: NSStatusItem!
    private var inputSourceMonitor: InputSourceMonitor!
    private var accessibilityMonitor: AccessibilityMonitor!
    private var hudWindow: HUDWindow!
    
    private var currentElementFrame: NSRect?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        
        hudWindow = HUDWindow()
        
        inputSourceMonitor = InputSourceMonitor()
        inputSourceMonitor.delegate = self
        
        accessibilityMonitor = AccessibilityMonitor()
        accessibilityMonitor.delegate = self
        
        // Initial check
        inputSourceMonitor.notifyCurrentInputSource()
    }
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "Input Source Marker")
        }
        
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "About InputSourceMarker", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }
    
    // MARK: - InputSourceMonitorDelegate
    func inputSourceChanged(to name: String, id: String) {
        hudWindow.show(text: name, at: currentElementFrame)
    }
    
    // MARK: - AccessibilityMonitorDelegate
    func focusedElementChanged(frame: NSRect?) {
        currentElementFrame = frame
        // Optionally show HUD on focus change too? 
        // User said: "当输入源变化、前台 App 变化、或焦点输入框变化时"
        // Since we already captured inputSourceChanged, let's also show on focus change if it's a significant one.
        // But to avoid flickering, maybe only show if it was nil before or different?
        // Let's just show it to be safe as per user request.
        inputSourceMonitor.notifyCurrentInputSource()
    }
}
