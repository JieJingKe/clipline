import AppKit
import QuartzCore

/// 只负责画绳子本体、承载卡片、转发滚轮。卡片位置由 `LinePanel` 算好后交给它。
final class LineContentView: NSView {
    var cards: [CardView] = []
    var onScroll: ((CGFloat) -> Void)?

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let rect = NSRect(
            x: Metrics.sidePadding - 8,
            y: bounds.height - (Metrics.lineOffset - 6) - 3,
            width: max(0, bounds.width - Metrics.sidePadding * 2 + 16),
            height: 3
        )
        CardPainter.drawRope(in: rect)
    }

    /// 绳子从不取得焦点，滚轮由指针下的窗口直接收。上滚看旧的，下滚回最新。
    override func scrollWheel(with event: NSEvent) {
        let raw = event.scrollingDeltaY
        guard abs(raw) > 0.01 else { return }
        let amount = event.hasPreciseScrollingDeltas ? raw * 1.2 : raw * 40
        onScroll?(max(-140, min(140, amount)))
    }
}

/// 顶边那条绳子。对应原版 `LineWindow`。
///
/// macOS 的关键差异：面板用 `.nonactivatingPanel` + `canBecomeKey=false`，
/// 点击卡片不会激活本应用，前台应用与输入光标原地不动 —— 这就是原版
/// `WS_EX_NOACTIVATE` + `MA_NOACTIVATE` 的等价物。
final class LinePanel: NSPanel {
    let model = LineModel()
    private let lineView = LineContentView()
    private(set) var watcher: ClipboardWatcher?

    private(set) var isOpen = false
    private var scrollOffset: CGFloat = 0
    private var visibleCount = 1
    private var panelScreen: NSScreen = NSScreen.screens.first ?? NSScreen.main!
    private var animationTimer: Timer?
    private var ignoreRetractUntil: CFTimeInterval = 0

    var dragInProgress = false
    var onOpenChanged: ((Bool) -> Void)?
    var onPasteDegraded: (() -> Void)?
    var onPasteGranted: (() -> Void)?

    init(watcher: ClipboardWatcher) {
        self.watcher = watcher
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: Metrics.panelHeight),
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
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        contentView = lineView

        lineView.onScroll = { [weak self] delta in self?.scrollBy(delta) }

        layoutSize()
        Log.write("window constructed; items=0")
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    var cardCount: Int { model.items.count }
    var latestItem: ClipItem? { model.latest }
    var cardLabels: String { model.items.map(\.label).joined(separator: ",") }
    var evictions: Int { model.evictions }
    var inGrace: Bool { CACurrentMediaTime() < ignoreRetractUntil }
    var visibleCountForDebug: Int { visibleCount }
    var orderedCards: [CardView] { lineView.cards }

    private var openOriginY: CGFloat { panelScreen.visibleFrame.maxY - Metrics.panelHeight }
    private var hiddenOriginY: CGFloat { panelScreen.frame.maxY + 2 }

    // MARK: - 展开 / 收起

    func reveal(manual: Bool = false) {
        guard !isOpen else { return }

        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            panelScreen = screen
        }

        animationTimer?.invalidate()
        animationTimer = nil

        layoutSize()
        setFrameOrigin(NSPoint(x: frame.origin.x, y: hiddenOriginY))
        orderFrontRegardless()

        isOpen = true
        if manual {
            ignoreRetractUntil = CACurrentMediaTime() + 2.5
        }
        placeCards()
        onOpenChanged?(true)

        Log.write("G2 reveal manual=\(manual) screen=\(panelScreen.localizedName) frame=\(frame) visible=\(visibleCount)")

