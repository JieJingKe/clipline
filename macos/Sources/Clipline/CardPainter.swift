import AppKit

/// 视觉常量。数值全部沿用原版 `LineWindow` / `CardView` 的 DIP 值，
/// 保证"绳子长度、卡片大小、间距、夹子位置"和 Windows 版是同一套。
enum Metrics {
    static let cardWidth: CGFloat = 200
    static let cardHeight: CGFloat = 132
    static let cardGap: CGFloat = 20
    static let sidePadding: CGFloat = 32
    static let lineOffset: CGFloat = 18
    static let panelHeight: CGFloat = lineOffset + cardHeight + 30
    static let step: CGFloat = cardWidth + cardGap
    static let edgeFade: CGFloat = 90

    /// 阴影留白：卡片本体之外多画一圈，模糊和夹子溢出才不会被裁掉。
    static let shadowPadding: CGFloat = 20
    static let viewWidth: CGFloat = cardWidth + shadowPadding * 2
    static let viewHeight: CGFloat = cardHeight + shadowPadding * 2
    static let bodyInView = NSRect(x: shadowPadding, y: shadowPadding, width: cardWidth, height: cardHeight)

    static let pinWidth: CGFloat = 34
    static let pinHeight: CGFloat = 21.5
    /// 只让夹子下缘 1/4 高度压在便签上，再多就糊住纸面。
    static let pinOverlap: CGFloat = pinHeight * 0.25

    static let cordWidth: CGFloat = 34
    static let cordHeight: CGFloat = 50
    static let cordRatio: CGFloat = 2.0 / 3.0
}

/// 牛皮纸便签的绘制。卡片本体、拖拽缩略图、离屏预览共用这一处，
/// 避免三处各画一份而走样。对应原版 `KraftPaper` + `CardView` 的渲染部分。
enum CardPainter {
    private static let ink = NSColor(srgbRed: 0x33 / 255, green: 0x22 / 255, blue: 0x11 / 255, alpha: 1)
    private static let edge = NSColor(srgbRed: 0xC9 / 255, green: 0xAE / 255, blue: 0x86 / 255, alpha: 0xB4 / 255)
    private static let shadowColor = NSColor(srgbRed: 0.29, green: 0.23, blue: 0.16, alpha: 0.28)

    private static let paper: NSGradient? = NSGradient(colors: [
        NSColor(srgbRed: 0xFD / 255, green: 0xF7 / 255, blue: 0xEA / 255, alpha: 0xFA / 255),
        NSColor(srgbRed: 0xF8 / 255, green: 0xEF / 255, blue: 0xDA / 255, alpha: 0xFA / 255),
        NSColor(srgbRed: 0xF1 / 255, green: 0xE2 / 255, blue: 0xC4 / 255, alpha: 0xF7 / 255),
    ])

