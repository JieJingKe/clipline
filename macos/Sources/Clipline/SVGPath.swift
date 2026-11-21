import CoreGraphics
import Foundation

/// 一个够用的 SVG path 解析器。
///
/// 原版把晾衣夹与拉绳素材直接以 WPF path mini-language 的字符串形式内嵌
/// （`Geometry.Parse`）。这套语法和 SVG path 基本一致，只多一个前缀 `F0/F1`
/// 表示填充规则。macOS 没有等价的一行 API，所以这里自己解析成 CGPath，
/// 好处是视觉素材与 Windows 版逐像素同源，不引入任何图片资源。
enum SVGPath {
    /// 晾衣夹：viewBox 0 0 1024 1024，两段子路径，even-odd 才能挖出夹口与铆钉。
    static let clothespin: CGPath = parse("""
    M604.16 600.746667H417.564444V349.297778c0-26.168889 21.617778-47.786667 47.786667-47.786667H557.511111c26.168889 0 47.786667 21.617778 47.786667 47.786667v251.448889z m-169.528889-17.066667h152.462222V349.297778c0-17.066667-13.653333-30.72-30.72-30.72h-92.16c-17.066667 0-30.72 13.653333-30.72 30.72v234.382222z M827.164444 723.626667H193.422222c-18.204444 0-32.995556-14.791111-32.995555-32.995556v-20.48c0-13.653333 9.102222-25.031111 21.617777-28.444444l242.346667-58.026667h172.942222l232.106667 55.751111c18.204444 4.551111 31.857778 21.617778 31.857778 39.822222v10.24c0 19.342222-14.791111 34.133333-34.133334 34.133334zM426.666667 600.746667l-241.208889 58.026666c-5.688889 1.137778-9.102222 5.688889-9.102222 11.377778v20.48c0 9.102222 6.826667 15.928889 15.928888 15.928889h634.88c9.102222 0 17.066667-7.964444 17.066667-17.066667v-10.24c0-11.377778-7.964444-21.617778-19.342222-23.893333l-230.968889-55.751111H426.666667zM608.711111 457.386667h-13.653333v-17.066667h13.653333c3.413333 0 6.826667-2.275556 6.826667-5.688889 0-2.275556-3.413333-5.688889-6.826667-5.688889h-13.653333v-17.066666h13.653333c12.515556 0 22.755556 10.24 22.755556 21.617777s-10.24 23.893333-22.755556 23.893334zM425.528889 457.386667h-10.24c-12.515556 0-22.755556-10.24-22.755556-21.617778s10.24-21.617778 22.755556-21.617778h10.24v17.066667h-10.24c-3.413333 0-6.826667 2.275556-6.826667 5.688889 0 2.275556 3.413333 5.688889 6.826667 5.688889h10.24v14.791111z
    """)

    /// 拉绳：viewBox 0 0 1024 1024，绳圈朝下。
    static let cord: CGPath = parse("""
    M544 388.5V32c0-17.7-14.3-32-32-32s-32 14.3-32 32v356.5c0 42.2-21.2 81.3-55.9 105.2-86.6 59.4-147.7 195.6-147.7 294.7 0 130.1 105.5 235.6 235.6 235.6s235.6-105.5 235.6-235.6c0-99-61.1-235.2-147.7-294.7-34.7-23.8-55.9-63-55.9-105.2z m89.3 521.2C600.9 942.1 557.8 960 512 960s-88.9-17.9-121.3-50.3c-32.4-32.4-50.3-75.5-50.3-121.3 0-52.8 23-121.8 58.5-175.8 17.9-27.3 38.3-49.5 58.8-64.2 18.8-13.5 37.1-20.4 54.4-20.4s35.5 6.8 54.4 20.4c20.5 14.7 40.8 36.9 58.8 64.2 35.5 54 58.5 123 58.5 175.8-0.2 45.8-18 88.9-50.5 121.3z
    """)

