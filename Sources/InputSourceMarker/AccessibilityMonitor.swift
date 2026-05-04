import AppKit

struct FocusContext {
    let frame: NSRect?
    let inputFrame: NSRect?
    let shouldShow: Bool
    let forceShow: Bool // Added to override suppression
    let reason: String
    let trigger: String
    let appName: String
    let bundleIdentifier: String
    let processIdentifier: pid_t
    let windowTitle: String?
    let role: String?
    let subrole: String?
}

protocol AccessibilityMonitorDelegate: AnyObject {
    func focusedElementChanged(_ context: FocusContext)
    func accessibilityMonitorDidReceiveKeyEvent()
}

class AccessibilityMonitor {
    weak var delegate: AccessibilityMonitorDelegate?

    private var activeAppObserver: AXObserver?
    private var activeAppElement: AXUIElement?
    private var observedFocusedElement: AXUIElement?
    private var lastFrame: NSRect?
    private var eventMonitors: [Any] = []
    private var lastActiveAppPID: pid_t?
    private var lastMouseDown: (point: NSPoint, date: Date)?

    private static let axObserverCallback: AXObserverCallback = { _, _, notification, refcon in
        guard let refcon else { return }
        let monitor = Unmanaged<AccessibilityMonitor>.fromOpaque(refcon).takeUnretainedValue()
        let name = notification as String
        DispatchQueue.main.async {
            monitor.handleAXNotification(name)
        }
    }

    init() {
        checkPermissions()
        setupSystemWideObserver()
        updateActiveApplication(NSWorkspace.shared.frontmostApplication)
        updateFocusedElement(trigger: "startup")
    }

