import Foundation

enum ClipKind {
    case text
    case image
}

/// 对应原版 `SpikeItem.cs`。文字与图片共用一种卡片模型，宽度也统一。
struct ClipItem: Identifiable {
    let id = UUID()
    let kind: ClipKind
    let text: String?
    let imagePath: String?
    var label: String
    let isMonospace: Bool
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0

    var display: String { text ?? "" }

    /// 日志用的摘要：**只描述类型和长度，绝不包含剪贴板正文**。
    ///
    /// 剪贴板里可能有密码、验证码、身份证号、私密聊天记录。
    /// 写进日志就等于明文落盘，而且日志文件不会随进程退出消失——
    /// 这跟"用完即清"的原则直接冲突，所以这里只能给出长度和类型。
    var logSummary: String {
        switch kind {
        case .image:
            return "image \(pixelWidth)x\(pixelHeight)"
        case .text:
            return "text len=\(display.count)"
        }
    }

    /// 原版用 `text.Contains('\n') || text.Contains('{') || text.Contains("=>")` 判断等宽字体。
    /// macOS 上再补几个常见信号：多行、JSON/代码括号、Shell 提示符。
    static func monospaceHint(for text: String) -> Bool {
        if text.contains("\n") || text.contains("{") || text.contains("=>") || text.contains("\t") {
            return true
        }
        let markers = ["```", "func ", "def ", "SELECT ", "#!/", "sudo ", "git "]
        return markers.contains { text.hasPrefix($0) || text.contains("\n\($0)") }
    }
}
