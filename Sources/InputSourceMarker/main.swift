import AppKit

print("Starting InputSourceMarker...")
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

// Hide from Dock
app.setActivationPolicy(.accessory)

print("App is running. Check your menu bar for the keyboard icon.")
app.run()
