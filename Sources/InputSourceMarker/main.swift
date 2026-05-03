import AppKit

DebugLog.info("Starting InputSourceMarker")
ProcessInfo.processInfo.disableAutomaticTermination("InputSourceMarker stays resident as a menu bar app.")
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

// Hide from Dock
app.setActivationPolicy(.accessory)

DebugLog.info("App is running. Check your menu bar for the keyboard icon.")
app.run()
