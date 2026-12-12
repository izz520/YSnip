import AppKit
import CoreGraphics
import Foundation
import MSnipCore
import QuartzCore

/// 随窗口 effectiveAppearance 切换的 SnowAir 配色。
enum MSnipUITheme {
    static func rgb(_ hex: Int, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    static func dyn(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { app in
            app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    static let canvasBg       = dyn(light: rgb(0xF3F3F3), dark: rgb(0x262626))
    static let sidebarBg      = canvasBg
    static let cardBg         = dyn(light: .white, dark: rgb(0x171717))
    static let cardSolid      = cardBg
    static let subtleFill     = dyn(light: rgb(0xF5F4F4), dark: rgb(0x262626))
    static let inputWellBg    = dyn(light: rgb(0xFAFAFA), dark: rgb(0x232323))
    static let transWellFill  = inputWellBg

    // 在实际玻璃底色上叠加明暗差，避免固定灰色与透进来的背景重合。
    static let hoverFill      = dyn(light: .black.withAlphaComponent(0.14), dark: .white.withAlphaComponent(0.18))
    static let controlHover   = dyn(light: rgb(0xDEDEE1), dark: rgb(0x49494D))
    static let borderHairline = dyn(light: rgb(0xEEEEEE), dark: rgb(0x2E2E2E))
    static let borderStrong   = dyn(light: .black.withAlphaComponent(0.16), dark: .white.withAlphaComponent(0.16))

    static let glassTint      = dyn(light: .white.withAlphaComponent(0.78), dark: rgb(0x1E1E1F, alpha: 0.36))
    static let menuSelection  = dyn(light: rgb(0xF4F4F5), dark: rgb(0x363635))
    static let captureBar     = dyn(light: .white, dark: rgb(0x1E1E1F))
    static let toolbarActive  = dyn(light: rgb(0xE5E5E5), dark: rgb(0x333333))
    static let toolbarInk     = dyn(light: rgb(0x515151), dark: rgb(0xE0E0E5))
    static let hudBg          = rgb(0x1E1E1E, alpha: 0.75)
    static let hudInk         = NSColor.white.withAlphaComponent(0.90)

    static let inkPrimary     = dyn(light: rgb(0x09090B), dark: rgb(0xFAFAFA))
    static let inkSecondary   = dyn(light: rgb(0x71717A), dark: rgb(0xA3A3A3))
    static let inkMuted       = dyn(light: rgb(0xA1A1AA), dark: rgb(0x737373))
    static let inkTrans       = inkPrimary
    static let primary        = dyn(light: rgb(0x18181B), dark: rgb(0xFAFAFA))
    static let primaryHover   = dyn(light: rgb(0x3F3F46), dark: rgb(0xD4D4D8))
    static let primaryInk     = dyn(light: rgb(0xFAFAFA), dark: rgb(0x171717))

    static let accent         = rgb(0x34C759)
    static let accentHover    = dyn(light: rgb(0x248A3D), dark: rgb(0x5BE37A))
    static let activeSoftFill = dyn(light: accent.withAlphaComponent(0.12), dark: accent.withAlphaComponent(0.18))
    static let success        = dyn(light: rgb(0x5EC322), dark: rgb(0x4ADE80))
    static let successInk     = dyn(light: rgb(0x248A3D), dark: rgb(0x4ADE80))
    static let warning        = dyn(light: rgb(0xD87706), dark: rgb(0xF59E0B))
    static let danger         = rgb(0xEF4444)

    // MARK: - CoreGraphics Primitives

    static func drawHover(ctx: CGContext, rect: CGRect, radius: CGFloat, tint: NSColor? = nil) {
        ctx.saveGState()
        // 彩色图标保留高对比度底色，用同色描边提示悬停。
        ctx.setFillColor((tint == nil ? hoverFill : cardSolid).cgColor)
        ctx.setStrokeColor((tint?.withAlphaComponent(0.72) ?? borderStrong).cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.drawPath(using: .fillStroke)
        ctx.restoreGState()
    }

    static func drawPorcelainBar(ctx: CGContext, bounds: CGRect, radius: CGFloat = 10, fill: NSColor = glassTint) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let cr = min(radius, min(r.width, r.height) * 0.5)
        ctx.saveGState()
        ctx.setFillColor(fill.cgColor)
        ctx.setStrokeColor(toolbarInk.withAlphaComponent(0.15).cgColor)
        ctx.setLineWidth(1)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: cr, cornerHeight: cr, transform: nil))
        ctx.drawPath(using: .fillStroke)
        ctx.restoreGState()
    }

    /// 浮层克制轻入场微动效（110ms 淡入 + 2.5pt 轻位移动画；纯 GPU 图层动画，不改变逻辑 frame、零命中延迟，尊重系统「减弱动态效果」）
    static func animateFloatingReveal(_ view: NSView, dy: CGFloat = 2.5) {
        guard view.window != nil,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let layer = view.layer else { return }
        if let bar = view as? GlassBarView { animateFloatingReveal(bar.backdrop, dy: dy) }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.0
        fade.toValue = 1.0
        fade.duration = 0.11
        fade.timingFunction = timing

        let slide = CABasicAnimation(keyPath: "transform.translation.y")
        slide.fromValue = dy
        slide.toValue = 0.0
        slide.duration = 0.11
        slide.timingFunction = timing

        layer.removeAnimation(forKey: "msnipRevealFade")
        layer.removeAnimation(forKey: "msnipRevealSlide")
        layer.add(fade, forKey: "msnipRevealFade")
        layer.add(slide, forKey: "msnipRevealSlide")
    }

    /// 设置页签与子页切换的方向性轻滑入 + 淡入微动效（纯 GPU 图层动画，不改 frame、不延迟交互，自动遵循减弱动态效果）
    static func animateTabPageEntrance(_ view: NSView, fromDirection dir: CGFloat) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.0
        fade.toValue = 1.0
        fade.duration = 0.16
        fade.timingFunction = timing

        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        slide.fromValue = dir * 16.0
        slide.toValue = 0.0
        slide.duration = 0.19
        slide.timingFunction = timing

        layer.removeAnimation(forKey: "msnipTabFade")
        layer.removeAnimation(forKey: "msnipTabSlide")
        layer.add(fade, forKey: "msnipTabFade")
        layer.add(slide, forKey: "msnipTabSlide")
    }

