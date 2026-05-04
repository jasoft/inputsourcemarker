# HUD Position and Instant Dismissal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move the HUD to the top-left of the cursor and hide it immediately when a key is pressed.

**Architecture:** 
1. Update `HUDWindow.targetFrame` to calculate coordinates based on the top-left anchor with screen boundary fallback.
2. Extend `AccessibilityMonitorDelegate` to handle key events and trigger immediate HUD dismissal in `AppDelegate`.

**Tech Stack:** Swift, AppKit, Accessibility API

---

### Task 1: Update HUD Positioning Logic

**Files:**
- Modify: `Sources/InputSourceMarker/HUDWindow.swift`

- [ ] **Step 1: Update `targetFrame` calculation logic**

```swift
// Replace the logic in static func targetFrame(forHUDSize:near:screens:)
static func targetFrame(forHUDSize size: NSSize, near elementFrame: NSRect?, screens: [NSScreen]) -> NSRect {
    let fallbackScreen = NSScreen.main ?? screens.first
    let anchor = elementFrame.map { NSPoint(x: $0.minX, y: $0.maxY) }
    let targetScreen = anchor.flatMap { screen(containing: $0, screens: screens) } ?? fallbackScreen
    let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)

    let unclamped: NSRect
    if let elementFrame {
        // Default: Top-Left of the element
        var x = elementFrame.minX - size.width - 4
        var y = elementFrame.maxY + 4
        
        // Boundary Check: If off-screen left, move to right
        if x < visibleFrame.minX + 4 {
            x = elementFrame.maxX + 4
        }
        
        // Boundary Check: If off-screen top, move to bottom
        if y + size.height > visibleFrame.maxY - 4 {
            y = elementFrame.minY - size.height - 4
        }

        unclamped = NSRect(
            x: x,
            y: y,
            width: size.width,
            height: size.height
        )
    } else {
        // Fallback for no element frame
        unclamped = NSRect(
            x: visibleFrame.midX - size.width / 2,
            y: visibleFrame.minY + visibleFrame.height * 0.2,
            width: size.width,
            height: size.height
        )
    }

    return NSRect(
        x: min(max(unclamped.minX, visibleFrame.minX + 4), visibleFrame.maxX - size.width - 4),
        y: min(max(unclamped.minY, visibleFrame.minY + 4), visibleFrame.maxY - size.height - 4),
        width: size.width,
        height: size.height
    )
}
```

- [ ] **Step 2: Commit position changes**

```bash
git add Sources/InputSourceMarker/HUDWindow.swift
git commit -m "feat: move HUD position to top-left of cursor"
```

---

### Task 2: Implement Instant Dismissal on Key Press

**Files:**
- Modify: `Sources/InputSourceMarker/AccessibilityMonitor.swift`
- Modify: `Sources/InputSourceMarker/AppDelegate.swift`

- [ ] **Step 1: Add key event notification to `AccessibilityMonitorDelegate`**

```swift
// In Sources/InputSourceMarker/AccessibilityMonitor.swift
protocol AccessibilityMonitorDelegate: AnyObject {
    func focusedElementChanged(_ context: FocusContext)
    func accessibilityMonitorDidReceiveKeyEvent() // Add this
}
```

- [ ] **Step 2: Update `keyDown` monitor in `AccessibilityMonitor`**

```swift
// In Sources/InputSourceMarker/AccessibilityMonitor.swift
// Update the keyMonitor block in setupSystemWideObserver()
if let keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
    DispatchQueue.main.async {
        // Notify delegate to hide HUD immediately
        self?.delegate?.accessibilityMonitorDidReceiveKeyEvent()
        // Do NOT trigger updateFocusedElement(forceNotify: true) here anymore 
        // as it might re-show the HUD during typing.
    }
}) {
    eventMonitors.append(keyMonitor)
}
```

- [ ] **Step 3: Implement dismissal in `AppDelegate`**

```swift
// In Sources/InputSourceMarker/AppDelegate.swift
extension AppDelegate {
    func accessibilityMonitorDidReceiveKeyEvent() {
        DebugLog.debug("HUD dismissed due to key press")
        hudWindow.hideImmediately()
    }
}
```

- [ ] **Step 4: Commit dismissal changes**

```bash
git add Sources/InputSourceMarker/AccessibilityMonitor.swift Sources/InputSourceMarker/AppDelegate.swift
git commit -m "feat: hide HUD immediately on key press"
```

---

### Task 3: Build and Verify

- [ ] **Step 1: Run build script**

Run: `./script/build_and_run.sh`
Expected: App builds and installs to /Applications.

- [ ] **Step 2: Manual Verification**
1. Switch input source -> Verify HUD is at top-left.
2. Type a character -> Verify HUD disappears instantly.
3. Check logs: `tail -f ~/Library/Logs/InputSourceMarker.log`
