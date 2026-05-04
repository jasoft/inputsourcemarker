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
    
    // Track where we last showed the HUD to avoid repetitive flashing
    private var lastShownAppPID: pid_t?
    private var lastShownInputSourceID: String?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        DebugLog.info("Application did finish launching.")
        DebugLog.info("Debug log file=\(DebugLog.logFilePath)")
        config = AppConfig.load()
        DebugLog.info("Configuration loaded from: \(config.loadedFrom ?? "built-in defaults")")
        DebugLog.info("Default input source id=\(config.general.defaultInputSourceID) mode=\(config.general.defaultInputModeID ?? "nil") autoSwitch=\(config.general.autoSwitchDefaultOnAppActivation)")

        setupStatusItem()
        
        hudWindow = HUDWindow()
        
        inputSourceMonitor = InputSourceMonitor()
        inputSourceMonitor.delegate = self
        
        accessibilityMonitor = AccessibilityMonitor()
        accessibilityMonitor.delegate = self
        
        DebugLog.info("Monitors initialized.")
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

            DebugLog.info("App activation detected app=\(app.localizedName ?? "unknown") bundle=\(app.bundleIdentifier ?? "unknown") pid=\(app.processIdentifier)")
            self.inputSourceSwitcher.switchToDefault(from: self.config, appName: app.localizedName, bundleIdentifier: app.bundleIdentifier)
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
            DebugLog.debug("HUD suppressed by throttle inputSource=\(name)")
            return
        }
        
        lastShowTime = now
        hudWindow.show(text: name, at: currentElementFrame)
    }
    
    // MARK: - InputSourceMonitorDelegate
    func inputSourceChanged(to name: String, id: String) {
        if id != lastInputSourceID {
            DebugLog.info("Input source changed previous=\(lastInputSourceID ?? "nil") current=\(name) id=\(id)")
            lastInputSourceID = id
            accessibilityMonitor.updateFocusedElement(trigger: "input-source-changed id=\(id)", forceNotify: true)
        }
    }
    
    // MARK: - AccessibilityMonitorDelegate
    func focusedElementChanged(_ context: FocusContext) {
        currentElementFrame = context.frame
        guard context.shouldShow, context.frame != nil else {
            DebugLog.debug("HUD hidden reason=\(context.reason) trigger=\(context.trigger) app=\(context.appName) window=\(context.windowTitle ?? "nil") role=\(context.role ?? "nil")")
            hudWindow.hideImmediately()
            
            // Reset tracking when focus is lost so it can show again when focus is regained
            lastShownAppPID = nil
            lastShownInputSourceID = nil
            return
        }

        // Focus changes need to reposition the HUD even when the input source did not change.
        if let current = inputSourceMonitor.currentInputSource() {
            let currentPID = context.processIdentifier
            let currentID = current.id
            
            // Show if:
            // 1. Explicitly forced (e.g. mouse down or input source changed)
            // 2. OR App changed
            // 3. OR Input Source changed
            if context.forceShow || currentPID != lastShownAppPID || currentID != lastShownInputSourceID {
                DebugLog.info("HUD will show (triggering change) force=\(context.forceShow) inputSource=\(current.name) reason=\(context.reason) trigger=\(context.trigger) app=\(context.appName)")
                showHUD(name: current.name, force: true)
                lastShownAppPID = currentPID
                lastShownInputSourceID = currentID
            } else {
                DebugLog.debug("HUD suppressed: already shown for app=\(context.appName) pid=\(currentPID) inputSource=\(current.name)")
            }
        }
    }

    func accessibilityMonitorDidReceiveKeyEvent() {
        DebugLog.debug("HUD dismissed due to key press")
        hudWindow.hideImmediately()
    }
}
