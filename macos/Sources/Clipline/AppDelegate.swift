import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: LinePanel!
    private var cord: CordPanel!
    private var hotZone: HotZone!
    private var watcher: ClipboardWatcher!
    private var statusItem: StatusItemController!
    private var tips: TipsPanel!
    private var toast: ToastPanel!
    private var onboardingTip: OnboardingTipPanel!
    private var hotKeys: HotKeyCenter!

    private var cordEnabled = !CommandLine.arguments.contains("--no-cord")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let watcher = ClipboardWatcher()
        self.watcher = watcher

        let panel = LinePanel(watcher: watcher)
        self.panel = panel

        let cord = CordPanel()
        self.cord = cord

        let tips = TipsPanel()
        self.tips = tips

        let toast = ToastPanel()
        self.toast = toast

        let onboardingTip = OnboardingTipPanel()
        self.onboardingTip = onboardingTip

        let statusItem = StatusItemController()
        self.statusItem = statusItem
        // 菜单里的勾选要和真实状态一致：用 --no-cord 启动时不能还打着勾。
        statusItem.cordEnabled = cordEnabled

        let hotZone = HotZone(panel: panel)
        self.hotZone = hotZone

        wireEvents()
        hotZone.start()

        statusItem.update(open: false, cardCount: 0)

        cord.setShown(cordEnabled)
        if cordEnabled && OnboardingState.needsTip {
            onboardingTip.place(below: cord)
            onboardingTip.show()
        }

        watcher.onCaptured = { [weak self] item in
            guard let self else { return }
            self.panel.hang(item)
            self.statusItem.update(open: self.panel.isOpen, cardCount: self.panel.cardCount)
        }
        watcher.start()
        // 用户要求"打开软件就能看到当前剪贴板"，而不是只收启动后的新复制。
        watcher.captureCurrent()

        let hotKeys = HotKeyCenter()
        self.hotKeys = hotKeys
        hotKeys.onToggle = { [weak self] in self?.panel.toggleManual() }
        hotKeys.onToggleCord = { [weak self] in self?.toggleCord() }
        hotKeys.onQuit = { NSApp.terminate(nil) }
        hotKeys.register()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageChanged),
            name: .cliplineLanguageChanged,
            object: nil
        )

        // 排查「勾了却贴不上」的第一现场：跑的是哪个 bundle、有没有授权、二进制有没有被换掉。
        Log.write("permission: bundle=\(Bundle.main.bundlePath) id=\(AccessPermissions.bundleIdentifier) trusted=\(AccessPermissions.isTrusted) binaryReplaced=\(AccessPermissions.binaryReplacedSinceLaunch)")

        Log.write("ready：指针停在菜单栏中部 → 绳子垂下；外部复制会自动挂上新卡片")
        Log.write("Ctrl+Alt+T 开关绳子，Ctrl+Alt+L 开关下拉绳，Ctrl+Alt+Shift+Q 退出；菜单栏图标左键开关、右键菜单可退出")

        if let index = CommandLine.arguments.firstIndex(of: "--quit-after"),
           index + 1 < CommandLine.arguments.count,
           let milliseconds = Double(CommandLine.arguments[index + 1]) {
            Log.write("dev: quit after \(Int(milliseconds))ms")
            DispatchQueue.main.asyncAfter(deadline: .now() + milliseconds / 1000) {
                NSApp.terminate(nil)
            }
        }

        if CommandLine.arguments.contains("--demo") {
            runDemo()
        }

        // 绳头朝向是"看得见才知道对不对"的问题：把 CordView 真实绘制结果导出来，
        // 顶上补一条菜单栏下沿的参考线，一眼就能看出圆环是挂在下面还是倒挂在上面。
        if CommandLine.arguments.contains("--dump-cord") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.dumpCord()
            }
        }
    }

    private func dumpCord() {
        guard
            let index = CommandLine.arguments.firstIndex(of: "--dump-cord"),
            index + 1 < CommandLine.arguments.count,
            let view = cord.contentView,
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return }

        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }

        let scale: CGFloat = 3
        let bounds = view.bounds
        let canvas = NSSize(width: bounds.width * scale, height: bounds.height * scale)
        let composed = NSImage(size: canvas, flipped: false) { rect in
            NSColor(srgbRed: 0.29, green: 0.30, blue: 0.33, alpha: 1).setFill()
            rect.fill()

            // 菜单栏下沿：绳头窗口的顶边贴着这里
            NSColor(srgbRed: 0.93, green: 0.94, blue: 0.95, alpha: 1).setFill()
            NSRect(x: 0, y: rect.maxY - 4, width: rect.width, height: 4).fill()

            if let image = NSImage(data: png) {
                image.draw(in: rect.insetBy(dx: 10, dy: 10))
            }
            return true
        }

        guard let tiff = composed.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let flattened = bitmap.representation(using: .png, properties: [:])
        else { return }

        let path = CommandLine.arguments[index + 1]
        do {
            try flattened.write(to: URL(fileURLWithPath: path))
            Log.write("cord dump → \(path) size=\(Int(canvas.width))x\(Int(canvas.height)) flipped=\(view.isFlipped)")
        } catch {
            Log.write("cord dump failed: \(error.localizedDescription)")
        }
    }

    /// 开发用：挂四张样例卡并自动展开，检查真实窗口的布局与图层锚点。
    private func runDemo() {
        let samples: [ClipItem] = [
            ClipItem(kind: .text, text: "git rebase --interactive HEAD~3", imagePath: nil,
                     label: "D1", isMonospace: true),
            ClipItem(kind: .text, text: "https://github.com/JieJingKe/clipline", imagePath: nil,
                     label: "D2", isMonospace: false),
            ClipItem(kind: .text, text: "Clipline 把刚复制的内容晾在屏幕顶边，需要时再取。", imagePath: nil,
                     label: "D3", isMonospace: false),
            ClipItem(kind: .text, text: "⌃⌥T 开关绳子，滚轮沿着绳子翻看更早的卡片。", imagePath: nil,
                     label: "D4", isMonospace: false),
        ]
        samples.forEach { panel.hang($0) }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            self.panel.reveal(manual: true)
            Log.write("demo reveal open=\(self.panel.isOpen) frame=\(self.panel.frame) cards=\(self.panel.cardCount) visible=\(self.panel.visibleCountForDebug)")

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                for (index, card) in self.panel.orderedCards.enumerated() {
                    let layer = card.layer
                    Log.write("demo card[\(index)] label=\(card.item.label) frame=\(card.frame) anchor=\(layer?.anchorPoint ?? .zero) position=\(layer?.position ?? .zero) alpha=\(card.alphaValue)")
                }
                Log.write("demo windows=\(NSApp.windows.map { "\($0.className) visible=\($0.isVisible) frame=\($0.frame)" })")
                self.dumpPanelIfRequested()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotZone?.stop()
        hotKeys?.unregister()
        watcher?.stop()
        Log.write("quit：captures=\(watcher?.captures ?? 0) rejections=\(watcher?.rejections ?? 0) selfWrites=\(watcher?.selfWrites ?? 0) duplicates=\(watcher?.duplicates ?? 0)")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func wireEvents() {
        panel.onOpenChanged = { [weak self] open in
            guard let self else { return }
            self.cord.setShown(self.cordEnabled && !open)
            self.statusItem.update(open: open, cardCount: self.panel.cardCount)
            if open {
                self.onboardingTip.dismiss()
                OnboardingState.markOnboarded()
            }
        }

        panel.onPasteDegraded = { [weak self] in
            guard let self else { return }
            // 二进制在运行期间被替换过时，重新勾授权对"这个进程"无效，得先重启。
            let key = AccessPermissions.binaryReplacedSinceLaunch ? "paste.degraded.stale" : "paste.degraded"
            self.toast.show(Lang.t(key))
        }

        panel.onPasteGranted = { [weak self] in
            self?.toast.show(Lang.t("paste.granted"))
        }

        cord.onPull = { [weak self] in
            Log.write("G4 cord pulled（悬停/点击绳头）")
            self?.panel.reveal(manual: true)
        }

        statusItem.onToggle = { [weak self] in self?.panel.toggleManual() }
        statusItem.onToggleCord = { [weak self] in self?.toggleCord() }
        statusItem.onTips = { [weak self] in self?.tips.toggle() }
        statusItem.onQuit = { NSApp.terminate(nil) }
        statusItem.onResetAccess = { [weak self] in self?.resetAccessibilityGrant() }
        statusItem.onRelaunch = { [weak self] in self?.relaunch() }
        statusItem.onLoginItemFailed = { [weak self] _ in
            self?.toast.show(Lang.t("menu.launchAtLogin.failed"))
        }
    }

    /// 清掉 TCC 里本 app 的全部历史记录，然后立刻再弹一次系统授权框。
    ///
    /// ad-hoc 签名每编译一次就多一笔按 cdhash 记的旧账，系统设置里那个还亮着的
    /// 开关很可能就是旧账——它管不到当前这份二进制，于是"勾了却没用"。
    private func resetAccessibilityGrant() {
        guard AccessPermissions.resetGrant() else {
            toast.show(Lang.t("paste.reset.failed"))
            return
        }

        toast.show(Lang.t("paste.reset.done"))
        // 清空后重新触发系统弹窗，用户只要在设置里把 Clipline 勾上。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            AccessPermissions.prompt()
        }
        AccessPermissions.watchForGrant { [weak self] in
            self?.toast.show(Lang.t("paste.granted"))
        }
    }

    /// 退出并重新拉起自己。用在"编译产物替换了正在运行的二进制"之后：
    /// TCC 认的是进程启动时那份签名，只有新进程才拿得到新身份。
    private func relaunch() {
        let path = Bundle.main.bundleURL.path
        Log.write("G6 relaunch requested path=\(path)")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open -n \"$1\"", "clipline-relaunch", path]
        do {
            try process.run()
        } catch {
            Log.write("G6 relaunch failed: \(error.localizedDescription)")
            return
        }

        NSApp.terminate(nil)
    }

    private func toggleCord() {
        cordEnabled.toggle()
        statusItem.cordEnabled = cordEnabled
        cord.layoutOnPrimaryScreen()
        cord.setShown(cordEnabled && !panel.isOpen)
        Log.write("G6 下拉绳显示=\(cordEnabled)（热键与菜单共用此开关）")

        if cordEnabled && OnboardingState.needsTip {
            onboardingTip.place(below: cord)
            onboardingTip.show()
        } else {
            onboardingTip.dismiss()
        }
    }

    /// 开发用：把面板真实视图层级（含卡片子视图）渲染成 PNG，
    /// 便于在没有屏幕录制权限的环境里核对观感。
    private func dumpPanelIfRequested() {
        guard let index = CommandLine.arguments.firstIndex(of: "--dump-panel"),
              index + 1 < CommandLine.arguments.count,
              let view = panel.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return }

        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }

        // 透明底上的白绳与阴影看不出来，垫一层由亮到暗的渐变再落盘。
        let size = view.bounds.size
        let composed = NSImage(size: size, flipped: false) { rect in
            let gradient = NSGradient(colors: [
                NSColor(srgbRed: 0.98, green: 0.98, blue: 0.98, alpha: 1),
                NSColor(srgbRed: 0.72, green: 0.74, blue: 0.77, alpha: 1),
                NSColor(srgbRed: 0.18, green: 0.19, blue: 0.21, alpha: 1),
            ])
            gradient?.draw(in: rect, angle: 0)
            if let image = NSImage(data: png) {
                image.draw(in: rect)
            }
            return true
        }

        guard let tiff = composed.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let flattened = bitmap.representation(using: .png, properties: [:])
        else { return }

        let path = CommandLine.arguments[index + 1]
        do {
            try flattened.write(to: URL(fileURLWithPath: path))
            Log.write("demo panel dump → \(path) size=\(rep.pixelsWide)x\(rep.pixelsHigh)")
        } catch {
            Log.write("demo panel dump failed: \(error.localizedDescription)")
        }
    }

    @objc private func languageChanged() {
        tips.refreshLanguage()
        onboardingTip.refreshLanguage()
        statusItem.update(open: panel.isOpen, cardCount: panel.cardCount)
        if onboardingTip.isVisible {
            onboardingTip.place(below: cord)
        }
    }
}
