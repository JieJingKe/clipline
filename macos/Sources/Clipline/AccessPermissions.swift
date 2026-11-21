import AppKit
import ApplicationServices

/// 「辅助功能」授权（TCC）的统一入口。
///
/// macOS 这里有两个容易踩的坑，都在本文件里处理：
///
/// 1. **身份是二进制哈希**。ad-hoc 签名时，系统给的指定要求只有 `cdhash H"…"`，
///    相当于"这份二进制才算 Clipline"。重新编译 → 哈希变 → 系统当你换了个新程序。
///    但系统设置里那条旧记录还在、开关还亮着，于是表现成"我明明勾了却不管用"。
///    解法是签名换成固定证书（scripts/setup-signing-cert.sh），本文件只负责把
///    症状说清楚。
///
/// 2. **授权不回溯到已经在跑的进程**。TCC 查的是当前进程的签名身份，
///    你在系统设置里勾完，正在跑的这个进程不会自动变成"已授权"，
///    尤其是编译产物在它运行期间被替换过时。所以这里把启动时的可执行文件
///    指纹记下来，用来判断"我是不是在跑一份已经被换掉的旧二进制"。
enum AccessPermissions {
    private static let launchStamp = executableStamp()
    private static var pollTimer: Timer?
    private static var pollTicks = 0

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "com.clipline.mac"
    }

    /// 运行期间可执行文件被替换过吗。
    /// 为真时，"重新勾授权"对当前进程无效——必须退出重开。
    static var binaryReplacedSinceLaunch: Bool {
        guard let launchStamp else { return false }
        return executableStamp() != launchStamp
    }

    private static func executableStamp() -> String? {
        guard let url = Bundle.main.executableURL,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        else { return nil }
        let size = attributes[.size] as? Int ?? 0
        let mtime = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(size)@\(Int(mtime))"
    }

    /// 触发系统那个「想控制此 Mac」的弹窗。已授权时不会再弹。
    @discardableResult
    static func prompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        Log.write("permission: prompt requested, trusted=\(trusted) binaryReplaced=\(binaryReplacedSinceLaunch)")
        return trusted
    }

    static func openSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    /// 清掉本 app 在 TCC 里的全部历史记录。
    ///
    /// ad-hoc 签名每编译一次就留下一条按 cdhash 记的旧账，系统设置里那个亮着的
    /// 开关八成就是旧账。清掉之后重新弹窗、重新勾选，才不会"看起来开了但没用"。
    @discardableResult
    static func resetGrant() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "Accessibility", bundleIdentifier]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            Log.write("permission: tccutil launch failed: \(error.localizedDescription)")
            return false
        }

        let output = String(
            data: pipe.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        )?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        Log.write("permission: tccutil reset status=\(process.terminationStatus) output=\(output)")
        return process.terminationStatus == 0
    }

    /// 授权后系统不发通知，只能轮询。查到就把"已授权"告诉用户，
    /// 免得他以为必须重启 app 才生效。
    static func watchForGrant(for seconds: TimeInterval = 120, onGranted: @escaping () -> Void) {
        guard pollTimer == nil else { return }
        pollTicks = 0
        let limit = Int(seconds)

        let timer = Timer(timeInterval: 1, repeats: true) { timer in
            pollTicks += 1

            if AXIsProcessTrusted() {
                timer.invalidate()
                pollTimer = nil
                Log.write("permission: granted, detected after \(pollTicks)s")
                onGranted()
            } else if pollTicks >= limit {
                timer.invalidate()
                pollTimer = nil
                Log.write("permission: still untrusted after \(limit)s (binaryReplaced=\(binaryReplacedSinceLaunch))")
            }
        }

        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }
}