    /// 金属银晾衣夹：白色高光 → 冷灰 → 亮边，模拟冲压不锈钢。
    private static let metalColors: [NSColor] = [
        NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.97),
        NSColor(srgbRed: 0xF2 / 255, green: 0xF5 / 255, blue: 0xF8 / 255, alpha: 0.97),
        NSColor(srgbRed: 0xD6 / 255, green: 0xDD / 255, blue: 0xE4 / 255, alpha: 1),
        NSColor(srgbRed: 0xB9 / 255, green: 0xC2 / 255, blue: 0xCC / 255, alpha: 1),
        NSColor(srgbRed: 0xED / 255, green: 0xF1 / 255, blue: 0xF5 / 255, alpha: 1),
    ]

    static func drawCard(_ item: ClipItem, in body: NSRect) {
        let shape = NSBezierPath(roundedRect: body, xRadius: 8, yRadius: 8)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowBlurRadius = 14
        shadow.shadowColor = shadowColor
        shadow.set()
        paper?.draw(in: shape, angle: -76)
        NSGraphicsContext.restoreGraphicsState()

        edge.setStroke()
        shape.lineWidth = 1
        shape.stroke()

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: body.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7).addClip()
        let content = body.insetBy(dx: 9, dy: 9)
        switch item.kind {
        case .text:
            drawText(item, in: content)
        case .image:
            drawImage(item, in: content)
        }
        NSGraphicsContext.restoreGraphicsState()

        drawClothespin(centerX: body.midX, cardTop: body.maxY)
    }

    private static func drawText(_ item: ClipItem, in rect: NSRect) {
        let font: NSFont = item.isMonospace
            ? NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            : NSFont.systemFont(ofSize: 12.5, weight: .regular)

        let style = NSMutableParagraphStyle()
        // 卡片只有 200pt 宽，中英混排 + 代码 + 长 URL 都会出现；
        // 按字符换行最稳，最后再统一补省略号（等价于 WPF 的 CharacterEllipsis）。
        style.lineBreakMode = .byCharWrapping
        style.lineSpacing = 1

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ink,
            .paragraphStyle: style,
        ]

        // 50KB 的长文本没必要整段排版：只画前 4000 字，复制出去仍是全文。
        let text = String(item.display.prefix(4000))
        guard !text.isEmpty else { return }

        func height(of value: String) -> CGFloat {
            (value as NSString).boundingRect(
                with: NSSize(width: rect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes
            ).height
        }

        var shown = text
        if height(of: text) > rect.height {
            // 二分找"加上省略号还塞得进卡片"的最长前缀，避免最后一行被硬切一半。
            var low = 0
            var high = text.count
            while low < high {
                let mid = (low + high + 1) / 2
                if height(of: String(text.prefix(mid)) + "…") <= rect.height {
                    low = mid
                } else {
                    high = mid - 1
                }
            }
            shown = String(text.prefix(low)) + "…"
        }

        (shown as NSString).draw(
            with: rect,
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
    }

    private static func drawImage(_ item: ClipItem, in rect: NSRect) {
        guard let path = item.imagePath, let image = NSImage(contentsOfFile: path) else { return }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return }

        let scale = min(rect.width / size.width, rect.height / size.height)
        let drawn = NSSize(width: size.width * scale, height: size.height * scale)
        let target = NSRect(
            x: rect.midX - drawn.width / 2,
            y: rect.midY - drawn.height / 2,
            width: drawn.width,
            height: drawn.height
        )
        image.draw(
            in: target,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )
    }

    /// 夹子横跨绳线，下缘压在便签顶上。
    static func drawClothespin(centerX: CGFloat, cardTop: CGFloat) {
        let rect = NSRect(
            x: centerX - Metrics.pinWidth / 2,
            y: cardTop - Metrics.pinOverlap,
            width: Metrics.pinWidth,
            height: Metrics.pinHeight
        )
        let path = SVGPath.fitted(SVGPath.clothespin, in: rect)
        fillAndStroke(
            path,
            colors: metalColors,
            angle: -70,
            stroke: NSColor(srgbRed: 0x6E / 255, green: 0x76 / 255, blue: 0x7E / 255, alpha: 0.69),
            lineWidth: 0.8
        )
    }

    static func drawRope(in rect: NSRect) {
        NSColor(white: 1, alpha: 0.85).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 1.5, yRadius: 1.5).fill()
    }

    static func drawCord(in rect: NSRect, hovered: Bool) {
        let path = SVGPath.fitted(SVGPath.cord, in: rect)

        let fill = hovered
            ? NSColor(srgbRed: 0xE8 / 255, green: 0xC7 / 255, blue: 0x8C / 255, alpha: 1)
            : NSColor(srgbRed: 0xC9 / 255, green: 0x9C / 255, blue: 0x66 / 255, alpha: 0.94)
        let stroke = hovered
            ? NSColor(srgbRed: 0x8A / 255, green: 0x5F / 255, blue: 0x2E / 255, alpha: 1)
            : NSColor(srgbRed: 0x5A / 255, green: 0x3C / 255, blue: 0x1E / 255, alpha: 0.94)

        fillAndStroke(path, color: fill, stroke: stroke, lineWidth: 1.1)
    }

    /// 用 CGContext 填/描路径。`NSBezierPath(cgPath:)` 要 macOS 14，
    /// 而这里的目标是 macOS 13，所以直接走 CoreGraphics，顺便能精确控制 even-odd。
    /// 渐变也走 `CGGradient`：`NSGradient.draw(in:)` 在 CGContext 裁剪下会画不出来。
    private static func fillAndStroke(
        _ path: CGPath,
        color: NSColor? = nil,
        colors: [NSColor]? = nil,
        angle: CGFloat = -90,
        stroke: NSColor? = nil,
        lineWidth: CGFloat = 1
    ) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        context.saveGState()
        context.addPath(path)
        if let colors,
           let gradient = CGGradient(
               colorsSpace: CGColorSpaceCreateDeviceRGB(),
               colors: colors.map(\.cgColor) as CFArray,
               locations: nil
           ) {
            context.clip(using: .evenOdd)
            let box = path.boundingBoxOfPath
            let radians = angle * .pi / 180
            let dx = cos(radians)
            let dy = sin(radians)
            let length = abs(box.width * dx) + abs(box.height * dy)
            let start = CGPoint(x: box.midX - dx * length / 2, y: box.midY - dy * length / 2)
            let end = CGPoint(x: box.midX + dx * length / 2, y: box.midY + dy * length / 2)
            context.drawLinearGradient(
                gradient,
                start: start,
                end: end,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        } else if let color {
            context.setFillColor(color.cgColor)
            context.fillPath(using: .evenOdd)
        }
        context.restoreGState()

        if let stroke {
            context.saveGState()
            context.addPath(path)
            context.setStrokeColor(stroke.cgColor)
            context.setLineWidth(lineWidth)
            context.strokePath()
            context.restoreGState()
        }
    }

    /// 拖拽时跟手的缩略图。
    static func snapshot(_ item: ClipItem, size: NSSize) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            let body = NSRect(
                x: (size.width - Metrics.cardWidth) / 2,
                y: (size.height - Metrics.cardHeight) / 2,
                width: Metrics.cardWidth,
                height: Metrics.cardHeight
            )
            drawCard(item, in: body)
            return true
        }
        return image
    }
}
