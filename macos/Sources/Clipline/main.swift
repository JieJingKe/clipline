import AppKit
import Darwin

let arguments = CommandLine.arguments

// 独立进程写剪贴板：自检用它模拟"别的应用复制了一次"。
// 这条分支不能碰日志文件，否则会把正在运行的主实例日志截断。
if let index = arguments.firstIndex(of: "--helper-copy") {
    let text = index + 1 < arguments.count ? arguments[index + 1] : ""
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)

    if arguments.contains("--concealed") {
        pasteboard.setString("1", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    }
    if arguments.contains("--transient") {
        pasteboard.setString("1", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
    }
    exit(0)
}

// 清掉本 app 在 TCC 里的历史授权记录，等价于菜单栏「清除失效的辅助功能授权…」。
// 做成命令行分支的原因很实际：sandbox 里的 shell 调不动 tccutil
// （会报 Operation not permitted from sandbox），必须由 app 自己出面。
if arguments.contains("--reset-access") {
    AppPaths.ensureSupportDirectory()
    Log.useSeparateFileForCLI()
    let ok = AccessPermissions.resetGrant()
    print(ok
        ? "已清除 \(AccessPermissions.bundleIdentifier) 的辅助功能授权记录"
        : "清除失败：\(AccessPermissions.bundleIdentifier)")
    exit(ok ? 0 : 1)
}

AppPaths.ensureSupportDirectory()

// 注意：Log.reset() 放在拿单实例锁之后。开发期经常在 app 正跑着的时候
// 顺手跑一次 --selftest / --render-preview，如果在这儿就截断日志，
// 会把正在运行那个实例刚写下的现场冲掉。

// 出图自检要中英各来一张，但绝不能顺手改掉用户自己的语言选择，所以只在这次运行里生效。
if let index = arguments.firstIndex(of: "--lang"), index + 1 < arguments.count,
   let language = AppLanguage(rawValue: arguments[index + 1].lowercased()) {
    Lang.preview(language)
}

if arguments.contains("--selftest") {
    exit(SelfTest.run())
}

if let index = arguments.firstIndex(of: "--render-preview") {
    let defaultPath = NSTemporaryDirectory() as NSString
    let path = index + 1 < arguments.count && !arguments[index + 1].hasPrefix("--")
        ? arguments[index + 1]
        : defaultPath.appendingPathComponent("clipline-preview.png")
    Log.useSeparateFileForCLI()
    exit(PreviewRenderer.render(to: path))
}

// 单实例守卫：命名 Mutex 的 macOS 等价物。第二个实例会和第一个抢全局热键、
// 让同一份复制重复入绳，所以直接退出。
final class InstanceLock {
    private let descriptor: Int32

    init?() {
        AppPaths.ensureSupportDirectory()
        let fd = open(AppPaths.lockFile.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return nil }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return nil
        }
        descriptor = fd
    }

    deinit {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}

guard let instanceLock = InstanceLock() else {
    Log.write("另一个实例已在运行，退出（单实例守卫生效）")
    FileHandle.standardError.write(Data("Clipline 已在运行。\n".utf8))
    exit(1)
}
_ = instanceLock
Log.reset()

let app = NSApplication.shared
// 常驻菜单栏、不占 Dock：等价于原版"无窗口 + 托盘"的存在形态。
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
