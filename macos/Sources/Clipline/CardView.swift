import AppKit

/// 一张便签。对应原版 `CardView`：
/// 单击复制、双击直贴、拖动出绳、右键菜单，且**永不抢焦点**。
///
/// 视图比卡片本体四周各大 20pt（阴影留白 + 夹子溢出），
/// 但命中测试只认卡片本体，否则相邻卡片之间的空隙会误触。
final class CardView: NSView {
    let item: ClipItem
    weak var panel: LinePanel?

    private var pressPoint = NSPoint.zero
    private var isDragging = false

    init(item: ClipItem, panel: LinePanel) {
        self.item = item
        self.panel = panel
        super.init(frame: NSRect(origin: .zero, size: NSSize(width: Metrics.viewWidth, height: Metrics.viewHeight)))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { false }

    override var acceptsFirstResponder: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        CardPainter.drawCard(item, in: Metrics.bodyInView)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // 淡到看不见的卡片不该继续吃点击：否则用户点的是空气，绳子上却毫无反应。
        guard alphaValue > 0.5, let superview else { return nil }
        let local = convert(point, from: superview)
        return Metrics.bodyInView.contains(local) ? self : nil
    }

    /// 摆位时同时把图层锚点钉在"卡片顶边中点"（也就是夹子咬住绳子的位置），
    /// 这样轻摇是绕夹子转，而不是绕卡片中心转。
    func place(at origin: NSPoint) {
        setFrameOrigin(origin)
        guard let layer else { return }
        layer.anchorPoint = CGPoint(
            x: 0.5,
            y: (Metrics.shadowPadding + Metrics.cardHeight) / Metrics.viewHeight
        )
        layer.position = CGPoint(
            x: origin.x + Metrics.viewWidth / 2,
            y: origin.y + Metrics.shadowPadding + Metrics.cardHeight
        )
    }

    /// 四段阻尼摆动，对应原版 `StartSwing` 的关键帧（-2.4° → 1.5° → -0.8° → 0）。
    func startSwing(delay: TimeInterval) {
        guard let layer else { return }
        let animation = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        animation.values = [0, -0.0419, 0.0262, -0.0140, 0]
        animation.keyTimes = [0, 0.178, 0.422, 0.689, 1]
        animation.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
        ]
        animation.duration = 0.9
        animation.beginTime = CACurrentMediaTime() + delay
        animation.fillMode = .backwards
        layer.add(animation, forKey: "swing")
    }

    // MARK: - 鼠标

    override func mouseDown(with event: NSEvent) {
        pressPoint = convert(event.locationInWindow, from: nil)
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isDragging else { return }
        let point = convert(event.locationInWindow, from: nil)
        let dx = point.x - pressPoint.x
        let dy = point.y - pressPoint.y
        guard hypot(dx, dy) > 3 else { return }

        isDragging = true
        startDrag(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        if isDragging {
            isDragging = false
            return
        }

        let before = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
        if event.clickCount >= 2 {
            ClipboardWriter.paste(
                item,
                watcher: panel?.watcher,
                onDegraded: { [weak self] in self?.panel?.showPasteDegradedHint() },
                onGranted: { [weak self] in self?.panel?.showPasteGrantedHint() }
            )
        } else {
            ClipboardWriter.copy(item, watcher: panel?.watcher)
        }
        let after = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
        Log.write("G1 focus check item=\(item.label) before=\(before) after=\(after) unchanged=\(before == after)")
    }

    override func rightMouseDown(with event: NSEvent) {
        Log.write("right press item=\(item.label) focus=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?")")
        let menu = NSMenu()

        let copyItem = NSMenuItem(title: Lang.t("ctx.copy"), action: #selector(copyFromMenu), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        let removeItem = NSMenuItem(title: Lang.t("ctx.remove"), action: #selector(removeFromMenu), keyEquivalent: "")
        removeItem.target = self
        menu.addItem(removeItem)

        menu.popUp(positioning: nil, at: convert(event.locationInWindow, from: nil), in: self)
    }

    @objc private func copyFromMenu() {
        ClipboardWriter.copy(item, watcher: panel?.watcher)
    }

    @objc private func removeFromMenu() {
        panel?.remove(item)
    }

    // MARK: - 拖出

    private func startDrag(with event: NSEvent) {
        let entry = ClipboardWriter.pasteboardItem(for: item)
        let draggingItem = NSDraggingItem(pasteboardWriter: entry)
        draggingItem.setDraggingFrame(
            Metrics.bodyInView,
            contents: CardPainter.snapshot(item, size: Metrics.bodyInView.size)
        )

        panel?.dragInProgress = true
        Log.write("G3 drag start item=\(item.label) types=\(entry.types.map(\.rawValue))")
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }
}

extension CardView: NSDraggingSource {
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        panel?.dragInProgress = false
        Log.write("G3 drag end item=\(item.label) operation=\(operation.rawValue)")
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
