import AppKit

class AppDelegate: NSObject, NSApplicationDelegate, InputSourceMonitorDelegate, AccessibilityMonitorDelegate {
    private var statusItem: NSStatusItem!
    private var inputSourceMonitor: InputSourceMonitor!
    private var accessibilityMonitor: AccessibilityMonitor!
    private var hudWindow: HUDWindow!
    private var config: AppConfig!
    private let inputSourceSwitcher = InputSourceSwitcher()
    
    private var currentElementFrame: NSRect?
    private var lastInputSourceID: String?
    private var lastShowTime: Date = Date.distantPast
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        print("Application did finish launching.")
        config = AppConfig.load()
        print("Configuration loaded from: \(config.loadedFrom ?? "built-in defaults")")

        setupStatusItem()
        
        hudWindow = HUDWindow()
        
        inputSourceMonitor = InputSourceMonitor()
        inputSourceMonitor.delegate = self
        
        accessibilityMonitor = AccessibilityMonitor()
        accessibilityMonitor.delegate = self
        
        print("Monitors initialized.")
        setupAppActivationObserver()
    }

    private func setupAppActivationObserver() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }

            self.inputSourceSwitcher.switchToDefault(from: self.config)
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
            accessibilityMonitor.updateFocusedElement(forceNotify: true)
        }
    }
    
    // MARK: - AccessibilityMonitorDelegate
    func focusedElementChanged(frame: NSRect?) {
        currentElementFrame = frame
        guard frame != nil else {
            hudWindow.hideImmediately()
            return
        }

        // Focus changes need to reposition the HUD even when the input source did not change.
        if let current = inputSourceMonitor.currentInputSource() {
            showHUD(name: current.name, force: true)
        }
    }
}
