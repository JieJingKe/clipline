import AppKit

/// 菜单栏图标与菜单，对应原版 `TrayIcon`。
/// 左键开关绳子，右键菜单：开关 / 下拉绳（带勾选）/ 使用小 tips / 中英切换 / 辅助功能 / 退出。
/// 这是免安装分发下"如何关掉一个没有 Dock 图标的程序"的唯一入口。
final class StatusItemController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    var onToggle: (() -> Void)?
    var onToggleCord: (() -> Void)?
    var onTips: (() -> Void)?
    var onQuit: (() -> Void)?
    var onResetAccess: (() -> Void)?
    var onRelaunch: (() -> Void)?
    var onLoginItemFailed: ((Bool) -> Void)?
    var cordEnabled = true

    override init() {
        super.init()

        statusItem.button?.image = Self.makeIcon()
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.target = self
        statusItem.button?.action = #selector(buttonClicked(_:))
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem.button?.toolTip = Lang.t("menu.tip.idle")

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageChanged),
            name: .cliplineLanguageChanged,
            object: nil
        )
    }

    func update(open: Bool, cardCount: Int) {
        statusItem.button?.toolTip = open
            ? Lang.t("menu.tip.open")
            : Lang.format("menu.tip.closed", cardCount)
    }

    @objc private func languageChanged() {
        statusItem.button?.toolTip = Lang.t("menu.tip.idle")
    }

    @objc private func buttonClicked(_ sender: Any?) {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp {
            showMenu()
        } else {
            onToggle?()
        }
    }

    private func showMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()

        menu.addItem(entry(Lang.t("menu.showHide"), #selector(menuToggle)))
        menu.addItem(entry(Lang.t("menu.anchor"), #selector(menuToggleCord), checked: cordEnabled))
        menu.addItem(entry(Lang.t("menu.tips"), #selector(menuTips)))

        menu.addItem(.separator())

        // 两种语言各占一行并各带勾选，而不是一个"切换"按钮：用户不必先猜当前是哪门语言。
        menu.addItem(entry(Lang.t("menu.langZh"), #selector(menuZh), checked: Lang.current == .zh))
        menu.addItem(entry(Lang.t("menu.langEn"), #selector(menuEn), checked: Lang.current == .en))

        menu.addItem(.separator())
        menu.addItem(
            entry(Lang.t("menu.launchAtLogin"), #selector(menuLaunchAtLogin), checked: LaunchAtLogin.isEnabled)
        )

        if !AccessPermissions.isTrusted {
            menu.addItem(.separator())
            menu.addItem(entry(Lang.t("menu.accessibility"), #selector(menuAccessibility)))
            // ad-hoc 签名每次编译都会在 TCC 里留下一笔按 cdhash 记的旧账，
            // 系统设置里那个亮着的开关可能就是旧账。扫掉它再授权，才不会"开了却没用"。
            menu.addItem(entry(Lang.t("menu.resetAccess"), #selector(menuResetAccess)))
        }

        // 编译产物在本进程运行期间被替换过：只有退出重开才能用上新身份。
        if AccessPermissions.binaryReplacedSinceLaunch {
            menu.addItem(entry(Lang.t("menu.relaunch"), #selector(menuRelaunch)))
        }

        menu.addItem(.separator())
        menu.addItem(entry(Lang.t("menu.quit"), #selector(menuQuit)))

        menu.popUp(
            positioning: nil,
            at: NSPoint(x: 0, y: button.bounds.height + 4),
            in: button
        )
        Log.write("G6 status menu opened")
    }

    private func entry(_ title: String, _ action: Selector, checked: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        return item
    }

    @objc private func menuToggle() { onToggle?() }

    @objc private func menuToggleCord() { onToggleCord?() }

    @objc private func menuTips() { onTips?() }

    @objc private func menuZh() { Lang.set(.zh) }

    @objc private func menuEn() { Lang.set(.en) }

    @objc private func menuAccessibility() { ClipboardWriter.openAccessibilitySettings() }

    @objc private func menuResetAccess() { onResetAccess?() }

    @objc private func menuRelaunch() { onRelaunch?() }

    /// 勾选状态直接读 `SMAppService` 的真实状态，不在内存里另记一份：
    /// 用户可能在「系统设置 → 通用 → 登录项」里把它关掉，那边才是权威。
    @objc private func menuLaunchAtLogin() {
        let target = !LaunchAtLogin.isEnabled
        if !LaunchAtLogin.set(target) {
            onLoginItemFailed?(target)
        }
    }

    @objc private func menuQuit() { onQuit?() }

    /// 绳线 + 银夹 + 便签的剪影，做成 template image 由系统按明暗菜单栏自动着色。
    private static func makeIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()

            NSBezierPath(
                roundedRect: NSRect(x: 1, y: 12.6, width: 16, height: 1.6),
                xRadius: 0.8,
                yRadius: 0.8
            ).fill()

            NSBezierPath(
                roundedRect: NSRect(x: 7.4, y: 9.4, width: 3.2, height: 5.2),
                xRadius: 1,
                yRadius: 1
            ).fill()

            let card = NSBezierPath(
                roundedRect: NSRect(x: 4.2, y: 1.6, width: 9.6, height: 9),
                xRadius: 1.4,
                yRadius: 1.4
            )
            card.lineWidth = 1.3
            card.stroke()

            NSBezierPath(
                roundedRect: NSRect(x: 6.2, y: 7.2, width: 5.6, height: 1),
                xRadius: 0.5,
                yRadius: 0.5
            ).fill()
            NSBezierPath(
                roundedRect: NSRect(x: 6.2, y: 4.8, width: 4.2, height: 1),
                xRadius: 0.5,
                yRadius: 0.5
            ).fill()

            return true
        }
        image.isTemplate = true
        return image
    }
}
