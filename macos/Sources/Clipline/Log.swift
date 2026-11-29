import Foundation

/// 本地日志。原版用 Serilog 写滚动文件；这里只留一个追加写文件 + 可选 stderr，
/// 排障时 `tail -f ~/Library/Application Support/Clipline/clipline.log` 即可。
enum Log {
    private static let queue = DispatchQueue(label: "com.clipline.log")
    private static var handle: FileHandle?
    private static var target = AppPaths.logFile
    private static let verbose = ProcessInfo.processInfo.environment["CLIPLINE_VERBOSE"] == "1"
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    /// 命令行子模式改写到独立文件，避免和正在运行的实例抢同一个写入偏移。
    static func useSeparateFileForCLI() {
        queue.sync {
            handle?.closeFile()
            handle = nil
            target = AppPaths.cliLogFile
        }
        reset()
    }

    static func reset() {
        AppPaths.ensureSupportDirectory()
        queue.sync {
            handle?.closeFile()
            FileManager.default.createFile(atPath: target.path, contents: nil)
            // 日志只归本人读写：即便将来日志里出现了敏感内容，
            // 同机的其他账号也读不到。
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
            handle = try? FileHandle(forWritingTo: target)
            _ = try? handle?.seekToEnd()
        }
        write("---- Clipline 启动 pid=\(ProcessInfo.processInfo.processIdentifier) ----")
    }

    static func write(_ message: String) {
        let line = "\(formatter.string(from: Date())) \(message)\n"
        if verbose {
            FileHandle.standardError.write(Data(line.utf8))
        }
        queue.async {
            if handle == nil {
                AppPaths.ensureSupportDirectory()
                handle = try? FileHandle(forWritingTo: target)
                _ = try? handle?.seekToEnd()
            }
            if let data = line.data(using: .utf8) {
                _ = try? handle?.write(contentsOf: data)
            }
        }
    }
}