    /// 等比缩放到 rect 内并居中。SVG 的 y 轴朝下，AppKit 朝上，所以纵向要翻一次。
    static func fitted(_ path: CGPath, in rect: CGRect) -> CGPath {
        let box = path.boundingBoxOfPath
        guard box.width > 0, box.height > 0 else { return path }
        let scale = min(rect.width / box.width, rect.height / box.height)
        let offsetX = (rect.width - box.width * scale) / 2
        let offsetY = (rect.height - box.height * scale) / 2
        var transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: -scale,
            tx: rect.minX + offsetX - box.minX * scale,
            ty: rect.maxY - offsetY + box.minY * scale
        )
        return path.copy(using: &transform) ?? path
    }

    static func parse(_ data: String) -> CGPath {
        var text = data.trimmingCharacters(in: .whitespacesAndNewlines)
        // WPF 的填充规则前缀：F0 = even-odd，F1 = nonzero。解析时丢掉，绘制侧统一用 even-odd。
        if text.hasPrefix("F0 ") || text.hasPrefix("F1 ") {
            text.removeFirst(3)
        }

        let path = CGMutablePath()
        var scanner = Scanner(text)
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastControl: CGPoint?
        var command: Character?

        while true {
            if let next = scanner.readCommand() {
                command = next
            } else if !scanner.peekNumber() {
                break
            }

            guard let cmd = command else { break }

            switch cmd {
            case "M", "m":
                let relative = cmd == "m"
                guard let point = scanner.readPoint(relative: relative, current: current) else {
                    command = nil
                    continue
                }
                path.move(to: point)
                current = point
                subpathStart = point
                // 后续裸数字按 lineto 处理（SVG 规范）。
                while scanner.peekNumber() {
                    guard let next = scanner.readPoint(relative: relative, current: current) else { break }
                    path.addLine(to: next)
                    current = next
                }
                command = nil
                lastControl = nil

            case "L", "l":
                let relative = cmd == "l"
                repeat {
                    guard let point = scanner.readPoint(relative: relative, current: current) else { break }
                    path.addLine(to: point)
                    current = point
                } while scanner.peekNumber()
                lastControl = nil

            case "H", "h":
                let relative = cmd == "h"
                repeat {
                    guard let x = scanner.readNumber() else { break }
                    let point = CGPoint(x: relative ? current.x + x : x, y: current.y)
                    path.addLine(to: point)
                    current = point
                } while scanner.peekNumber()
                lastControl = nil

            case "V", "v":
                let relative = cmd == "v"
                repeat {
                    guard let y = scanner.readNumber() else { break }
                    let point = CGPoint(x: current.x, y: relative ? current.y + y : y)
                    path.addLine(to: point)
                    current = point
                } while scanner.peekNumber()
                lastControl = nil

            case "C", "c":
                let relative = cmd == "c"
                repeat {
                    guard let c1 = scanner.readPoint(relative: relative, current: current),
                          let c2 = scanner.readPoint(relative: relative, current: current),
                          let end = scanner.readPoint(relative: relative, current: current)
                    else { break }
                    path.addCurve(to: end, control1: c1, control2: c2)
                    current = end
                    lastControl = c2
                } while scanner.peekNumber()

            case "S", "s":
                let relative = cmd == "s"
                repeat {
                    guard let c2 = scanner.readPoint(relative: relative, current: current),
                          let end = scanner.readPoint(relative: relative, current: current)
                    else { break }
                    let c1 = lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                    path.addCurve(to: end, control1: c1, control2: c2)
                    current = end
                    lastControl = c2
                } while scanner.peekNumber()

            case "Z", "z":
                path.closeSubpath()
                current = subpathStart
                lastControl = nil
                command = nil

            default:
                // 未实现的命令（Q/T/A）：停在这里，别把后续数据读错位。
                Log.write("SVGPath unsupported command \(cmd)")
                command = nil
                return path
            }
        }

        return path
    }

    /// 逐字符扫描数字。SVG 允许 `0-17.7` 这种负号紧贴上一数字的写法，
    /// 也允许省略前导 0（`.5`），所以不能简单按空格切分。
    private struct Scanner {
        private let scalars: [UnicodeScalar]
        private var index = 0

        init(_ text: String) {
            scalars = Array(text.unicodeScalars)
        }

        private mutating func skipSeparators() {
            while index < scalars.count {
                let value = scalars[index].value
                if value == 32 || value == 44 || value == 9 || value == 10 || value == 13 {
                    index += 1
                } else {
                    break
                }
            }
        }

        mutating func readCommand() -> Character? {
            skipSeparators()
            guard index < scalars.count else { return nil }
            let value = scalars[index].value
            let isLetter = (value >= 65 && value <= 90) || (value >= 97 && value <= 122)
            guard isLetter else { return nil }
            index += 1
            return Character(scalars[index - 1])
        }

        mutating func peekNumber() -> Bool {
            skipSeparators()
            guard index < scalars.count else { return false }
            let value = scalars[index].value
            return (value >= 48 && value <= 57) || value == 45 || value == 43 || value == 46
        }

        mutating func readNumber() -> CGFloat? {
            skipSeparators()
            guard index < scalars.count else { return nil }
            let start = index

            if scalars[index].value == 45 || scalars[index].value == 43 {
                index += 1
            }

            var sawDigit = false
            while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 {
                index += 1
                sawDigit = true
            }

            if index < scalars.count, scalars[index].value == 46 {
                index += 1
                while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 {
                    index += 1
                    sawDigit = true
                }
            }

            if sawDigit, index < scalars.count,
               scalars[index].value == 101 || scalars[index].value == 69 {
                let exponentStart = index
                index += 1
                if index < scalars.count, scalars[index].value == 45 || scalars[index].value == 43 {
                    index += 1
                }
                var sawExponentDigit = false
                while index < scalars.count, scalars[index].value >= 48, scalars[index].value <= 57 {
                    index += 1
                    sawExponentDigit = true
                }
                if !sawExponentDigit {
                    index = exponentStart
                }
            }

            guard sawDigit else {
                index = start
                return nil
            }

            let text = String(String.UnicodeScalarView(scalars[start..<index]))
            return CGFloat(Double(text) ?? 0)
        }

        mutating func readPoint(relative: Bool, current: CGPoint) -> CGPoint? {
            guard let x = readNumber(), let y = readNumber() else { return nil }
            return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
        }
    }
}
