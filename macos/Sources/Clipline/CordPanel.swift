import AppKit

/// 顶边那根"下拉绳"。对应原版 `AnchorLine`：位于工作区宽度 2/3 处，
/// 可悬停、可点击，但绝不激活本应用、绝不抢焦点。
final class CordPanel: NSPanel {
    private let cordView = CordView()
    private(set) var isShown = false

    var onPull: (() -> Void)?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Metrics.cordWidth, height: Metrics.cordHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        contentView = cordView

        cordView.onPull = { [weak self] in self?.onPull?() }
        layoutOnPrimaryScreen()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func layoutOnPrimaryScreen() {
        guard let screen = NSScreen.screens.first else { return }
        let work = screen.visibleFrame
        let centerX = work.minX + work.width * Metrics.cordRatio
        setFrame(
            NSRect(
                x: centerX - Metrics.cordWidth / 2,
                y: work.maxY - Metrics.cordHeight,
                width: Metrics.cordWidth,
                height: Metrics.cordHeight
            ),
            display: false
        )
        Log.write("G4 cord placed frame=\(frame) ratio=\(Metrics.cordRatio)")
    }

    func setShown(_ shown: Bool) {
        guard shown != isShown else { return }
        isShown = shown
        if shown {
            orderFrontRegardless()
        } else {
            orderOut(nil)
        }
        Log.write("G4 cord visible=\(shown)")
    }
}

private final class CordView: NSView {
    var onPull: (() -> Void)?
    private var hovered = false {
        didSet { needsDisplay = true }
    }
    private var trackingAreaRef: NSTrackingArea?

    /// 必须是 **非翻转** 坐标系：`SVGPath.fitted` 自己做了一次 y 翻转（`d: -scale`
    /// 且锚在 `rect.maxY`），它假设目标空间是 y 轴向上的。这条视图若设成
    /// `isFlipped = true`，AppKit 会先把 CTM 翻一次，叠加起来就变成上下镜像——
    /// 表现为"圆环在上面、绳子垂在下面"，看着像只倒挂的气球。
    override var isFlipped: Bool { false }

    override var acceptsFirstResponder: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        CardPainter.drawCord(in: bounds, hovered: hovered)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        onPull?()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
    }

    override func mouseUp(with event: NSEvent) {
        onPull?()
    }
}

/// 首次使用的引导气泡：细绳下方一行字，首次成功展开后永久消失。
final class OnboardingTipPanel: NSPanel {
    private let tipView = OnboardingTipView()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 52),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        contentView = tipView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func refreshLanguage() {
        tipView.needsDisplay = true
    }

    func place(below cord: CordPanel) {
        guard let screen = NSScreen.screens.first else { return }
        let work = screen.visibleFrame
        var x = cord.frame.midX - frame.width / 2
        x = min(max(x, work.minX + 8), work.maxX - frame.width - 8)
        let y = cord.frame.minY - frame.height - 2
        setFrameOrigin(NSPoint(x: x, y: y))
        Log.write("G4 onboarding tip placed frame=\(frame)")
    }

    func show() {
        orderFrontRegardless()
    }

    func dismiss() {
        guard isVisible else { return }
        orderOut(nil)
        Log.write("G4 onboarding tip dismissed")
    }
}

private final class OnboardingTipView: NSView {
    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9)
        NSColor(srgbRed: 0x1F / 255, green: 0x22 / 255, blue: 0x26 / 255, alpha: 0.8).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.4).setStroke()
        path.lineWidth = 1
        path.stroke()

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style,
        ]
        (Lang.t("tip.onboarding") as NSString).draw(
            with: bounds.insetBy(dx: 10, dy: 4),
            options: [.usesLineFragmentOrigin],
            attributes: attributes
        )
    }
}

enum OnboardingState {
    private static var marked = false

    static var needsTip: Bool {
        if marked { return false }
        let exists = FileManager.default.fileExists(atPath: AppPaths.onboardedFlag.path)
        Log.write("G4 onboarding flag exists=\(exists) path=\(AppPaths.onboardedFlag.path)")
        return !exists
    }

    static func markOnboarded() {
        guard !marked else { return }
        marked = true
        AppPaths.ensureSupportDirectory()
        let stamp = ISO8601DateFormatter().string(from: Date())
        do {
            try stamp.write(to: AppPaths.onboardedFlag, atomically: true, encoding: .utf8)
            Log.write("G4 onboarded flag written，气泡不再出现")
        } catch {
            Log.write("G4 onboarding flag write failed: \(error.localizedDescription)")
        }
    }
}
