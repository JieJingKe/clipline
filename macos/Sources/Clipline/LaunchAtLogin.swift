import Foundation
import ServiceManagement

/// 「开机时自动启动」的开关。
///
/// 用 `SMAppService.mainApp`（macOS 13+）而不是老的 `LSSharedFileList` /
/// `SMLoginItemSetEnabled`：不需要额外的 helper app，注册项直接落在
/// 「系统设置 → 通用 → 登录项」里，用户也能在那边手动关掉。
/// 注意注册的是**当前这份 bundle 的路径**，所以 app 挪位置之后要重新勾一次。
enum LaunchAtLogin {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// 状态说明，日志用。`.requiresApproval` 表示用户之前在系统设置里拒过，
    /// 得他自己去「登录项」里允许，代码无法代劳。
    static var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled: return "enabled"
        case .notRegistered: return "notRegistered"
        case .notFound: return "notFound"
        case .requiresApproval: return "requiresApproval"
        @unknown default: return "unknown"
        }
    }

    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            Log.write("login item \(enabled ? "register" : "unregister") ok status=\(statusDescription)")
            return true
        } catch {
            Log.write("login item \(enabled ? "register" : "unregister") failed: \(error.localizedDescription) status=\(statusDescription)")
            return false
        }
    }
}
