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

    var preview: String {
        switch kind {
        case .image:
            return "image \(URL(fileURLWithPath: imagePath ?? "").lastPathComponent) \(pixelWidth)x\(pixelHeight)"
        case .text:
            let flat = display.replacingOccurrences(of: "\n", with: "\\n")
            return "text len=\(display.count) \"\(flat.prefix(80))\""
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
