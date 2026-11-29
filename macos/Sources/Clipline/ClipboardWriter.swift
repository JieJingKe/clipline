import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// 消费者：单击复制、双击直贴、拖出。对应原版 `Delivery.cs`。
enum ClipboardWriter {
    static func pngData(for item: ClipItem) -> Data? {
        guard let path = item.imagePath else { return nil }
        return try? Data(contentsOf: URL(fileURLWithPath: path))
    }

    /// 把条目写回剪贴板。对应原版 `Clipboard.SetDataObject(data, true)`。
    @discardableResult
    static func copy(_ item: ClipItem, watcher: ClipboardWatcher?) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.kind {
        case .text:
            pasteboard.setString(item.text ?? "", forType: .string)
        case .image:
            guard let png = pngData(for: item) else {
                Log.write("copy FAILED item=\(item.label) missing image data")
                return false
            }
            pasteboard.setData(png, forType: .png)
            if let rep = NSBitmapImageRep(data: png),
               let tiff = rep.representation(using: .tiff, properties: [:]) {
                pasteboard.setData(tiff, forType: .tiff)
            }
        }

        watcher?.noteSelfWrite(pasteboard.changeCount)
        Log.write("copy ok item=\(item.label) (\(item.logSummary)) changeCount=\(pasteboard.changeCount)")
        return true
    }

    /// 双击：复制 + 向当前前台应用注入 ⌘V。
    ///
    /// macOS 的硬门槛是「辅助功能」授权：没有它，CGEvent 会被系统静默丢弃。
    /// 按原版原则降级为"只复制"并给一次轻提示，绝不出现"以为贴上了"的静默丢失。
    static func paste(
        _ item: ClipItem,
        watcher: ClipboardWatcher?,
        onDegraded: (() -> Void)? = nil,
        onGranted: (() -> Void)? = nil
    ) {
        copy(item, watcher: watcher)

        guard AccessPermissions.isTrusted else {
            Log.write("paste degraded to copy: accessibility not trusted (binaryReplaced=\(AccessPermissions.binaryReplacedSinceLaunch))")
            AccessPermissions.prompt()
            // 勾完之后不必重启：这里轮询，一查到就把消息推给用户。
            if let onGranted {
                AccessPermissions.watchForGrant(onGranted: onGranted)
            }
            onDegraded?()
            return
        }

        // 密码框等安全输入场景下，系统会吞掉合成按键；直接降级，别让用户以为贴上去了。
        if IsSecureEventInputEnabled() {
            Log.write("paste degraded to copy: secure event input is on")
            onDegraded?()
            return
        }

        let front = NSWorkspace.shared.frontmostApplication
        Log.write("paste target=\(front?.bundleIdentifier ?? "?") item=\(item.label)")

        // 给目标应用一点时间读完剪贴板（部分应用是懒加载）。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            postCommandV()
        }
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard
            let down = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        else {
            Log.write("paste inject failed: cannot create CGEvent")
            return
        }

        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        Log.write("paste injected cmd+V (keycode 9)")
    }

    /// 系统设置的辅助功能页，供菜单项直接跳转。
    static func openAccessibilitySettings() {
        AccessPermissions.openSettings()
    }

    /// 拖出用：文字给纯文本；图片同时给 PNG/TIFF 与 fileURL，
    /// 这样聊天窗口收图、Finder 落文件都能成。
    static func pasteboardItem(for item: ClipItem) -> NSPasteboardItem {
        let entry = NSPasteboardItem()
        switch item.kind {
        case .text:
            entry.setString(item.text ?? "", forType: .string)
        case .image:
            if let png = pngData(for: item) {
                entry.setData(png, forType: .png)
                if let rep = NSBitmapImageRep(data: png),
                   let tiff = rep.representation(using: .tiff, properties: [:]) {
                    entry.setData(tiff, forType: .tiff)
                }
            }
            if let path = item.imagePath {
                entry.setString(URL(fileURLWithPath: path).absoluteString, forType: .fileURL)
            }
        }
        return entry
    }
}
