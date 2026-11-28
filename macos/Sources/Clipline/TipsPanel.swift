import AppKit

/// 菜单栏"使用小 tips"弹出的说明面板，对应原版 `TipsPanel`。
/// 卡片上不再挂提示卡，用法集中在这里；点一下或 12 秒后自动收起，全程不抢焦点。
final class TipsPanel: NSPanel {
    private let tipsView = TipsView()
    private var hideTimer: Timer?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: TipsView.width, height: 200),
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
        contentView = tipsView

        tipsView.onDismiss = { [weak self] in self?.hideTips() }
        resizeToFit()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func toggle() {
        if isVisible {
            hideTips()
        } else {
            showTips()
        }
    }

    func refreshLanguage() {
        tipsView.needsDisplay = true
        resizeToFit()
        if isVisible {
            placeAboveDock()
        }
    }

    private func showTips() {
        resizeToFit()
        placeAboveDock()
        orderFrontRegardless()
        hideTimer?.invalidate()
        let timer = Timer(timeInterval: 12, repeats: false) { [weak self] _ in
            self?.hideTips()
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
        Log.write("G6 tips shown frame=\(frame)")
    }

    private func hideTips() {
        hideTimer?.invalidate()
        hideTimer = nil
        guard isVisible else { return }
        orderOut(nil)
        Log.write("G6 tips hidden")
    }

    /// 贴主屏工作区右下角（Dock 之上）。不触碰 Dock，也不占焦点。
    private func placeAboveDock() {
        guard let screen = NSScreen.screens.first else { return }
        let work = screen.visibleFrame
        setFrameOrigin(NSPoint(
            x: work.maxX - frame.width - 16,
            y: work.minY + 16
        ))
    }

    private func resizeToFit() {
        let height = TipsView.measureHeight()
        setFrame(
            NSRect(x: frame.origin.x, y: frame.origin.y, width: TipsView.width, height: height),
            display: true
        )
    }
}

private final class TipsView: NSView {
    static let width: CGFloat = 360
    private static let padding: CGFloat = 16
    private static let lineSpacing: CGFloat = 6

    private static var tipKeys: [String] {
        ["hint.open", "hint.scroll", "hint.click", "hint.doubleClick", "hint.dragImage"]
    }

    private static var showsPermissionLine: Bool {
        !AXIsProcessTrusted()
    }

    var onDismiss: (() -> Void)?

    override var isFlipped: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onDismiss?()
    }

    private static func titleAttributes() -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
    }

    private static func lineAttributes() -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        return [
            .font: NSFont.systemFont(ofSize: 12.5),
            .foregroundColor: NSColor(srgbRed: 0xE8 / 255, green: 0xEC / 255, blue: 0xEF / 255, alpha: 1),
            .paragraphStyle: style,
        ]
    }

    private static func permissionAttributes() -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        return [
            .font: NSFont.systemFont(ofSize: 11.5),
            .foregroundColor: NSColor(srgbRed: 0xF0 / 255, green: 0xC0 / 255, blue: 0x8A / 255, alpha: 1),
            .paragraphStyle: style,
        ]
    }

    private static func height(of text: String, attributes: [NSAttributedString.Key: Any]) -> CGFloat {
        let bounds = (text as NSString).boundingRect(
            with: NSSize(width: width - padding * 2, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return ceil(bounds.height)
    }

    static func measureHeight() -> CGFloat {
        var total: CGFloat = 12
        total += height(of: Lang.t("tips.title"), attributes: titleAttributes())
        total += 8
        for key in tipKeys {
            total += height(of: "· " + Lang.t(key), attributes: lineAttributes())
            total += lineSpacing
        }
        if showsPermissionLine {
            total += 6
            total += height(of: Lang.t("tips.permission"), attributes: permissionAttributes())
        }
        total += 12
        return max(80, total)
    }

    override func draw(_ dirtyRect: NSRect) {
        let shell = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
        NSColor(srgbRed: 0x1F / 255, green: 0x22 / 255, blue: 0x26 / 255, alpha: 0.9).setFill()
        shell.fill()
        NSColor(white: 1, alpha: 0.25).setStroke()
        shell.lineWidth = 1
        shell.stroke()

        var y = bounds.maxY - 12

        let title = Lang.t("tips.title") as NSString
        let titleHeight = Self.height(of: title as String, attributes: Self.titleAttributes())
        title.draw(
            with: NSRect(x: Self.padding, y: y - titleHeight, width: bounds.width - Self.padding * 2, height: titleHeight),
            options: [.usesLineFragmentOrigin],
            attributes: Self.titleAttributes()
        )
        y -= titleHeight + 8

        for key in Self.tipKeys {
            let text = "· " + Lang.t(key)
            let textHeight = Self.height(of: text, attributes: Self.lineAttributes())
            (text as NSString).draw(
                with: NSRect(x: Self.padding, y: y - textHeight, width: bounds.width - Self.padding * 2, height: textHeight),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: Self.lineAttributes()
            )
            y -= textHeight + Self.lineSpacing
        }

        if Self.showsPermissionLine {
            y -= 6
            let text = Lang.t("tips.permission")
            let textHeight = Self.height(of: text, attributes: Self.permissionAttributes())
            (text as NSString).draw(
                with: NSRect(x: Self.padding, y: y - textHeight, width: bounds.width - Self.padding * 2, height: textHeight),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: Self.permissionAttributes()
            )
        }
    }
}

/// 一次性的轻提示（例如"没有辅助功能权限，这次只复制"）。
/// 非激活、点击穿透、2.6 秒自动消失，不打断任何正在进行的输入。
final class ToastPanel: NSPanel {
    private let toastView = ToastView()
    private var hideTimer: Timer?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 40),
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
        contentView = toastView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(_ message: String) {
        // 没有屏幕就没有"指针附近"可言（例如无头会话里跑了 GUI 分支），直接不弹。
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.screens.first
        else { return }

        let size = ToastView.measure(message)
        setFrame(NSRect(x: frame.origin.x, y: frame.origin.y, width: size.width, height: size.height), display: false)
        toastView.message = message

        let work = screen.visibleFrame
        var x = mouse.x - size.width / 2
        var y = mouse.y - size.height - 28
        x = min(max(x, work.minX + 8), work.maxX - size.width - 8)
        y = min(max(y, work.minY + 8), work.maxY - size.height - 8)
        setFrameOrigin(NSPoint(x: x, y: y))

        orderFrontRegardless()
        hideTimer?.invalidate()
        let timer = Timer(timeInterval: 2.6, repeats: false) { [weak self] _ in
            self?.orderOut(nil)
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
        Log.write("toast shown: \(message)")
    }
}

private final class ToastView: NSView {
    var message = "" {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { false }

    private static func attributes() -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        return [
            .font: NSFont.systemFont(ofSize: 12.5),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style,
        ]
    }

    static func measure(_ text: String) -> NSSize {
        let maxWidth: CGFloat = 340
        let bounds = (text as NSString).boundingRect(
            with: NSSize(width: maxWidth - 24, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes()
        )
        return NSSize(width: min(maxWidth, ceil(bounds.width) + 24), height: ceil(bounds.height) + 16)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9)
        NSColor(srgbRed: 0x1F / 255, green: 0x22 / 255, blue: 0x26 / 255, alpha: 0.9).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.28).setStroke()
        path.lineWidth = 1
        path.stroke()

        (message as NSString).draw(
            with: bounds.insetBy(dx: 12, dy: 8),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: Self.attributes()
        )
    }
}
