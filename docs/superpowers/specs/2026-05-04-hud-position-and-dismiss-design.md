# Design Spec: HUD Position Adjustment and Instant Dismissal

## 1. Objective
Improve user experience by:
1. Moving the HUD (Input Source Marker) to the top-left of the cursor to avoid obstructing typing.
2. Making the HUD disappear immediately upon any key input.

## 2. Technical Design

### 2.1 HUD Positioning (`HUDWindow.swift`)
The `targetFrame` calculation will be updated to prioritize the top-left corner of the target element (caret/frame).

**Calculated Coordinates:**
- `targetX = elementFrame.minX - hudWidth - 4`
- `targetY = elementFrame.maxY + 4`

**Boundary Handling:**
- If `targetX < screen.visibleFrame.minX + 4`, switch to the right: `targetX = elementFrame.maxX + 4`.
- If `targetY + hudHeight > screen.visibleFrame.maxY - 4`, switch to the bottom: `targetY = elementFrame.minY - hudHeight - 4`.

### 2.2 Instant Dismissal on Input (`AccessibilityMonitor.swift` & `AppDelegate.swift`)
Currently, `keyDown` events trigger a focus update which might re-show the HUD.

**Changes:**
1. **AccessibilityMonitor**: Add a new delegate method `accessibilityMonitorDidReceiveKeyEvent()`.
2. **AppDelegate**: Implement this delegate method to call `hudWindow.hideImmediately()`.
3. **Event Filter**: Ensure `keyDown` no longer triggers `updateFocusedElement` for the purpose of showing the HUD.

## 3. Success Criteria
- [ ] HUD appears at the top-left of the cursor when the input source changes or app switches.
- [ ] HUD does not cover the character being typed.
- [ ] HUD vanishes instantly as soon as a key is pressed.
- [ ] HUD handles screen edges correctly (doesn't go off-screen).

## 4. Verification Plan
1. **Manual Testing**:
   - Change input source and verify HUD position.
   - Type a character and verify HUD disappears immediately.
   - Move the window/cursor to screen edges (left, top) and verify HUD repositioning.
2. **Log Verification**:
   - Check `DebugLog` for "HUD hidden" messages on key press.
