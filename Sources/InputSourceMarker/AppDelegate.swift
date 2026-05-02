import AppKit

class AppDelegate: NSObject, NSApplicationDelegate, InputSourceMonitorDelegate, AccessibilityMonitorDelegate {
    private var statusItem: NSStatusItem!
    private var inputSourceMonitor: InputSourceMonitor!
    private var accessibilityMonitor: AccessibilityMonitor!
    private var hudWindow: HUDWindow!
    
    private var currentElementFrame: NSRect?
    private var lastInputSourceID: String?
    private var lastShowTime: Date = Date.distantPast
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        print("Application did finish launching.")
        setupStatusItem()
        
        hudWindow = HUDWindow()
        
        inputSourceMonitor = InputSourceMonitor()
        inputSourceMonitor.delegate = self
        
        accessibilityMonitor = AccessibilityMonitor()
        accessibilityMonitor.delegate = self
        
        print("Monitors initialized.")
        
        // Initial show to let user know it's working
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.inputSourceMonitor.notifyCurrentInputSource()
        }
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
    
    private func showHUD(name: String, force: Bool = false) {
        let now = Date()
        // Throttle: don't show more than once every 0.3 seconds unless forced
        if !force && now.timeIntervalSince(lastShowTime) < 0.3 {
            return
        }
        
        lastShowTime = now
        hudWindow.show(text: name, at: currentElementFrame)
    }
    
    // MARK: - InputSourceMonitorDelegate
    func inputSourceChanged(to name: String, id: String) {
        if id != lastInputSourceID {
            lastInputSourceID = id
            showHUD(name: name, force: true)
        }
    }
    
    // MARK: - AccessibilityMonitorDelegate
    func focusedElementChanged(frame: NSRect?) {
        currentElementFrame = frame
        // Focus changes need to reposition the HUD even when the input source did not change.
        if let current = inputSourceMonitor.currentInputSource() {
            showHUD(name: current.name, force: true)
        }
    }
}
