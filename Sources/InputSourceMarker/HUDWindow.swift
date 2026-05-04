import AppKit

class HUDWindow: NSPanel {
    private let label = NSTextField(labelWithString: "")
    private let horizontalPadding: CGFloat = 12
    private let verticalPadding: CGFloat = 7
    
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 34),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        
        self.level = .statusBar
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.ignoresMouseEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        self.hidesOnDeactivate = false
        
        setupUI()
    }
    
    private func setupUI() {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.cgColor
        container.layer?.cornerRadius = 8
        container.layer?.masksToBounds = true
        
        self.contentView = container
        
        label.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        
        container.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: horizontalPadding),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -horizontalPadding)
        ])
    }
    
    private var fadeOutWorkItem: DispatchWorkItem?
    
    func show(text: String, at frame: NSRect?) {
        guard frame != nil else {
            hideImmediately()
            return
        }

        DebugLog.debug("HUD show request text=\(text) anchor=\(String(describing: frame))")
        label.stringValue = text
        
        // Cancel existing fade-out
        fadeOutWorkItem?.cancel()
        
        // Update window size to fit text
        let size = label.intrinsicContentSize
        let windowWidth = min(max(size.width + horizontalPadding * 2, 54), 220)
        let windowHeight = max(size.height + verticalPadding * 2, 30)
        let targetFrame = Self.targetFrame(
            forHUDSize: NSSize(width: windowWidth, height: windowHeight),
            near: frame,
            screens: NSScreen.screens
        )
        
        DebugLog.debug("HUD target frame=\(targetFrame)")
        self.setFrame(targetFrame, display: true)
        self.alphaValue = 1.0
        self.orderFrontRegardless()
        
        // Keep the marker visible long enough to confirm position after focus/caret moves.
        let workItem = DispatchWorkItem { [weak self] in
            DebugLog.debug("HUD fading out")
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.5
                context.allowsImplicitAnimation = true
                self?.animator().alphaValue = 0.0
            } completionHandler: {
                if self?.alphaValue == 0 {
                    self?.orderOut(nil)
                    DebugLog.debug("HUD ordered out")
                }
            }
        }
        
        fadeOutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: workItem)
    }

    func hideImmediately() {
        fadeOutWorkItem?.cancel()
        fadeOutWorkItem = nil
        alphaValue = 0.0
        orderOut(nil)
    }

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

    private static func screen(containing point: NSPoint, screens: [NSScreen]) -> NSScreen? {
        screens.first { $0.frame.contains(point) }
    }
}
