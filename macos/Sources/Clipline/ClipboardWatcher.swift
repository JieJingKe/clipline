import AppKit
import CryptoKit

/// 观察者模式剪贴板监听，对应原版 `ClipboardWatcher.cs`。
/// 只做「外部复制 → 入绳」，绝不接管任何应用的复制动作。
/// 顺序固定为：自写抑制 → PrivacyGate → 读取 → 去重 → 抛事件。
///
/// macOS 没有 `AddClipboardFormatListener`，只能轮询 `changeCount`。
/// 200ms 一次，空载 CPU 可忽略；`changeCount` 同时充当原版的序列号闸门。
final class ClipboardWatcher {
    private(set) var captures = 0
    private(set) var rejections = 0
    private(set) var selfWrites = 0
    private(set) var duplicates = 0
    private(set) var lastRejection: String?

    private var lastChangeCount = -1
    private var selfWriteChangeCount = -1
    private var seen = Set<String>()
    private var imageFiles: [String] = []
    private var imageSequence = 0
    private var timer: Timer?

    var onCaptured: ((ClipItem) -> Void)?

    func start() {
        cleanStaleImages()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        Log.write("R7 clipboard polling started (changeCount every 200ms)")
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        cleanImages()
    }

    func tick() {
        let count = NSPasteboard.general.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count

        if count == selfWriteChangeCount {
            selfWrites += 1
            Log.write("R7 self-write ignored changeCount=\(count) captures=\(captures)")
            return
        }

        capture(source: "update")
    }

    /// 启动时把剪贴板里已有的内容当成第一张卡片。先记下 changeCount，
    /// 避免紧接着的同一份内容被再读一遍；隐私闸门、去重与常规捕获完全同路。
    func captureCurrent() {
        lastChangeCount = NSPasteboard.general.changeCount
        capture(source: "startup")
    }

    /// 我们写剪贴板时记下新的 changeCount，下一次轮询据此判定"这是自己写的"。
    func noteSelfWrite(_ changeCount: Int) {
        selfWriteChangeCount = changeCount
    }

    func capture(source: String) {
        let pasteboard = NSPasteboard.general
        let frontmost = NSWorkspace.shared.frontmostApplication

        if let rejection = PrivacyGate.rejection(for: pasteboard, frontmost: frontmost) {
            rejections += 1
            lastRejection = rejection
            Log.write("R7 BLOCKED \(rejection) source=\(source)")
            return
        }

        guard let item = readItem(from: pasteboard) else {
            Log.write(source == "startup"
                ? "R7 startup clipboard has no capturable text/image"
                : "R7 update with no capturable text/image, skipped")
            return
        }

        let fingerprint = Self.fingerprint(item)
        guard seen.insert(fingerprint).inserted else {
            duplicates += 1
            // 只记条数，不记指纹：指纹是内容的哈希，低熵内容（比如 6 位数字）
            // 可以被穷举反推，等于把原文换种方式漏出去。
            Log.write("R7 duplicate skipped total=\(captures)")
            return
        }

        captures += 1
        var hung = item
        hung.label = "C\(captures)"
        Log.write("R7 \(source == "startup" ? "startup " : "")captured \(item.logSummary) total=\(captures)")
        onCaptured?(hung)
    }

    private func readItem(from pasteboard: NSPasteboard) -> ClipItem? {
        if let image = readImage(from: pasteboard) {
            return image
        }

        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return nil
        }

        return ClipItem(
            kind: .text,
            text: text,
            imagePath: nil,
            label: "C-\(text.count)",
            isMonospace: ClipItem.monospaceHint(for: text)
        )
    }

    private func readImage(from pasteboard: NSPasteboard) -> ClipItem? {
        var png: Data?
        if let direct = pasteboard.data(forType: .png) {
            png = direct
        } else if let tiff = pasteboard.data(forType: .tiff),
                  let rep = NSBitmapImageRep(data: tiff) {
            png = rep.representation(using: .png, properties: [:])
        }

        guard let data = png, let rep = NSBitmapImageRep(data: data),
              rep.pixelsWide >= 2, rep.pixelsHigh >= 2
        else {
            return nil
        }

        AppPaths.ensureImageDirectory()
        imageSequence += 1
        let path = AppPaths.imageDirectory.appendingPathComponent("clip-\(imageSequence).png")
        do {
            try data.write(to: path)
            // 图片内容同样敏感：只归本人读写。
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
        } catch {
            Log.write("R7 image write failed: \(error.localizedDescription)")
            return nil
        }
        imageFiles.append(path.path)

        return ClipItem(
            kind: .image,
            text: nil,
            imagePath: path.path,
            label: "CI-\(imageSequence)",
            isMonospace: false,
            pixelWidth: rep.pixelsWide,
            pixelHeight: rep.pixelsHigh
        )
    }

    private static func fingerprint(_ item: ClipItem) -> String {
        switch item.kind {
        case .text:
            let digest = SHA256.hash(data: Data((item.text ?? "").utf8))
            return "text[\(digest.compactMap { String(format: "%02x", $0) }.joined())]"
        case .image:
            let data = (try? Data(contentsOf: URL(fileURLWithPath: item.imagePath ?? ""))) ?? Data()
            let digest = SHA256.hash(data: data)
            return "image[\(digest.compactMap { String(format: "%02x", $0) }.joined())]"
        }
    }

    /// 图片落临时目录，属于"退出即清"的一部分；启动时顺手收掉上次异常退出留下的。
    private func cleanStaleImages() {
        AppPaths.ensureImageDirectory()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: AppPaths.imageDirectory, includingPropertiesForKeys: nil
        ) else { return }
        for file in files where file.lastPathComponent.hasPrefix("clip-") {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func cleanImages() {
        for path in imageFiles {
            try? FileManager.default.removeItem(atPath: path)
        }
        imageFiles.removeAll()
    }
}
