import AppKit
import CoreGraphics
import Foundation
import MSnipCore

/// 截图选区下方的悬浮主工具栏，支持左侧手柄自由拖拽位置。
final class ToolbarView: GlassBarView {
    enum Action {
        case selectTool(ToolKind?)
        case toggleTextCapsule
        case selectColor(Int)
        case toggleEyedropper
        case toggleColorPicker
        case selectStroke(CGFloat)
        case undo
        case redo
        case clearAnnotations
        case autoRedact
        case cycleCornerRadius
        case captureWindow
        case ocr(optionHeld: Bool)
        case recognizeLatex
        case toggleInPlaceTranslate
        case translateWindow
        case startLongShot
        case startRecording
        case selectRecordingFormat(RecordingFormat)
        case toggleRecordingHUD
        case confirmBeginRecording
        case exitRecordingMode
        case pin
        case save
        case quickSave
        case cancel
        case confirmCopy
    }

    struct HitItem {
        let rect: CGRect
        let tooltip: String
        let enabled: Bool
        let draw: (CGContext, CGRect, Bool) -> Void
        let action: Action
    }

    var onAction: ((Action) -> Void)?
    var onDraggedOrigin: ((NSPoint) -> Void)?

    var activeTool: ToolKind? {
        didSet {
            if let t = activeTool { rememberGroupChoice(t) }
            if oldValue != activeTool { markItemsDirty() }
        }
    }
    var lastShapeTool: ToolKind = .rect
    var lastBrushTool: ToolKind = .pen
    var lastRedactTool: ToolKind = .mosaic

    var textCapsule: Bool = false { didSet { if oldValue != textCapsule { markItemsDirty() } } }
    var inPlaceTranslateActive: Bool = false { didSet { if oldValue != inPlaceTranslateActive { markItemsDirty() } } }
    var ocrPresentation: OCRDefaultPresentation = .silentCopy { didSet { if oldValue != ocrPresentation { markItemsDirty() } } }
    var translateAutoOpenDualPane: Bool = false { didSet { if oldValue != translateAutoOpenDualPane { markItemsDirty() } } }
    var nextStepNumber: Int = 1 { didSet { if oldValue != nextStepNumber { markItemsDirty() } } }
    var colorIndex: Int = 0 { didSet { if oldValue != colorIndex { markItemsDirty() } } }
    var customColor: RGBAColor? { didSet { if oldValue != customColor { markItemsDirty() } } }
    var colorPickerActive = false { didSet { if oldValue != colorPickerActive { markItemsDirty() } } }
    lazy var colorPickerButton = ColorPickButton(
        frame: .zero, label: L("取色器"), target: self, action: #selector(toggleColorPicker)
    )

    @objc private func toggleColorPicker() {
        FloatingTooltipHUD.hide(for: self)
        onAction?(.toggleColorPicker)
    }

    var eyedropperActive: Bool = false { didSet { if oldValue != eyedropperActive { markItemsDirty() } } }
    var lineWidth: CGFloat = 3.0 { didSet { if oldValue != lineWidth { markItemsDirty() } } }
    var cornerRadiusPt: CGFloat = 0 { didSet { if oldValue != cornerRadiusPt { markItemsDirty() } } }
    var backdropStyle: BackdropStyle = .none { didSet { if oldValue != backdropStyle { markItemsDirty() } } }
    var canUndo: Bool = false { didSet { if oldValue != canUndo { markItemsDirty() } } }
    var canRedo: Bool = false { didSet { if oldValue != canRedo { markItemsDirty() } } }
    /// 最左端撤销 / 重做（含分隔线）当前占的宽度；收起时为 0。放置方据此让其余按钮在它们出现或收起时保持原位
    var leadingUndoWidth: CGFloat = 0
    /// 撤销 / 重做收起时它们本该占的宽度；显示时为 0
    var hiddenUndoWidth: CGFloat = 0
    var pinHint: String = "⌥T" { didSet { if oldValue != pinHint { markItemsDirty() } } }
    var canvasKeyMap: [CanvasAction: String] = CanvasAction.defaultMap { didSet { if oldValue != canvasKeyMap { markItemsDirty() } } }
    var isPinEditorMode: Bool = false { didSet { if oldValue != isPinEditorMode { markItemsDirty() } } }
    var showsDragHandle: Bool = true { didSet { if oldValue != showsDragHandle { markItemsDirty() } } }

