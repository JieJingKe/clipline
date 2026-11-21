import AppKit
import QuartzCore

/// 顶边触发状态机，对应原版 `HotZone`。
///
/// 原版用 32ms 轮询 `GetCursorPos`，macOS 用 `NSEvent.mouseLocation` 同样 32ms。
/// 不用全局鼠标钩子：那会让系统给每个事件多绕一层，也犯不着为这点功能要权限。
///
/// macOS 适配：指针必须停在**菜单栏那条带子**的中部才触发（Tendedero 的手势），
/// 这样不会和菜单栏左侧的菜单、右侧的状态图标打架；菜单栏自动隐藏或全屏时，
/// 它自然退化成"顶到屏幕顶边"。全屏下多等 350ms，避免只是想把菜单栏叫出来。
final class HotZone {
    private let panel: LinePanel
    private var timer: Timer?
    private var insideSince: CFTimeInterval?

    init(panel: LinePanel) {
        self.panel = panel
    }

    func start() {
        let timer = Timer(timeInterval: 1.0 / 32.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        Log.write("G2 polling started every 32ms; trigger = 菜单栏中间 1/3（上限 900pt）")
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        guard !panel.dragInProgress else { return }

        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) else { return }

        if !panel.isOpen {
            guard Zone.contains(mouse, screen: screen) else {
                insideSince = nil
                return
            }

            let now = CACurrentMediaTime()
            if insideSince == nil { insideSince = now }

            let menuBarVisible = screen.visibleFrame.maxY < screen.frame.maxY
            let dwell: CFTimeInterval = menuBarVisible ? 0.12 : 0.35
            if now - (insideSince ?? now) >= dwell {
                insideSince = nil
                panel.reveal(manual: false)
            }
            return
        }

        insideSince = nil

        // 停留在触发区（菜单栏中部）不算"离开"，否则绳子刚垂下就会被自己收起。
        if Zone.contains(mouse, screen: screen) { return }

        let bounds = panel.frame
        let margin: CGFloat = 12
        let stillOnRope = mouse.x >= bounds.minX - margin
            && mouse.x <= bounds.maxX + margin
            && mouse.y >= bounds.minY - margin
            && mouse.y <= bounds.maxY + margin

        if !stillOnRope && !panel.inGrace {
            panel.retract()
        }
    }
}