    func checkPermissions() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let trusted = AXIsProcessTrustedWithOptions(options as CFDictionary)
        DebugLog.info("Accessibility permission trusted=\(trusted)")
    }

    private func setupSystemWideObserver() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }

            self.updateActiveApplication(app)
            self.updateFocusedElement(trigger: "app-activated")
        }

        if let mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            let point = event.locationInWindow
            DispatchQueue.main.async { [weak self] in
                self?.lastMouseDown = (point, Date())
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    self?.updateFocusedElement(trigger: "mouse-down \(Self.describe(point: point))", mouseLocation: point, forceNotify: true)
                }
            }
        }) {
            eventMonitors.append(mouseMonitor)
        }

        if let keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown], handler: { [weak self] event in
            DispatchQueue.main.async {
                self?.delegate?.accessibilityMonitorDidReceiveKeyEvent()
            }
        }) {
            eventMonitors.append(keyMonitor)
        }
    }

    private func updateActiveApplication(_ app: NSRunningApplication?) {
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }

        if lastActiveAppPID == app.processIdentifier {
            return
        }

        activeAppObserver = nil
        activeAppElement = nil
        observedFocusedElement = nil
        lastActiveAppPID = app.processIdentifier

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var observer: AXObserver?
        let createStatus = AXObserverCreate(app.processIdentifier, Self.axObserverCallback, &observer)
        guard createStatus == .success, let observer else {
            DebugLog.warning("AXObserverCreate failed app=\(app.localizedName ?? "unknown") pid=\(app.processIdentifier) status=\(createStatus.rawValue)")
            return
        }

        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        let notifications = [
            kAXFocusedUIElementChangedNotification,
            kAXFocusedWindowChangedNotification,
            kAXWindowCreatedNotification,
            kAXSelectedTextChangedNotification,
            kAXValueChangedNotification
        ]

        for notification in notifications {
            let status = AXObserverAddNotification(observer, appElement, notification as CFString, refcon)
            DebugLog.debug("AX observe app notification=\(notification) app=\(app.localizedName ?? "unknown") status=\(status.rawValue)")
        }

        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        activeAppObserver = observer
        activeAppElement = appElement
        DebugLog.info("Activated app name=\(app.localizedName ?? "unknown") bundle=\(app.bundleIdentifier ?? "unknown") pid=\(app.processIdentifier)")
    }

    private func handleAXNotification(_ notification: String) {
        DebugLog.debug("AX notification received \(notification)")
        updateFocusedElement(trigger: "ax-notification \(notification)", mouseLocation: recentMouseDownPoint(), forceNotify: true)
    }

    private func recentMouseDownPoint() -> NSPoint? {
        guard let lastMouseDown, Date().timeIntervalSince(lastMouseDown.date) < 0.35 else {
            return nil
        }

        return lastMouseDown.point
    }

    func updateFocusedElement(trigger: String = "manual", mouseLocation: NSPoint? = nil, forceNotify: Bool = false) {
        let app = NSWorkspace.shared.frontmostApplication
        if app?.processIdentifier != lastActiveAppPID {
            updateActiveApplication(app)
        }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedElement)

        guard result == .success, let element = focusedElement as! AXUIElement? else {
            lastFrame = nil
            let context = makeContext(
                element: nil,
                frame: nil,
                inputFrame: nil,
                shouldShow: false,
                forceShow: forceNotify,
                reason: "no focused AX element result=\(result.rawValue)",
                trigger: trigger
            )
            DebugLog.debug(context.debugSummary)
            delegate?.focusedElementChanged(context)
            return
        }

        observeFocusedElement(element)

        let detection = detectInputFrame(element)
        var shouldShow = detection.frame != nil
        var reason = detection.reason

        if let mouseLocation, let inputFrame = detection.inputFrame, !inputFrame.insetBy(dx: -2, dy: -2).contains(mouseLocation) {
            shouldShow = false
            reason = "mouse down outside focused input frame; suppress stale focus HUD"
        } else if mouseLocation != nil, detection.inputFrame == nil {
            shouldShow = false
            reason = "mouse down but focused element is not a text input"
        }

        let frame = shouldShow ? detection.frame : nil
        let context = makeContext(
            element: element,
            frame: frame,
            inputFrame: detection.inputFrame,
            shouldShow: shouldShow,
            forceShow: forceNotify,
            reason: reason,
            trigger: trigger
        )

        if forceNotify || frame != lastFrame || !shouldShow {
            lastFrame = frame
            DebugLog.debug(context.debugSummary)
            delegate?.focusedElementChanged(context)
        }
    }

    private func observeFocusedElement(_ element: AXUIElement) {
        guard let observer = activeAppObserver else { return }

        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        if let previous = observedFocusedElement {
            AXObserverRemoveNotification(observer, previous, kAXSelectedTextChangedNotification as CFString)
            AXObserverRemoveNotification(observer, previous, kAXValueChangedNotification as CFString)
        }

        observedFocusedElement = element
        let selectedStatus = AXObserverAddNotification(observer, element, kAXSelectedTextChangedNotification as CFString, refcon)
        let valueStatus = AXObserverAddNotification(observer, element, kAXValueChangedNotification as CFString, refcon)
        DebugLog.debug("AX observe focused element selectedTextStatus=\(selectedStatus.rawValue) valueStatus=\(valueStatus.rawValue)")
    }

    private func detectInputFrame(_ element: AXUIElement) -> (frame: NSRect?, inputFrame: NSRect?, reason: String) {
        let inputFrame = getTextInputFrame(element)

        if let rect = getWebCaretFrame(element) {
            return (rect, inputFrame ?? rect, "show: web caret from AXSelectedTextMarkerRange")
        }

        if let rect = getNativeCaretFrame(element) {
            return (rect, inputFrame ?? rect, "show: native caret from AXSelectedTextRange")
        }

        if let inputFrame, let fallback = caretLikeFrame(in: inputFrame, allowLargeTextArea: isTerminalLikeTextElement(element)) {
            return (fallback, inputFrame, "show: text input fallback frame")
        }

        if inputFrame != nil {
            return (nil, inputFrame, "hide: text input found but no usable caret or fallback frame")
        }

        return (nil, nil, "hide: focused element is not a supported text input")
    }

    private func getWebCaretFrame(_ element: AXUIElement) -> NSRect? {
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, &rangeValue) == .success,
              let rangeValue else {
            return nil
        }

        var rectValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, "AXBoundsForTextMarkerRange" as CFString, rangeValue, &rectValue) == .success,
              let rectValue else {
            return nil
        }

        var rect = CGRect.zero
        guard AXValueGetValue(rectValue as! AXValue, .cgRect, &rect),
              rect.height > 0,
              rect != .zero else {
            return nil
        }

        let cocoaRect = convertToCocoaCoords(rect)
        guard isPlausibleScreenRect(cocoaRect) else {
            DebugLog.debug("Rejected web caret outside visible screens rect=\(cocoaRect)")
            return nil
        }

        return cocoaRect
    }

    private func getNativeCaretFrame(_ element: AXUIElement) -> NSRect? {
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue else {
            return nil
        }

        var rectValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue, &rectValue) == .success,
              let rectValue else {
            return nil
        }

        var rect = CGRect.zero
        guard AXValueGetValue(rectValue as! AXValue, .cgRect, &rect),
              rect.height > 0,
              rect != .zero else {
            return nil
        }

        let cocoaRect = convertToCocoaCoords(rect)
        guard isPlausibleScreenRect(cocoaRect) else {
            DebugLog.debug("Rejected native caret outside visible screens rect=\(cocoaRect)")
            return nil
        }

        return cocoaRect
    }

    private func getTextInputFrame(_ element: AXUIElement) -> NSRect? {
        guard isTextInputElement(element) else {
            return nil
        }

        return getElementFrame(element)
    }

    private func isTextInputElement(_ element: AXUIElement) -> Bool {
        guard let role = stringAttribute(kAXRoleAttribute, of: element) else {
            return false
        }

        let textRoles = [
            kAXTextAreaRole as String,
            kAXTextFieldRole as String,
            kAXComboBoxRole as String
        ]

        guard textRoles.contains(role) else {
            return false
        }

        return supportsSelectedTextRange(element) || role == kAXTextAreaRole as String
    }

    private func supportsSelectedTextRange(_ element: AXUIElement) -> Bool {
        var rangeValue: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success
    }

    private func isTerminalLikeTextElement(_ element: AXUIElement) -> Bool {
        guard stringAttribute(kAXRoleAttribute, of: element) == kAXTextAreaRole as String else {
            return false
        }

        let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() ?? ""
        let name = NSWorkspace.shared.frontmostApplication?.localizedName?.lowercased() ?? ""
        return bundle.contains("ghostty")
            || bundle.contains("terminal")
            || bundle.contains("iterm")
            || name.contains("ghostty")
            || name.contains("terminal")
            || name.contains("iterm")
    }

    private func makeContext(
        element: AXUIElement?,
        frame: NSRect?,
        inputFrame: NSRect?,
        shouldShow: Bool,
        forceShow: Bool,
        reason: String,
        trigger: String
    ) -> FocusContext {
        let app = NSWorkspace.shared.frontmostApplication
        let window = element.flatMap(focusedWindowTitle)
        return FocusContext(
            frame: frame,
            inputFrame: inputFrame,
            shouldShow: shouldShow,
            forceShow: forceShow,
            reason: reason,
            trigger: trigger,
            appName: app?.localizedName ?? "unknown",
            bundleIdentifier: app?.bundleIdentifier ?? "unknown",
            processIdentifier: app?.processIdentifier ?? 0,
            windowTitle: window,
            role: element.flatMap { stringAttribute(kAXRoleAttribute, of: $0) },
            subrole: element.flatMap { stringAttribute(kAXSubroleAttribute, of: $0) }
        )
    }

    private func focusedWindowTitle(_ element: AXUIElement) -> String? {
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowAttribute as CFString, &windowRef) == .success,
              let window = windowRef as! AXUIElement? else {
            return nil
        }

        return stringAttribute(kAXTitleAttribute, of: window)
    }

    private func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }

        return value as? String
    }

    private func getElementFrame(_ element: AXUIElement) -> NSRect? {
        if let parent = parentScrollArea(of: element), let parentFrame = getOwnFrame(parent) {
            return parentFrame
        }

        return getOwnFrame(element)
    }

    private func parentScrollArea(of element: AXUIElement) -> AXUIElement? {
        var parentRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parentRef) == .success,
              let parent = parentRef as! AXUIElement?,
              stringAttribute(kAXRoleAttribute, of: parent) == kAXScrollAreaRole as String else {
            return nil
        }

        return parent
    }

    private func getOwnFrame(_ element: AXUIElement) -> NSRect? {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?

        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let positionValue = positionRef,
              let sizeValue = sizeRef else {
            return nil
        }

        var position = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size),
              size.width > 0,
              size.height > 0 else {
            return nil
        }

        return convertToCocoaCoords(CGRect(origin: position, size: size))
    }

    private func caretLikeFrame(in elementFrame: NSRect, allowLargeTextArea: Bool) -> NSRect? {
        if allowLargeTextArea {
            let caretHeight = min(max(elementFrame.height * 0.06, 18), 32)
            return NSRect(x: elementFrame.minX + 12, y: elementFrame.maxY - caretHeight - 12, width: 1, height: caretHeight)
        }

        guard elementFrame.width <= 1600, elementFrame.height <= 240 else {
            return nil
        }

        let insetX = min(max(elementFrame.width * 0.02, 6), 16)
        let caretHeight = min(max(elementFrame.height * 0.7, 16), 28)
        let caretY = elementFrame.midY - caretHeight / 2
        return NSRect(x: elementFrame.minX + insetX, y: caretY, width: 1, height: caretHeight)
    }

    private func convertToCocoaCoords(_ rect: CGRect) -> NSRect {
        Self.convertAXRectToCocoa(rect, screens: NSScreen.screens)
    }

    private func isPlausibleScreenRect(_ rect: NSRect) -> Bool {
        guard rect.height > 0,
              rect.minY.isFinite,
              rect.maxY.isFinite,
              rect.minX.isFinite,
              rect.maxX.isFinite else {
            return false
        }

        return NSScreen.screens.contains { screen in
            screen.visibleFrame.insetBy(dx: -64, dy: -64).intersects(rect)
        }
    }

    static func convertAXRectToCocoa(_ rect: CGRect, screens: [NSScreen]) -> NSRect {
        let fallbackHeight = screens.first?.frame.height ?? 0
        let displayScreens = screens.compactMap { screen -> (screen: NSScreen, bounds: CGRect)? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }

            let bounds = CGDisplayBounds(CGDirectDisplayID(number.uint32Value))
            return (screen, bounds)
        }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        if let match = displayScreens.first(where: { $0.bounds.contains(center) }) {
            return NSRect(
                x: match.screen.frame.minX + (rect.minX - match.bounds.minX),
                y: match.screen.frame.maxY - (rect.minY - match.bounds.minY) - rect.height,
                width: rect.width,
                height: rect.height
            )
        }

        return NSRect(
            x: rect.origin.x,
            y: fallbackHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    private static func describe(point: NSPoint) -> String {
        "x=\(Int(point.x)) y=\(Int(point.y))"
    }
}

private extension FocusContext {
    var debugSummary: String {
        let window = windowTitle ?? "nil"
        let frameDescription = frame.map { NSStringFromRect($0) } ?? "nil"
        let inputFrameDescription = inputFrame.map { NSStringFromRect($0) } ?? "nil"
        return "focus trigger=\(trigger) show=\(shouldShow) reason=\(reason) app=\(appName) bundle=\(bundleIdentifier) pid=\(processIdentifier) window=\(window) role=\(role ?? "nil") subrole=\(subrole ?? "nil") frame=\(frameDescription) inputFrame=\(inputFrameDescription)"
    }
}
