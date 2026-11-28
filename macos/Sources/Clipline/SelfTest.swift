import AppKit

/// 无头自检：不开窗口，只跑剪贴板链路与 LRU，用来在命令行里验证核心逻辑。
/// 五条断言（入绳 / 隐私闸门 / 自写抑制 / 去重 / LRU），去掉需要交互的直贴部分。
///
/// 会临时占用剪贴板（要模拟"别人的应用复制了一次"），跑完把原内容放回去。
enum SelfTest {
    static func run() -> Int32 {
        AppPaths.ensureSupportDirectory()
        // 自检经常在 app 正跑着时被顺手执行：写到独立日志，
        // 既不会截断主实例的现场，也不会和它抢同一个写入偏移。
        Log.useSeparateFileForCLI()

        let original = snapshotClipboard()
        defer { restoreClipboard(original) }

        let watcher = ClipboardWatcher()
        var captured: [ClipItem] = []
        watcher.onCaptured = { captured.append($0) }
        watcher.start()
        defer { watcher.stop() }

        let token = UUID().uuidString.prefix(8)
        let baselineText = "clipline selftest 普通复制 \(token)"
        let concealedText = "clipline selftest 敏感复制 \(token)"

        helper(["--helper-copy", baselineText])
        waitUntil(3) { watcher.captures >= 1 }
        let baselineOK = watcher.captures >= 1 && captured.last?.text == baselineText

        helper(["--helper-copy", concealedText, "--concealed"])
        waitUntil(3) { watcher.rejections >= 1 }
        let gateOK = watcher.rejections >= 1

        var selfWriteOK = false
        if let latest = captured.last {
            ClipboardWriter.copy(latest, watcher: watcher)
            waitUntil(3) { watcher.selfWrites >= 1 }
            selfWriteOK = watcher.selfWrites >= 1
        }

        helper(["--helper-copy", baselineText])
        waitUntil(3) { watcher.duplicates >= 1 }
        let duplicateOK = watcher.duplicates >= 1

        // 第 13 张挤掉第 1 张（原版 R7 LRU 断言）。
        let model = LineModel()
        for index in 0..<13 {
            model.hang(ClipItem(
                kind: .text,
                text: "lru \(index)",
                imagePath: nil,
                label: "L\(index)",
                isMonospace: false
            ))
        }
        let lruOK = model.items.count == 12
            && model.evictions == 1
            && model.items.first?.text == "lru 1"
            && model.items.last?.text == "lru 12"

        let pass = baselineOK && gateOK && selfWriteOK && duplicateOK && lruOK
        Log.write("""
        selftest RESULT \(pass ? "PASS" : "FAIL") \
        baseline=\(baselineOK) gate=\(gateOK) selfWrite=\(selfWriteOK) \
        duplicate=\(duplicateOK) lru=\(lruOK) captures=\(watcher.captures) \
        rejections=\(watcher.rejections) lastRejection=\(watcher.lastRejection ?? "none") \
        selfWrites=\(watcher.selfWrites) duplicates=\(watcher.duplicates)
        """)

        print("selftest \(pass ? "PASS" : "FAIL") captures=\(watcher.captures) rejections=\(watcher.rejections) selfWrites=\(watcher.selfWrites) duplicates=\(watcher.duplicates) lruEvictions=\(model.evictions) cards=\(model.items.count)")
        print("log: \(AppPaths.logFile.path)")
        return pass ? 0 : 1
    }

    /// 自检会反复改写剪贴板，跑完把原来的内容放回去——别人的剪贴板不该被一次自检清空。
    ///
    /// 必须先把类型和字节抠出来另存：`NSPasteboardItem` 一旦属于某个 pasteboard
    /// 就不能再写进另一个，直接 `writeObjects(原对象)` 会抛 NSInvalidArgumentException。
    private static func snapshotClipboard() -> [[NSPasteboard.PasteboardType: Data]] {
        let items = NSPasteboard.general.pasteboardItems ?? []
        return items.map { item in
            var entry: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    entry[type] = data
                }
            }
            return entry
        }
    }

    private static func restoreClipboard(_ snapshot: [[NSPasteboard.PasteboardType: Data]]) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard !snapshot.isEmpty else { return }

        let items = snapshot.map { entry -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in entry {
                item.setData(data, forType: type)
            }
            return item
        }
        if !pasteboard.writeObjects(items) {
            Log.write("selftest: 原剪贴板还原失败（多为此前内容是惰性提供的数据）")
        }
    }

    private static var executableURL: URL {
        if let url = Bundle.main.executableURL {
            return url
        }
        let raw = CommandLine.arguments[0]
        if raw.hasPrefix("/") {
            return URL(fileURLWithPath: raw)
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(raw)
    }

    /// 用独立进程写剪贴板，这样对 watcher 来说是一次真正的"外部复制"。
    private static func helper(_ arguments: [String]) {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            Log.write("selftest helper failed: \(error.localizedDescription)")
        }
    }

    private static func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
    }
}
