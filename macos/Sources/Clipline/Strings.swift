import Foundation

enum AppLanguage: String {
    case zh
    case en
}

extension Notification.Name {
    static let cliplineLanguageChanged = Notification.Name("CliplineLanguageChanged")
}

/// 用户可见文案的唯一来源，对应原版 `Strings.cs`。
/// 日志、命令行参数、异常信息故意不进表——那些是给开发者看的，不该被语言开关影响。
/// 落盘在 `~/Library/Application Support/Clipline/language.txt`，没文件时跟随系统首选语言。
enum Lang {
    private static let table: [String: [String]] = [
        "menu.tip.idle": ["Clipline · 剪贴板晾衣绳", "Clipline · clipboard clothesline"],
        "menu.tip.open": ["Clipline：已展开（点菜单栏图标收起）", "Clipline: line is out (click the menu bar icon to hide)"],
        "menu.tip.closed": ["Clipline：已收起，%d 张卡片在绳上", "Clipline: hidden, %d cards on the line"],
        "menu.showHide": ["显示 / 收起绳子", "Show / hide the line"],
        "menu.anchor": ["显示下拉绳（顶边绳头）", "Show pull cord (top edge)"],
        "menu.tips": ["使用小 tips", "Tips"],
        "menu.accessibility": ["授予辅助功能权限…", "Grant Accessibility access…"],
        "menu.resetAccess": ["清除失效的辅助功能授权…", "Clear stale Accessibility grant…"],
        "menu.relaunch": ["重新启动 Clipline（程序已更新）", "Relaunch Clipline (app was rebuilt)"],
        "menu.launchAtLogin": ["开机时自动启动", "Launch at login"],
        "menu.launchAtLogin.failed": ["没能写入登录项，请到「系统设置 → 通用 → 登录项」手动添加 Clipline", "Could not add the login item — add Clipline under System Settings → General → Login Items"],
        "menu.langZh": ["中文", "中文"],
        "menu.langEn": ["English", "English"],
        "menu.quit": ["退出 Clipline", "Quit Clipline"],
        "tips.title": ["使用小 tips", "How to use Clipline"],
        "tips.permission": ["双击直贴需要「辅助功能」权限：系统设置 → 隐私与安全性 → 辅助功能", "Double-click paste needs Accessibility: System Settings → Privacy & Security → Accessibility"],
        "ctx.copy": ["复制", "Copy"],
        "ctx.remove": ["从绳上取下", "Unclip from the line"],
        "tip.onboarding": ["点一下绳头，或把鼠标顶到菜单栏中间", "Click the cord, or push the cursor to the middle of the menu bar"],
        "hint.open": ["把鼠标顶到菜单栏中间，或点下拉绳", "Push the cursor to the menu bar center, or click the cord"],
        "hint.scroll": ["滚轮或双指滑动，翻看更早的便签", "Scroll to reach older notes"],
        "hint.click": ["单击复制到剪贴板", "Click to copy to the clipboard"],
        "hint.doubleClick": ["双击直接粘贴到光标处", "Double-click to paste at the cursor"],
        "hint.dragImage": ["拖动图片直接放进聊天窗口或文件夹", "Drag an image straight into a chat or folder"],
        "paste.degraded": ["未获「辅助功能」权限，这次只复制；授权后可双击直贴", "Accessibility not granted — copied only. Grant it to paste on double-click."],
        "paste.degraded.stale": ["程序已更新，本次运行的是旧副本：菜单栏右键 →「重新启动 Clipline」后再授权", "This copy is stale (app was rebuilt). Right-click the menu bar icon → Relaunch Clipline, then grant access."],
        "paste.granted": ["已获得「辅助功能」权限，现在双击就能直贴", "Accessibility granted — double-click now pastes"],
        "paste.reset.done": ["已清除旧的授权记录，请在系统设置里重新勾选 Clipline", "Stale grant cleared — re-tick Clipline in System Settings"],
        "paste.reset.failed": ["清除授权记录失败，请手动在系统设置里先关掉再打开 Clipline", "Could not clear the grant — toggle Clipline off and on in System Settings"],
    ]

    private(set) static var current: AppLanguage = load()

    static func t(_ key: String) -> String {
        guard let pair = table[key] else { return key }
        return pair[current == .zh ? 0 : 1]
    }

    static func format(_ key: String, _ value: Int) -> String {
        String(format: t(key), value)
    }

    /// 只改这一次运行的语言、不落盘：给 `--lang` 出图自检用。
    static func preview(_ language: AppLanguage) {
        current = language
        Log.write("language preview=\(language.rawValue) (not persisted)")
    }

    static func set(_ language: AppLanguage) {
        guard language != current else { return }
        current = language
        AppPaths.ensureSupportDirectory()
        do {
            try language.rawValue.write(to: AppPaths.languageFile, atomically: true, encoding: .utf8)
        } catch {
            Log.write("language save failed: \(error.localizedDescription)")
        }
        Log.write("language switched to \(language.rawValue)")
        NotificationCenter.default.post(name: .cliplineLanguageChanged, object: nil)
    }

    private static func load() -> AppLanguage {
        if let saved = try? String(contentsOf: AppPaths.languageFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
           let language = AppLanguage(rawValue: saved) {
            Log.write("language=\(language.rawValue) (from \(AppPaths.languageFile.path))")
            return language
        }

        let preferred = Locale.preferredLanguages.first ?? "en"
        let inferred: AppLanguage = preferred.hasPrefix("zh") ? .zh : .en
        Log.write("language=\(inferred.rawValue) (inferred from \(preferred); no setting file yet)")
        return inferred
    }
}