    func keyUpper(_ action: CanvasAction) -> String {
        (canvasKeyMap[action] ?? action.defaultKey).uppercased()
    }
    var isRecordingMode: Bool = false { didSet { if oldValue != isRecordingMode { markItemsDirty() } } }
    var isCaptureMode: Bool { !isPinEditorMode && !isRecordingMode }
    var recordingFormat: RecordingFormat = .gif { didSet { if oldValue != recordingFormat { markItemsDirty() } } }
    var recordingHUDEnabled: Bool = true { didSet { if oldValue != recordingHUDEnabled { markItemsDirty() } } }

    var items: [HitItem] = []
    private var itemsDirty = true
    private var hoveredIndex: Int?
    private var isDraggingBar = false
    private var dragMouseStart: NSPoint = .zero
    private var dragOriginStart: NSPoint = .zero

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    static let barHeight: CGFloat = 34
    static let gripWidth: CGFloat = 15

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 540, height: Self.barHeight))
        wantsLayer = true
        layer?.masksToBounds = false
        addSubview(colorPickerButton)
        rebuildItems()
        itemsDirty = false
    }

    @available(*, unavailable)
    required convenience init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func rememberGroupChoice(_ tool: ToolKind) {
        switch tool {
        case .rect, .ellipse, .spotlight: lastShapeTool = tool
        case .pen, .highlighter, .line: lastBrushTool = tool
        case .mosaic, .gaussianBlur: lastRedactTool = tool
        default: break
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    private func markItemsDirty() {
        itemsDirty = true
        needsDisplay = true
    }

    func refreshState() {
        rebuildItems()
        itemsDirty = false
        needsDisplay = true
    }

    private func ensureItemsUpToDate() {
        if itemsDirty { rebuildItems(); itemsDirty = false }
    }

    override var isHidden: Bool {
        didSet { if isHidden { clearHover() } }
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(atLocalPoint: convert(event.locationInWindow, from: nil))
    }

    /// 统一悬停驱动入口（兼容 120Hz VSync 零延迟直推与 AppKit mouseMoved，彻底消除非激活面板 hover 掉帧与迟钝）
    func updateHover(atLocalPoint p: CGPoint) {
        guard !isDraggingBar else { return }
        ensureItemsUpToDate()
        let idx = items.firstIndex(where: { $0.rect.contains(p) && $0.enabled })
        let onGrip = (showsDragHandle && idx == nil && p.x <= Self.gripWidth + 2)
        if idx != nil {
            NSCursor.pointingHand.set()
        } else if onGrip {
            NSCursor.openHand.set()
        } else {
            NSCursor.arrow.set()
        }
        if idx != hoveredIndex {
            let oldIdx = hoveredIndex
            hoveredIndex = idx
            if let o = oldIdx, items.indices.contains(o) { setNeedsDisplay(items[o].rect.insetBy(dx: -3, dy: -3)) }
            if let n = idx, items.indices.contains(n) { setNeedsDisplay(items[n].rect.insetBy(dx: -3, dy: -3)) }
        }
        if let n = idx, items.indices.contains(n) {
            FloatingTooltipHUD.show(items[n].tooltip, anchorRectInView: items[n].rect, of: self)
        } else if onGrip {
            FloatingTooltipHUD.show(L("按住拖拽移动工具栏位置"), anchorRectInView: CGRect(x: 0, y: 0, width: Self.gripWidth, height: bounds.height), of: self)
        } else {
            FloatingTooltipHUD.hide(for: self)
        }
    }

    func clearHover() {
        FloatingTooltipHUD.hide(for: self)
        if let old = hoveredIndex {
            hoveredIndex = nil
            if items.indices.contains(old) { setNeedsDisplay(items[old].rect.insetBy(dx: -3, dy: -3)) }
            else { needsDisplay = true }
        }
    }

    override func mouseExited(with event: NSEvent) { clearHover() }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { clearHover() }
    }

    override func mouseDown(with event: NSEvent) {
        FloatingTooltipHUD.hide(for: self)
        ensureItemsUpToDate()
        let p = convert(event.locationInWindow, from: nil)
        if showsDragHandle, p.x <= Self.gripWidth + 2 {
            isDraggingBar = true
            dragMouseStart = NSEvent.mouseLocation
            dragOriginStart = isPinEditorMode
                ? (window.map { NSPoint(x: $0.frame.minX, y: $0.frame.minY + frame.minY) } ?? .zero)
                : frame.origin
            NSCursor.closedHand.push()
            return
        }
        guard let item = items.first(where: { $0.rect.contains(p) && $0.enabled }) else { return }
        if case .quickSave = item.action, event.modifierFlags.contains(.option) {
            onAction?(.save)
        } else if case .ocr = item.action {
            onAction?(.ocr(optionHeld: event.modifierFlags.contains(.option)))
        } else if case .toggleInPlaceTranslate = item.action {
            let openDual = event.modifierFlags.contains(.option) ? !translateAutoOpenDualPane : (translateAutoOpenDualPane && !inPlaceTranslateActive)
            onAction?(openDual ? .translateWindow : .toggleInPlaceTranslate)
        } else {
            onAction?(item.action)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDraggingBar else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - dragMouseStart.x
        if isPinEditorMode {
            let dy = now.y - dragMouseStart.y
            onDraggedOrigin?(NSPoint(x: round(dragOriginStart.x + dx), y: round(dragOriginStart.y + dy)))
            return
        }
        guard let sup = superview else { return }
        let dy = -(now.y - dragMouseStart.y) // superview (OverlayView) isFlipped = true
        let nx = min(max(6, round(dragOriginStart.x + dx)), sup.bounds.width - bounds.width - 6)
        let ny = min(max(6, round(dragOriginStart.y + dy)), sup.bounds.height - bounds.height - 6)
        let nextOrigin = NSPoint(x: nx, y: ny)
        setFrameOrigin(nextOrigin)
        onDraggedOrigin?(nextOrigin)
    }

    override func mouseUp(with event: NSEvent) {
        if isDraggingBar {
            isDraggingBar = false
            NSCursor.pop()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        ensureItemsUpToDate()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        ctx.saveGState()
        ctx.clip(to: dirtyRect)

        MSnipUITheme.drawPorcelainBar(ctx: ctx, bounds: bounds, fill: isCaptureMode ? MSnipUITheme.captureBar : MSnipUITheme.glassTint)

        if showsDragHandle {
            Self.drawGripDots(ctx: ctx, in: CGRect(x: 4, y: 0, width: Self.gripWidth - 2, height: Self.barHeight))
        }

        for (i, item) in items.enumerated() where item.rect.insetBy(dx: -4, dy: -4).intersects(dirtyRect) {
            item.draw(ctx, item.rect, hoveredIndex == i)
        }
        ctx.restoreGState()
    }
}

// MARK: - 主工具栏自绘与图标渲染

/// 悬浮工具栏（Daylight Porcelain 清爽浅色白底风格）的按钮底色、SF Symbol 位图缓存、拖拽手柄与主操作胶囊绘制
extension ToolbarView {
    static func drawButtonBg(ctx: CGContext, rect: CGRect, active: Bool, hovered: Bool, tint: NSColor? = nil, capture: Bool = false) {
        // 截图栏只在悬停时铺灰底，选中状态由图标颜色表示。
        if capture {
            guard hovered else { return }
        } else if hovered {
            MSnipUITheme.drawHover(ctx: ctx, rect: rect, radius: 8, tint: active ? MSnipUITheme.accent : tint)
            return
        } else if !active {
            return
        }

        ctx.saveGState()
        ctx.setFillColor(MSnipUITheme.toolbarActive.cgColor)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func drawGripDots(ctx: CGContext, in rect: CGRect) {
        ctx.saveGState()
        ctx.setFillColor(MSnipUITheme.inkMuted.withAlphaComponent(0.55).cgColor)
        let cols: [CGFloat] = [round(rect.midX - 2.3), round(rect.midX + 2.3)]
        let rows: [CGFloat] = [round(rect.midY - 4.5), round(rect.midY), round(rect.midY + 4.5)]
        for cx in cols {
            for cy in rows {
                ctx.fillEllipse(in: CGRect(x: cx - 1.0, y: cy - 1.0, width: 2.0, height: 2.0))
            }
        }
        ctx.restoreGState()
    }

    static func drawSmallChevron(ctx: CGContext, x: CGFloat, centerY: CGFloat, active: Bool) {
        ctx.saveGState()
        let tint = active ? MSnipUITheme.accent.withAlphaComponent(0.85) : MSnipUITheme.inkSecondary.withAlphaComponent(0.65)
        ctx.setStrokeColor(tint.cgColor)
        ctx.setLineWidth(1.2)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let cx = round(x * 2.0) * 0.5
        let cy = round(centerY * 2.0) * 0.5
        ctx.move(to: CGPoint(x: cx - 2.0, y: cy - 0.9))
        ctx.addLine(to: CGPoint(x: cx, y: cy + 1.2))
        ctx.addLine(to: CGPoint(x: cx + 2.0, y: cy - 0.9))
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawSymbol(_ name: String, in rect: CGRect, pointSize: CGFloat = 12.2, alpha: CGFloat = 0.94, tint: NSColor = MSnipUITheme.toolbarInk) {
        GeekTheme.drawSymbol(name, pointSize: pointSize, weight: .medium, in: rect, alpha: alpha, tint: tint)
    }

    /// 按 1x / 2x 实图校准笔画重心，偏移只作用于绘制区域。
    static func drawMainIcon(_ name: String, in rect: CGRect, capture: Bool, alpha: CGFloat = 0.96, tint: NSColor = MSnipUITheme.toolbarInk) {
        guard capture else {
            drawToolbarIcon(name, in: rect, alpha: alpha, tint: tint)
            return
        }

        let path: ((CGContext) -> Void)? = switch name {
        case "msnip.function": functionPath
        case "msnip.pin": pinPath
        case "msnip.save": savePath
        case "msnip.translate": translationPath
        default: nil
        }
        if let path {
            drawLineIcon(in: rect, color: tint.withAlphaComponent(alpha), path: path)
            return
        }

        let (size, weight, dx, dy): (CGFloat, NSFont.Weight, CGFloat, CGFloat) = switch name {
        case "scribble": (14, .medium, -0.5, -0.5)
        case "arrow.up.right": (18, .regular, -0.5, 0)
        case "character": (18.5, .regular, 0, -0.5)
        case "eraser.line.dashed": (13, .medium, 0, -0.5)
        case "xmark": (16.5, .regular, 0, 0)
        case "line.diagonal": (16, .medium, 0, 0)
        case "arrow.uturn.backward", "arrow.uturn.forward": (15, .medium, 0, 0)
        case "rectangle", "light.max", "msnip.longshot": (13, .medium, 0, 0)
        case "square.on.square": (13, .semibold, 0, 0)
        case "checkerboard.rectangle": (13, .regular, 0, 0)
        default: (name.hasSuffix(".circle") ? 13.5 : 14, .medium, 0, 0)
        }
        GeekTheme.drawSymbol(name, pointSize: size, weight: weight, in: rect.offsetBy(dx: dx, dy: dy), alpha: alpha, tint: tint)
    }

    private static func drawLineIcon(in rect: CGRect, color: NSColor, path: (CGContext) -> Void) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: rect.midX - 8, y: rect.midY - 8)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(1.35)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        path(ctx)
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// 收紧 ƒ(x) 的字距，让括号与相邻图标等高时仍能留出左右间距。
    private static func functionPath(_ ctx: CGContext) {
        ctx.setLineWidth(1.25)
        ctx.move(to: CGPoint(x: 0, y: 13.5))
        ctx.addCurve(to: CGPoint(x: 2.5, y: 10.5), control1: CGPoint(x: 1.75, y: 13.75), control2: CGPoint(x: 2, y: 13))
        ctx.addLine(to: CGPoint(x: 3.5, y: 5.5))
        ctx.addCurve(to: CGPoint(x: 6, y: 2.5), control1: CGPoint(x: 4, y: 3), control2: CGPoint(x: 4.25, y: 2.25))
        ctx.move(to: CGPoint(x: 1, y: 6.5))
        ctx.addLine(to: CGPoint(x: 5, y: 6.5))

        ctx.move(to: CGPoint(x: 8, y: 2.5))
        ctx.addQuadCurve(to: CGPoint(x: 8, y: 13.5), control: CGPoint(x: 4.5, y: 8))
        ctx.move(to: CGPoint(x: 14, y: 2.5))
        ctx.addQuadCurve(to: CGPoint(x: 14, y: 13.5), control: CGPoint(x: 17.5, y: 8))
        ctx.move(to: CGPoint(x: 9.25, y: 5.5))
        ctx.addLine(to: CGPoint(x: 12.75, y: 10.5))
        ctx.move(to: CGPoint(x: 12.75, y: 5.5))
        ctx.addLine(to: CGPoint(x: 9.25, y: 10.5))
    }

    private static func pinPath(_ ctx: CGContext) {
        ctx.move(to: CGPoint(x: 8.5, y: 1.5))
        ctx.addLine(to: CGPoint(x: 14.5, y: 7.5))
        ctx.move(to: CGPoint(x: 9.5, y: 2.5))
        ctx.addLine(to: CGPoint(x: 5.5, y: 6))
        ctx.addQuadCurve(to: CGPoint(x: 2, y: 7), control: CGPoint(x: 3.5, y: 5.5))
        ctx.addLine(to: CGPoint(x: 9, y: 14))
        ctx.addQuadCurve(to: CGPoint(x: 10, y: 10.5), control: CGPoint(x: 10.5, y: 12.5))
        ctx.addLine(to: CGPoint(x: 13.5, y: 6.5))
        ctx.move(to: CGPoint(x: 5.5, y: 10.5))
        ctx.addLine(to: CGPoint(x: 1.5, y: 14.5))
    }

    private static func savePath(_ ctx: CGContext) {
        ctx.move(to: CGPoint(x: 8, y: 1))
        ctx.addLine(to: CGPoint(x: 8, y: 10))
        ctx.move(to: CGPoint(x: 4.5, y: 6.5))
        ctx.addLine(to: CGPoint(x: 8, y: 10))
        ctx.addLine(to: CGPoint(x: 11.5, y: 6.5))
        ctx.move(to: CGPoint(x: 1.5, y: 10))
        ctx.addArc(tangent1End: CGPoint(x: 1.5, y: 13.5), tangent2End: CGPoint(x: 8, y: 13.5), radius: 1.5)
        ctx.addArc(tangent1End: CGPoint(x: 14.5, y: 13.5), tangent2End: CGPoint(x: 14.5, y: 10), radius: 1.5)
        ctx.addLine(to: CGPoint(x: 14.5, y: 10))
    }

    /// 小尺寸下省去双气泡，给「文」和「A」留出可辨认的笔画间距。
    private static func translationPath(_ ctx: CGContext) {
        ctx.translateBy(x: 0.5, y: 0.5)
        ctx.scaleBy(x: 15.0 / 16, y: 15.0 / 16)
        ctx.move(to: CGPoint(x: 5.5, y: 1))
        ctx.addLine(to: CGPoint(x: 5.5, y: 3))
        ctx.move(to: CGPoint(x: 1, y: 3))
        ctx.addLine(to: CGPoint(x: 10, y: 3))
        ctx.move(to: CGPoint(x: 8.5, y: 3))
        ctx.addQuadCurve(to: CGPoint(x: 1.5, y: 12), control: CGPoint(x: 7.5, y: 9))
        ctx.move(to: CGPoint(x: 3, y: 5.5))
        ctx.addQuadCurve(to: CGPoint(x: 7.5, y: 10.5), control: CGPoint(x: 4.5, y: 9))

        ctx.move(to: CGPoint(x: 8, y: 15))
        ctx.addLine(to: CGPoint(x: 11.5, y: 6.5))
        ctx.addLine(to: CGPoint(x: 15, y: 15))
        ctx.move(to: CGPoint(x: 9.25, y: 12))
        ctx.addLine(to: CGPoint(x: 13.75, y: 12))
    }

    /// 贴图、录屏、二级工具栏和浮层图标按各自的基准字号绘制。
    static func drawToolbarIcon(_ name: String, in rect: CGRect, baseSize: CGFloat = 14.0, alpha: CGFloat = 0.96, tint: NSColor = MSnipUITheme.toolbarInk) {
        let (delta, weight): (CGFloat, NSFont.Weight) = {
            switch name {
            case "pencil":
                return (1.0, .semibold)
            case "arrow.up.right":
                return (0.0, .semibold)
            case "character":
                return (0.5, .semibold)
            case "xmark":
                return (-0.5, .semibold)
            case "text.viewfinder", "function", "character.bubble":
                return (1.0, .medium)
            case "checkerboard.rectangle", "drop.circle", "eraser", "pin", "square.and.arrow.down", "cursorarrow.click.2", "camera.viewfinder":
                return (0.5, .medium)
            default:
                if name.hasSuffix(".circle") { return (1.0, .medium) }
                return (0.0, .medium)
            }
        }()
        GeekTheme.drawSymbol(name, pointSize: baseSize + delta, weight: weight, in: rect, alpha: alpha, tint: tint)
    }

    static func drawEyedropperItem(
        ctx: CGContext,
        rect: CGRect,
        active: Bool,
        customColor: RGBAColor?,
        hovered: Bool
    ) {
        drawButtonBg(ctx: ctx, rect: rect, active: active, hovered: hovered, capture: true)
        let tint: NSColor = active ? MSnipUITheme.accent : MSnipUITheme.toolbarInk
        drawSymbol("eyedropper", in: rect, pointSize: 13.5, alpha: 0.96, tint: tint)
        if let c = customColor {
            let dot = CGRect(x: rect.maxX - 8.5, y: rect.maxY - 8.5, width: 6, height: 6)
            ctx.setFillColor(c.cgColor)
            ctx.fillEllipse(in: dot)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(1.2)
            ctx.strokeEllipse(in: dot)
        }
    }

    /// 绘制二级样式栏内的连续大小进度条（紧随大中小快选圆点之后：绿色滑块 + 右侧等宽数值读数）
    static func drawSubbarSizeSlider(
        ctx: CGContext,
        boundsH: CGFloat,
        trackMinX: CGFloat,
        trackMaxX: CGFloat,
        labelX: CGFloat,
        ratio: CGFloat,
        readout: String,
        highlighted: Bool
    ) {
        let cy = boundsH * 0.5
        ctx.saveGState()

        let trackH: CGFloat = 4.5
        let trackW = trackMaxX - trackMinX
        let trackRect = CGRect(x: trackMinX, y: round(cy - trackH * 0.5), width: trackW, height: trackH)
        let bgPath = CGPath(roundedRect: trackRect, cornerWidth: 2.25, cornerHeight: 2.25, transform: nil)
        ctx.setFillColor(MSnipUITheme.sidebarBg.cgColor)
        ctx.addPath(bgPath); ctx.fillPath()
        ctx.setStrokeColor(MSnipUITheme.borderHairline.cgColor)
        ctx.setLineWidth(1.0); ctx.addPath(bgPath); ctx.strokePath()

        let fillW = max(0, min(trackW, trackW * ratio))
        if fillW > 1.0 {
            let fillRect = CGRect(x: trackMinX, y: trackRect.minY, width: fillW, height: trackH)
            ctx.setFillColor(MSnipUITheme.accent.cgColor)
            ctx.addPath(CGPath(roundedRect: fillRect, cornerWidth: 2.25, cornerHeight: 2.25, transform: nil))
            ctx.fillPath()
        }

        let thumbR: CGFloat = highlighted ? 6.8 : 5.8
        let thumbX = trackMinX + fillW
        let thumbRect = CGRect(x: thumbX - thumbR, y: cy - thumbR, width: thumbR * 2, height: thumbR * 2)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 3.0, color: NSColor.black.withAlphaComponent(0.20).cgColor)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: thumbRect)
        ctx.restoreGState()
        ctx.setStrokeColor(MSnipUITheme.accent.cgColor)
        ctx.setLineWidth(1.8)
        ctx.strokeEllipse(in: thumbRect.insetBy(dx: 0.5, dy: 0.5))

        let readoutFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        GeekTheme.drawText(
            readout,
            in: CGRect(x: round(labelX), y: 0, width: max(20, GeekTheme.measureTextWidth(readout, font: readoutFont) + 4), height: boundsH),
            font: readoutFont,
            color: MSnipUITheme.inkPrimary
        )
        ctx.restoreGState()
    }

    /// 录屏模式下的悬浮工具栏配置项（GIF/MP4、点击波纹回显、切回截图、退出、数学居中「● 开始录制」主按钮）
    func buildRecordingSetupItems(x: inout CGFloat, y: CGFloat, h: CGFloat, into list: inout [HitItem]) {
        for fmt in RecordingFormat.allCases {
            let active = (recordingFormat == fmt)
            let rect = CGRect(x: x, y: y, width: 42, height: h)
            x += 44
            list.append(HitItem(rect: rect, tooltip: L("录屏输出格式：%@", fmt.badgeTitle), enabled: true, draw: { ctx, r, hov in
                Self.drawButtonBg(ctx: ctx, rect: r, active: active, hovered: hov)
                GeekTheme.drawText(
                    fmt.badgeTitle,
                    in: r,
                    font: .monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                    color: active || hov ? MSnipUITheme.inkPrimary : MSnipUITheme.inkSecondary,
                    align: .center
                )
            }, action: .selectRecordingFormat(fmt)))
        }
        let hudTip = recordingHUDEnabled
            ? L("已开启：录屏显示点击波纹与按键提示（点击关闭）")
            : L("已关闭：点击开启录屏点击波纹与按键提示")
        list.append(iconAction(
            x: &x, y: y, h: h, symbol: "cursorarrow.click.2", tip: hudTip, enabled: true,
            active: recordingHUDEnabled, tint: recordingHUDEnabled ? MSnipUITheme.accent : nil, action: .toggleRecordingHUD
        ))
        x = appendDivider(at: x, into: &list)
        list.append(iconAction(x: &x, y: y, h: h, symbol: "camera.viewfinder", tip: L("切回截图工具栏 (%@)", keyUpper(.record)), enabled: true, tint: MSnipUITheme.toolbarInk, action: .exitRecordingMode))
        list.append(iconAction(x: &x, y: y, h: h, symbol: "xmark", tip: L("直接退出录屏 (%@)", keyUpper(.cancel)), enabled: true, tint: MSnipUITheme.danger, action: .cancel))
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let label = L("开始录制")
        let tw = GeekTheme.measureTextWidth(label, font: font)
        let recW = max(88, ceil(7.0 + 6.0 + tw + 18))
        let recRect = CGRect(x: x + 2, y: y, width: recW, height: h)
        x += 2 + recW
        list.append(HitItem(rect: recRect, tooltip: L("开始录制当前选区 (↩ / 双击选区)"), enabled: true, draw: { ctx, r, hov in
            MSnipUITheme.drawPrimaryCTA(ctx: ctx, rect: r, recording: true, hovered: hov)
            let sx = GeekTheme.snap(r.midX - (7.0 + 6.0 + tw) * 0.5)
            MSnipUITheme.drawStatusDot(ctx: ctx, center: CGPoint(x: sx + 3.5, y: r.midY), color: .white, halo: false)
            GeekTheme.drawText(label, in: CGRect(x: sx + 13, y: r.minY, width: tw + 2, height: r.height), font: font, color: .white)
        }, action: .confirmBeginRecording))
    }
}