        animate(toY: openOriginY, duration: 0.46, elastic: true)
        for (index, card) in lineView.cards.enumerated() {
            card.startSwing(delay: Double(index) * 0.045)
        }
    }

    func retract() {
        guard isOpen, !dragInProgress else { return }

        isOpen = false
        scrollOffset = 0
        onOpenChanged?(false)
        Log.write("G2 retract frame=\(frame)")

        animate(toY: hiddenOriginY, duration: 0.2, elastic: false) { [weak self] in
            self?.orderOut(nil)
        }
    }

    func toggleManual() {
        if isOpen {
            retract()
        } else {
            reveal(manual: true)
        }
    }

    // MARK: - 内容

    /// 新条目挂到最右边（最新在右），超出上限时挤掉最左边的旧卡片。
    func hang(_ item: ClipItem) {
        let wasOpen = isOpen
        let evicted = model.hang(item)
        for old in evicted {
            Log.write("R7 LRU evicted \(old.label) (\(old.logSummary))")
        }

        layoutSize()
        syncCards()
        placeCards()

        if wasOpen, let card = lineView.cards.last {
            card.startSwing(delay: 0.12)
        }
    }

    func remove(_ item: ClipItem) {
        guard model.remove(id: item.id) != nil else { return }
        Log.write("removed item=\(item.label)")
        layoutSize()
        syncCards()
        placeCards()
    }

    func showPasteDegradedHint() {
        onPasteDegraded?()
    }

    func showPasteGrantedHint() {
        onPasteGranted?()
    }

    // MARK: - 布局

    private func layoutSize() {
        let work = panelScreen.visibleFrame
        let capacity = max(1, Int((work.width - 24 - Metrics.sidePadding * 2 + Metrics.cardGap) / Metrics.step))
        let shown = min(max(model.items.count, 1), capacity)
        let minWidth = Metrics.sidePadding * 2
            + CGFloat(shown) * Metrics.cardWidth
            + CGFloat(shown - 1) * Metrics.cardGap
        let (left, width) = Zone.span(work: work, minWidth: minWidth)

        visibleCount = max(1, Int((width - Metrics.sidePadding * 2 + Metrics.cardGap) / Metrics.step))
        scrollOffset = min(
            max(0, scrollOffset),
            max(0, CGFloat(model.items.count - visibleCount) * Metrics.step)
        )

        let y = animationTimer == nil && !isOpen ? hiddenOriginY : frame.origin.y
        setFrame(
            NSRect(x: left, y: y, width: width, height: Metrics.panelHeight),
            display: false
        )
    }

    private func syncCards() {
        let existing = Dictionary(uniqueKeysWithValues: lineView.cards.map { ($0.item.id, $0) })
        var fresh: [CardView] = []

        for item in model.items {
            if let card = existing[item.id] {
                fresh.append(card)
            } else {
                let card = CardView(item: item, panel: self)
                lineView.addSubview(card)
                fresh.append(card)
            }
        }

        let alive = Set(model.items.map(\.id))
        for card in lineView.cards where !alive.contains(card.item.id) {
            card.removeFromSuperview()
        }

        lineView.cards = fresh
    }

    /// 最新一张固定挂在"满绳时最后一格"，旧的往左排；超出绳宽的悬在窗外，靠滚轮拉回来。
    private func placeCards() {
        let count = lineView.cards.count
        guard count > 0 else { return }

        let width = frame.width
        let overflowing = count > visibleCount
        let rowWidth = CGFloat(visibleCount) * Metrics.cardWidth
            + CGFloat(visibleCount - 1) * Metrics.cardGap
        let lastSlot = (width - rowWidth) / 2 + CGFloat(visibleCount - 1) * Metrics.step
        var x = Metrics.sidePadding + max(
            0,
            (width - (Metrics.sidePadding * 2
                + CGFloat(count) * Metrics.cardWidth
                + CGFloat(count - 1) * Metrics.cardGap)) / 2
        )

        for (index, card) in lineView.cards.enumerated() {
            if overflowing {
                x = lastSlot - CGFloat(count - 1 - index) * Metrics.step + scrollOffset
            }

            let origin = NSPoint(
                x: x - Metrics.shadowPadding,
                y: Metrics.panelHeight - Metrics.lineOffset - Metrics.cardHeight - Metrics.shadowPadding
            )
            card.place(at: origin)

            let centre = x + Metrics.cardWidth / 2
            card.alphaValue = min(1, max(0, min(centre, width - centre) / Metrics.edgeFade))

            if !overflowing {
                x += Metrics.step
            }
        }

        lineView.needsDisplay = true
    }

    /// 滚轮沿绳滑动：上滚看旧的，下滚回到最新（与蓝本 Tendedero / 原版一致）。
    private func scrollBy(_ delta: CGFloat) {
        let most = max(0, CGFloat(model.items.count - visibleCount) * Metrics.step)
        guard isOpen, most > 0 else { return }

        let next = min(max(scrollOffset + delta, 0), most)
        guard abs(next - scrollOffset) > 0.5 else { return }

        scrollOffset = next
        placeCards()
        Log.write("R7 scroll=\(Int(scrollOffset))/\(Int(most)) cards=\(model.items.count) visible=\(visibleCount)")
    }

    // MARK: - 动画

    private func animate(toY target: CGFloat, duration: TimeInterval, elastic: Bool, completion: (() -> Void)? = nil) {
        animationTimer?.invalidate()

        let from = frame.origin.y
        let start = CACurrentMediaTime()
        let x = frame.origin.x

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }

            let elapsed = CACurrentMediaTime() - start
            let progress = min(1, elapsed / duration)
            let eased = elastic ? Ease.elasticOut(progress) : Ease.cubicIn(progress)
            let y = from + (target - from) * CGFloat(eased)
            self.setFrameOrigin(NSPoint(x: x, y: y))

            if progress >= 1 {
                timer.invalidate()
                self.animationTimer = nil
                self.setFrameOrigin(NSPoint(x: x, y: target))
                completion?()
            }
        }

        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private enum Ease {
        /// 一次回弹的弹性下落，对应原版 `ElasticEase(oscillations: 1)`。
        static func elasticOut(_ t: Double) -> Double {
            if t <= 0 { return 0 }
            if t >= 1 { return 1 }
            let period = 0.42
            return pow(2, -9 * t) * sin((t - period / 4) * (2 * Double.pi) / period) + 1
        }

        static func cubicIn(_ t: Double) -> Double { t * t * t }
    }
}
