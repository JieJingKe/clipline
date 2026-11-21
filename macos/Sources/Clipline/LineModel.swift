import Foundation

/// 绳上的有序集合。把 LRU 淘汰从窗口里拆出来，
/// 好处是无头自检也能验证"第 13 张挤掉第 1 张"，不用真开一个窗口。
final class LineModel {
    let maxItems = 12
    private(set) var items: [ClipItem] = []
    private(set) var evictions = 0

    @discardableResult
    func hang(_ item: ClipItem) -> [ClipItem] {
        items.append(item)
        var evicted: [ClipItem] = []
        while items.count > maxItems {
            evicted.append(items.removeFirst())
            evictions += 1
        }
        return evicted
    }

    @discardableResult
    func remove(id: UUID) -> ClipItem? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        return items.remove(at: index)
    }

    var latest: ClipItem? { items.last }
}
