import AppKit

class HUDWindow: NSPanel {
    private let label = NSTextField(labelWithString: "")
    
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 40),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        
        self.level = .floating
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.ignoresMouseEvents = true
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        
        setupUI()
    }
    
    private func setupUI() {
        let visualEffect = NSVisualEffectView()
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.material = .hudWindow
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 8
        
        self.contentView = visualEffect
        
        label.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        
        visualEffect.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: visualEffect.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: visualEffect.centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: visualEffect.leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(lessThanOrEqualTo: visualEffect.trailingAnchor, constant: -10)
        ])
    }
    
    private var fadeOutWorkItem: DispatchWorkItem?
    
    func show(text: String, at frame: NSRect?) {
        print("HUD show request: \(text) at frame \(String(describing: frame))")
        label.stringValue = text
        
        // Cancel existing fade-out
        fadeOutWorkItem?.cancel()
        
        // Update window size to fit text
        let size = label.intrinsicContentSize
        let windowWidth = size.width + 30
        let windowHeight = CGFloat(30)
        
        var targetFrame: NSRect
        
        if let elementFrame = frame {
            targetFrame = NSRect(
                x: elementFrame.maxX - windowWidth,
                y: elementFrame.minY - windowHeight - 5,
                width: windowWidth,
                height: windowHeight
            )
        } else {
            if let screen = NSScreen.main ?? NSScreen.screens.first {
                targetFrame = NSRect(
                    x: screen.frame.origin.x + (screen.frame.width - windowWidth) / 2,
                    y: screen.frame.origin.y + screen.frame.height * 0.2,
                    width: windowWidth,
                    height: windowHeight
                )
            } else {
                targetFrame = NSRect(x: 100, y: 100, width: windowWidth, height: windowHeight)
            }
        }
        
        print("HUD target frame: \(targetFrame)")
        self.setFrame(targetFrame, display: true)
        self.alphaValue = 1.0
        self.orderFrontRegardless()
        
        // Schedule fade out after 1 second
        let workItem = DispatchWorkItem { [weak self] in
            print("HUD fading out...")
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.5
                context.allowsImplicitAnimation = true
                self?.animator().alphaValue = 0.0
            } completionHandler: {
                if self?.alphaValue == 0 {
                    self?.orderOut(nil)
                    print("HUD ordered out.")
                }
            }
        }
        
        fadeOutWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: workItem)
    }
}
