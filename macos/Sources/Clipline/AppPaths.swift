import Foundation

/// 落盘位置的唯一来源。对应原版 `%LOCALAPPDATA%\CliplineSpike\`：
/// 语言选择、引导标记、日志、单实例锁都放这里；图片放临时目录，退出即清。
enum AppPaths {
    static let supportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("Clipline", isDirectory: true)
    }()

    static let languageFile = supportDirectory.appendingPathComponent("language.txt")
    static let onboardedFlag = supportDirectory.appendingPathComponent("onboarded.flag")
    static let logFile = supportDirectory.appendingPathComponent("clipline.log")
    /// 命令行子模式（--selftest / --render-preview / --reset-access）的日志。
    /// 和主日志分开是必须的：两个进程各持一个 FileHandle 往同一文件追加，
    /// 各自的写入偏移会互相覆盖，出现时间戳被截断的半行。
    static let cliLogFile = supportDirectory.appendingPathComponent("clipline-cli.log")
    static let lockFile = supportDirectory.appendingPathComponent("clipline.lock")

    static let imageDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("clipline-images", isDirectory: true)

    static func ensureSupportDirectory() {
        try? FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
        // 700：同机的其他账号既进不来，也列不出里面的文件。
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: supportDirectory.path)
    }

    static func ensureImageDirectory() {
        try? FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: imageDirectory.path)
    }
}
