import AppKit

/// 装饰层不参与鼠标命中，保留原控件的拖动、悬停与点击区域。
final class GlassBackdrop: NSVisualEffectView {
    init(frame: NSRect, radius: CGFloat, blending: BlendingMode) {
        super.init(frame: frame)
        material = .popover
        blendingMode = blending
        state = .active
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// 自绘工具栏的毛玻璃必须放在同级下方，否则会盖住 draw(_:) 绘制的图标。
class GlassBarView: NSView {
    let backdrop = GlassBackdrop(frame: .zero, radius: 10, blending: .withinWindow)

    override var isHidden: Bool {
        didSet { backdrop.isHidden = isHidden }
    }

    func attach(to parent: NSView, radius: CGFloat = 10, blending: NSVisualEffectView.BlendingMode = .withinWindow,
                below sibling: NSView? = nil) {
        parent.addSubview(self, positioned: sibling == nil ? .above : .below, relativeTo: sibling)
        backdrop.blendingMode = blending
        backdrop.layer?.cornerRadius = radius
        backdrop.isHidden = isHidden
        backdrop.frame = frame
        parent.addSubview(backdrop, positioned: .below, relativeTo: self)
        postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(syncBackdrop),
                                               name: NSView.frameDidChangeNotification, object: self)
    }

    @objc private func syncBackdrop() {
        backdrop.frame = frame
    }

    override func viewWillMove(toSuperview newSuperview: NSView?) {
        if newSuperview == nil {
            NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification, object: self)
            backdrop.removeFromSuperview()
        }
        super.viewWillMove(toSuperview: newSuperview)
    }
}

private final class GlassTintView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        MSnipUITheme.glassTint.setFill()
        dirtyRect.fill()
    }
}

extension NSVisualEffectView {
    func addGlassTint() {
        let tint = GlassTintView(frame: bounds)
        tint.autoresizingMask = [.width, .height]
        addSubview(tint, positioned: .below, relativeTo: nil)
    }
}

extension NSWindow {
    /// 保留窗口原有根视图，布局、键盘焦点与主题切换仍由各窗口管理。
    func setGlassRoot(_ root: NSView) {
        isOpaque = false
        backgroundColor = .clear
        contentView = root
        let glass = GlassBackdrop(frame: root.bounds, radius: 0, blending: .behindWindow)
        glass.autoresizingMask = [.width, .height]
        glass.addGlassTint()
        root.addSubview(glass, positioned: .below, relativeTo: nil)
    }
}

extension NSView {
    /// 独立浮窗只模糊控件本体，阴影留白保持透明。
    func glassPanelContent(radius: CGFloat = 10, inset: CGFloat = 0) -> NSView {
        glassPanelContent(radius: radius, rect: bounds.insetBy(dx: inset, dy: inset))
    }

    func glassPanelContent(radius: CGFloat, rect: NSRect) -> NSView {
        let root = GeekFlippedView(frame: bounds)
        let glass = GlassBackdrop(frame: rect, radius: radius, blending: .behindWindow)
        glass.autoresizingMask = [.width, .height]
        root.addSubview(glass)
        root.addSubview(self)
        return root
    }
}