    static func drawPrimaryCTA(ctx: CGContext, rect: CGRect, radius: CGFloat = 8, recording: Bool = false, hovered: Bool) {
        let fill: NSColor
        if recording {
            fill = hovered ? rgb(0xDC2626) : danger
        } else {
            fill = hovered ? primaryHover : primary
        }

        let cr = min(radius, min(rect.width, rect.height) * 0.5)
        ctx.saveGState()
        ctx.setFillColor(fill.cgColor)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: cr, cornerHeight: cr, transform: nil))
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// 商业级定制菜单栏矢量图标（「非对称双层取景快门 + 右上快门星点」，自带立体层叠辨识度，原生自适应 @1x/@2x 与浅/深色菜单栏）
    static func menuBarIcon(recording: Bool = false) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let ink = recording ? NSColor.labelColor : NSColor.black

            // 1) 后层左上同心圆弧取景 L 框（象征裁切与选区）
            let back = CGMutablePath()
            back.move(to: CGPoint(x: 2.2, y: 6.2))
            back.addLine(to: CGPoint(x: 2.2, y: 13.1))
            back.addArc(tangent1End: CGPoint(x: 2.2, y: 15.8), tangent2End: CGPoint(x: 4.9, y: 15.8), radius: 2.7)
            back.addLine(to: CGPoint(x: 11.6, y: 15.8))
            ctx.setStrokeColor(ink.cgColor)
            ctx.setLineWidth(1.65)
            ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.addPath(back); ctx.strokePath()

            // 2) 前层悬浮实心光学镜头卡片（象征截图贴图与镜头，中空圆孔在 @1x 下依旧锐利）
            let cardRect = CGRect(x: 5.4, y: 2.2, width: 10.6, height: 10.6)
            let card = CGPath(roundedRect: cardRect, cornerWidth: 3.0, cornerHeight: 3.0, transform: nil)
            let holeR: CGFloat = 2.45
            let hole = CGPath(ellipseIn: CGRect(x: cardRect.midX - holeR, y: cardRect.midY - holeR, width: holeR * 2, height: holeR * 2), transform: nil)
            ctx.setFillColor(ink.cgColor)
            ctx.addPath(card); ctx.addPath(hole)
            ctx.fillPath(using: .evenOdd)

            // 3) 右上角标志性快门星点（呼应 AppIcon 珊瑚指示灯；录屏中与镜头中心同步点亮珊瑚红）
            if recording {
                let coral = NSColor(srgbRed: 0.98, green: 0.24, blue: 0.35, alpha: 1.0)
                ctx.setFillColor(coral.cgColor)
                ctx.fillEllipse(in: CGRect(x: cardRect.midX - 1.9, y: cardRect.midY - 1.9, width: 3.8, height: 3.8))
                ctx.fillEllipse(in: CGRect(x: 13.1, y: 13.4, width: 3.1, height: 3.1))
            } else {
                ctx.setFillColor(ink.cgColor)
                ctx.fillEllipse(in: CGRect(x: 13.3, y: 13.5, width: 2.7, height: 2.7))
            }
            return true
        }
        img.isTemplate = !recording
        return img
    }

    static func drawStatusDot(ctx: CGContext, center: CGPoint, color: NSColor, halo: Bool = false) {
        ctx.saveGState()
        if halo {
            ctx.setFillColor(color.withAlphaComponent(0.18).cgColor)
            ctx.fillEllipse(in: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
        }
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: center.x - 3.5, y: center.y - 3.5, width: 7, height: 7))
        ctx.restoreGState()
    }

    static func systemSymbol(_ name: String, pointSize: CGFloat = 14.0) -> NSImage? {
        if name == "msnip.longshot" {
            return longShotVectorSymbol(pointSize: pointSize)
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    /// 滚动长截图定制矢量模板图标（开口向下的取景框 + 居中向上剪刀，复刻经典长截辨识度并对齐 SF Symbols 线宽）
    private static func longShotVectorSymbol(pointSize: CGFloat) -> NSImage {
        let side = max(12.0, ceil(pointSize * 1.12))
        let img = NSImage(size: NSSize(width: side, height: side), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let s = rect.width / 16.0
            let sw = max(1.2, 1.62 * s)
            ctx.saveGState()
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(sw)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            // 1) 上半开口向下的倒 U 形滚动取景框
            let frame = CGMutablePath()
            let cr = 1.25 * s
            frame.move(to: CGPoint(x: 1.9 * s, y: 8.6 * s))
            frame.addLine(to: CGPoint(x: 1.9 * s, y: 2.0 * s + cr))
            frame.addArc(tangent1End: CGPoint(x: 1.9 * s, y: 2.0 * s), tangent2End: CGPoint(x: 1.9 * s + cr, y: 2.0 * s), radius: cr)
            frame.addLine(to: CGPoint(x: 14.1 * s - cr, y: 2.0 * s))
            frame.addArc(tangent1End: CGPoint(x: 14.1 * s, y: 2.0 * s), tangent2End: CGPoint(x: 14.1 * s, y: 2.0 * s + cr), radius: cr)
            frame.addLine(to: CGPoint(x: 14.1 * s, y: 8.6 * s))
            ctx.addPath(frame)
            ctx.strokePath()

            // 2) 下方双剪刀环
            let r = 1.95 * s
            let cy = 12.55 * s
            let lx = 4.9 * s
            let rx = 11.1 * s
            ctx.strokeEllipse(in: CGRect(x: lx - r, y: cy - r, width: r * 2, height: r * 2))
            ctx.strokeEllipse(in: CGRect(x: rx - r, y: cy - r, width: r * 2, height: r * 2))

            // 3) 向上交叉伸入取景框的双刃
            let blades = CGMutablePath()
            blades.move(to: CGPoint(x: 6.25 * s, y: 11.05 * s))
            blades.addLine(to: CGPoint(x: 10.95 * s, y: 5.55 * s))
            blades.move(to: CGPoint(x: 9.75 * s, y: 11.05 * s))
            blades.addLine(to: CGPoint(x: 5.05 * s, y: 5.55 * s))
            ctx.addPath(blades)
            ctx.strokePath()
            ctx.restoreGState()
            return true
        }
        img.isTemplate = true
        return img
    }

    static func menuSymbol(_ name: String, pt: CGFloat = 13) -> NSImage? {
        guard let base = systemSymbol(name, pointSize: pt) else { return nil }
        let cfg = NSImage.SymbolConfiguration(pointSize: pt, weight: .medium)
        let img = base.withSymbolConfiguration(cfg) ?? base
        img.isTemplate = true
        return img
    }
}

extension NSMenuItem {
    private static let setImageVisSel = Selector(("setPreferredImageVisibility:"))
    private static let setImageVisIMP: (@convention(c) (AnyObject, Selector, Int) -> Void)? = {
        guard let m = class_getInstanceMethod(NSMenuItem.self, setImageVisSel) else { return nil }
        return unsafeBitCast(method_getImplementation(m), to: (@convention(c) (AnyObject, Selector, Int) -> Void).self)
    }()

    /// 设置菜单项图标或缩略图，并在 macOS 27+ 显式声明 `preferredImageVisibility = .visible (1)`，避免 `sdk 27.0` 默认隐藏子菜单图标与位图缩略图
    func setVisibleImage(_ img: NSImage?) {
        self.image = img
        if img != nil, let fn = Self.setImageVisIMP {
            fn(self, Self.setImageVisSel, 1)
        }
    }
}

extension MSnipUITheme {

    /// 返回鼠标当前所在的显示器（多屏场景下比 `NSScreen.main` 更准确，后台 `.accessory` 应用也不偏移）
    @MainActor
    static var activeScreen: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    /// 将窗口精确置于鼠标当前所在显示器可视区域的几何正中心（解决 AppKit 原生 `center()` 垂直偏上与多屏错位问题）
    @MainActor
    static func centerOnActiveScreen(_ window: NSWindow) {
        guard let vf = activeScreen?.visibleFrame else {
            window.center()
            return
        }
        window.setFrameOrigin(NSPoint(
            x: round(vf.midX - window.frame.width * 0.5),
            y: round(vf.midY - window.frame.height * 0.5)
        ))
    }
}

/// 清爽浅色白底自定义下拉胶囊选择器（替代生硬的系统旧式 `NSPopUpButton`）
final class LightDropdownPill: NSView {
    var items: [String] = [] { didSet { needsDisplay = true } }
    var itemSubtitles: [String] = [] { didSet { needsDisplay = true } }
    var selectedIndex: Int = 0 { didSet { needsDisplay = true } }
    var customDisplayTitle: String? { didSet { needsDisplay = true } }
    var symbolName: String? { didSet { needsDisplay = true } }
    var fontSize: CGFloat = 12 { didSet { needsDisplay = true } }
    var onSelect: ((Int) -> Void)?
    var onCustomClick: ((NSView) -> Void)?

    private var hovered = false { didSet { needsDisplay = true } }
    private var hoverToolTip: String?
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var toolTip: String? {
        get { hoverToolTip }
        set {
            hoverToolTip = newValue
            super.toolTip = nil
            if hovered { FloatingTooltipHUD.show(newValue, anchorRectInView: bounds, of: self) }
        }
    }

    init(symbol: String? = nil, items: [String] = [], selectedIndex: Int = 0) {
        self.symbolName = symbol
        self.items = items
        self.selectedIndex = selectedIndex
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required convenience init?(coder: NSCoder) { fatalError() }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        FloatingTooltipHUD.show(hoverToolTip, anchorRectInView: bounds, of: self)
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        FloatingTooltipHUD.hide(for: self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            hovered = false
            FloatingTooltipHUD.hide(for: self)
        }
    }

    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
        FloatingTooltipHUD.hide(for: self)
    }

    override func mouseDown(with event: NSEvent) {
        FloatingTooltipHUD.hide(for: self)
        if let custom = onCustomClick {
            custom(self)
            return
        }
        guard !items.isEmpty else { return }
        let opts = items.enumerated().map { idx, title in
            MSnipOptionItem(
                id: "\(idx)",
                title: title,
                subtitle: itemSubtitles.indices.contains(idx) ? itemSubtitles[idx] : nil,
                isSelected: customDisplayTitle == nil && idx == selectedIndex
            )
        }
        MSnipOptionPopover.shared.showSingleSelect(
            anchoredTo: self,
            dark: ResultWindowChrome.prefersDarkAppearance,
            items: opts,
            minWidth: max(168, bounds.width)
        ) { [weak self] idx, _ in
            guard let self, self.items.indices.contains(idx) else { return }
            self.selectedIndex = idx
            self.onSelect?(idx)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let compact = bounds.height <= 23
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let cornerR: CGFloat = compact ? 5.5 : 6.5
        let path = CGPath(roundedRect: r, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
        ctx.saveGState()
        ctx.setFillColor((hovered ? ResultTheme.controlHover : ResultTheme.cardSolid).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor((hovered ? ResultTheme.accent.withAlphaComponent(0.45) : ResultTheme.borderStrong).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(path)
        ctx.strokePath()

        var leftX: CGFloat = compact ? 7 : 9
        if let sym = symbolName {
            let symPt: CGFloat = compact ? 10.5 : 12.0
            let w = max(compact ? 12 : 14, GeekTheme.symbolEntry(sym, pointSize: symPt, weight: .medium)?.pointSize.width ?? (compact ? 12 : 14))
            GeekTheme.drawSymbol(sym, pointSize: symPt, weight: .medium, in: CGRect(x: leftX, y: 0, width: w, height: bounds.height), alpha: 0.92, tint: ResultTheme.accent)
            leftX += w + (compact ? 4 : 5)
        }

        let currentTitle = customDisplayTitle ?? (items.indices.contains(selectedIndex) ? items[selectedIndex] : L("未选择"))
        let rightPad: CGFloat = compact ? 17 : 20
        let textMaxW = max(24, bounds.width - leftX - rightPad)
        GeekTheme.drawText(
            currentTitle,
            in: CGRect(x: leftX, y: 0, width: textMaxW, height: bounds.height),
            font: .systemFont(ofSize: fontSize, weight: .medium),
            color: ResultTheme.inkPrimary
        )

        ToolbarView.drawSmallChevron(ctx: ctx, x: bounds.width - (compact ? 8.5 : 10), centerY: bounds.midY, active: hovered)
        ctx.restoreGState()
    }
}

// MARK: - 全局亮暗外观协调器

extension Notification.Name {
    /// 全局外观（明亮 / 暗黑 / 跟随系统）变更通知，所有打开窗口实时同步
    static let msnipAppearanceDidChange = Notification.Name("top.xy.msnip.appearanceDidChange")
}

/// 全局唯一外观协调器：
/// - 统一托管 `GeekTheme.currentMode` 与 `ResultWindowChrome.prefersDarkAppearance`；
/// - 自动监听 `NSApp.effectiveAppearance`，确保 `.system` 模式下随 macOS 日夜切换实时刷新全部窗口与通知卡片。
@MainActor
final class AppAppearanceCoordinator {
    static let shared = AppAppearanceCoordinator()

    private var onPersistMode: ((AppAppearanceMode) -> Void)?
    private var appAppearanceObs: NSKeyValueObservation?
    private var lastResolvedDark: Bool = false

    private init() {}

    func start(initialMode: AppAppearanceMode, onPersist: @escaping (AppAppearanceMode) -> Void) {
        self.onPersistMode = onPersist
        GeekTheme.currentMode = initialMode
        let dark = GeekTheme.isDark
        ResultWindowChrome.prefersDarkAppearance = dark
        lastResolvedDark = dark

        if appAppearanceObs == nil {
            appAppearanceObs = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in self?.handleSystemAppearanceChanged() }
            }
        }
    }

    @discardableResult
    func setMode(_ mode: AppAppearanceMode, persist: Bool) -> Bool {
        let modeChanged = (GeekTheme.currentMode != mode)
        GeekTheme.currentMode = mode
        let dark = GeekTheme.isDark
        let resolvedChanged = (dark != lastResolvedDark)
        ResultWindowChrome.prefersDarkAppearance = dark
        lastResolvedDark = dark
        if persist { onPersistMode?(mode) }
        if modeChanged || resolvedChanged {
            broadcastChange()
            return true
        }
        return false
    }

    func toggleDarkLight() {
        setMode(GeekTheme.isDark ? .light : .dark, persist: true)
    }

    private func handleSystemAppearanceChanged() {
        guard GeekTheme.currentMode == .system else { return }
        let dark = GeekTheme.isDark
        guard dark != lastResolvedDark else { return }
        lastResolvedDark = dark
        ResultWindowChrome.prefersDarkAppearance = dark
        broadcastChange()
    }

    private static let floatingPanelID = NSUserInterfaceItemIdentifier("MSnip.GeekThemedFloatingPanel")

    @MainActor
    static func bindFloatingPanelAppearance(_ panel: NSWindow) {
        panel.identifier = floatingPanelID
        panel.appearance = GeekTheme.windowAppearance
    }

    private func broadcastChange() {
        ToastHUD.refreshAppearanceIfVisible()
        let targetApp = GeekTheme.windowAppearance
        for win in NSApp.windows where win.identifier == Self.floatingPanelID {
            win.appearance = targetApp
            if let root = win.contentView { ResultWindowChrome.invalidateSubtree(root) }
        }
        NotificationCenter.default.post(name: .msnipAppearanceDidChange, object: nil)
    }
}
