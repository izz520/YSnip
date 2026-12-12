import AppKit
import MSnipCore

/// 图标和文字由浮层统一绘制，按钮负责原生点击、键盘焦点和旁白。
final class ColorPickButton: NSButton {
    init(frame: CGRect, label: String, target: AnyObject, action: Selector) {
        super.init(frame: frame)
        title = ""
        isBordered = false
        self.target = target
        self.action = action
        setAccessibilityLabel(label)
        focusRingType = .exterior
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { GeekAccessibility.fillRoundedMask(bounds, radius: 6) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 48 || event.keyCode == 53 { superview?.keyDown(with: event) }
        else if GeekAccessibility.isActivationKey(event) { performClick(nil) }
        else { super.keyDown(with: event) }
    }
}

final class OverlayColorPickCardView: GlassBarView {
    var onCopy: ((String, RGBAColor) -> Void)?
    var onDismiss: (() -> Void)?
    var pick: (point: CGPoint, color: RGBAColor, swatch: CGColor)? {
        didSet {
            for row in rows {
                let value = pick?.color.formatted(as: row.format) ?? ""
                row.button.setAccessibilityLabel("\(row.tip) \(value)")
            }
            isHidden = pick == nil
            if isHidden { clearHover() }
            needsDisplay = true
        }
    }

    private var rows: [(format: ColorCopyFormat, button: ColorPickButton, tip: String)] = []
    private lazy var closeButton = ColorPickButton(
        frame: CGRect(x: 191, y: 11, width: 22, height: 22), label: L("关闭取色器"),
        target: self, action: #selector(dismissPicker)
    )
    var keyboardButtons: [ColorPickButton] { rows.map(\.button) + [closeButton] }
    private var hovered: ColorPickButton?

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 224, height: 108))
        wantsLayer = true
        isHidden = true
        for format in [ColorCopyFormat.hex, .hsl] {
            let tip = format == .hex ? L("复制 HEX") : L("复制 HSL")
            let rect = CGRect(x: 6, y: 46 + CGFloat(rows.count) * 28, width: 212, height: 28)
            let button = ColorPickButton(frame: rect, label: tip, target: self, action: #selector(copyRow(_:)))
            rows.append((format, button, tip))
            addSubview(button)
        }
        addSubview(closeButton)
    }

    @available(*, unavailable)
    required convenience init?(coder: NSCoder) { fatalError() }

    @objc private func copyRow(_ sender: NSButton) {
        guard let pick, let row = rows.first(where: { $0.button === sender }) else { return }
        FloatingTooltipHUD.hide(for: self)
        onCopy?(pick.color.formatted(as: row.format), pick.color)
    }

    @objc private func dismissPicker() { onDismiss?() }

    // 色块和行间空白也属于卡片，不能穿透到画布重新取色。
    override func mouseDown(with event: NSEvent) {}

    func updateHover(atLocalPoint p: CGPoint) {
        let row = rows.first { $0.button.frame.contains(p) }
        let button = closeButton.frame.contains(p) ? closeButton : row?.button
        if hovered !== button { hovered = button; needsDisplay = true }
        if let button {
            NSCursor.pointingHand.set()
            FloatingTooltipHUD.show(row?.tip ?? L("关闭取色器"), anchorRectInView: button.frame, of: self)
        } else {
            NSCursor.arrow.set()
            FloatingTooltipHUD.hide(for: self)
        }
    }

    func clearHover() {
        guard hovered != nil else { return }
        hovered = nil
        FloatingTooltipHUD.hide(for: self)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let pick, let ctx = NSGraphicsContext.current?.cgContext else { return }
        MSnipUITheme.drawPorcelainBar(ctx: ctx, bounds: bounds, fill: MSnipUITheme.captureBar.withAlphaComponent(0.9))

        func swatch(_ rect: CGRect, radius: CGFloat) {
            ctx.setFillColor(pick.swatch)
            ctx.setStrokeColor(MSnipUITheme.borderStrong.cgColor)
            ctx.setLineWidth(1)
            ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5),
                               cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.drawPath(using: .fillStroke)
        }

        swatch(CGRect(x: 7, y: 7, width: 210, height: 35), radius: 6)
        let close = closeButton.frame
        ctx.setFillColor(MSnipUITheme.hudBg.cgColor)
        ctx.fillEllipse(in: close)
        ToolbarView.drawSymbol("xmark", in: close, pointSize: 10, alpha: hovered === closeButton ? 1 : 0.85, tint: .white)

        for row in rows {
            let frame = row.button.frame
            if hovered === row.button { MSnipUITheme.drawHover(ctx: ctx, rect: frame, radius: 6) }
            swatch(CGRect(x: 12, y: frame.midY - 6, width: 12, height: 12), radius: 3)
            GeekTheme.drawText(row.format.label, in: CGRect(x: 30, y: frame.minY, width: 26, height: frame.height),
                               font: .systemFont(ofSize: 10, weight: .semibold), color: MSnipUITheme.toolbarInk)
            GeekTheme.drawText(pick.color.formatted(as: row.format),
                               in: CGRect(x: 60, y: frame.minY, width: 132, height: frame.height),
                               font: .monospacedSystemFont(ofSize: 11, weight: .medium), color: MSnipUITheme.inkPrimary)
            ToolbarView.drawSymbol("doc.on.doc", in: CGRect(x: 192, y: frame.minY, width: 24, height: frame.height),
                                   pointSize: 12, tint: MSnipUITheme.accent)
        }
    }
}
