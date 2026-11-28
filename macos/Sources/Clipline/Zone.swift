import AppKit

/// 顶边几何的唯一来源，对应原版 `Zone.cs`。
/// **触发区**恒定是工作区顶部中间 1/3（上限 900pt），与卡片数量无关；
/// **绳子跨度**随卡片变宽，但最长只到工作区装得下为止。
enum Zone {
    static let edgeThreshold: CGFloat = 6
    static let maxWidth: CGFloat = 900
    static let triggerRatio: CGFloat = 1.0 / 3.0
    static let ropeRatio: CGFloat = 0.4

    static func trigger(work: NSRect) -> (left: CGFloat, width: CGFloat) {
        let width = min(work.width * triggerRatio, maxWidth)
        return (work.minX + (work.width - width) / 2, width)
    }

    static func span(work: NSRect, minWidth: CGFloat) -> (left: CGFloat, width: CGFloat) {
        let natural = min(work.width * ropeRatio, maxWidth)
        let width = min(max(max(natural, minWidth), 120), work.width - 24)
        return (work.minX + (work.width - width) / 2, width)
    }

    /// macOS 的"顶边"就是菜单栏那条带子：`visibleFrame.maxY` 是菜单栏下沿。
    /// 菜单栏自动隐藏 / 全屏时它等于屏幕顶边，逻辑自然退化回"顶到屏幕顶边"。
    static func contains(_ point: NSPoint, screen: NSScreen) -> Bool {
        let work = screen.visibleFrame
        let (left, width) = trigger(work: work)
        return point.y >= work.maxY - edgeThreshold
            && point.x >= left
            && point.x <= left + width
    }
}
