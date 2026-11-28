import AppKit

/// 离屏把"收起态"和"展开态"画成一张 PNG，用来看真实比例下的观感。
/// 对应原版 `--render-preview`：背景从左到右由白到深灰，一次看清亮、暗两种桌面。
enum PreviewRenderer {
    static func render(to path: String) -> Int32 {
        let scene = NSSize(width: 980, height: 300)
        let scale: CGFloat = 2

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(scene.width * scale),
            pixelsHigh: Int(scene.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return 1 }

        rep.size = scene
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return 1 }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context

        let background = NSGradient(colors: [
            NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
            NSColor(srgbRed: 0xF2 / 255, green: 0xF3 / 255, blue: 0xF5 / 255, alpha: 1),
            NSColor(srgbRed: 0x3A / 255, green: 0x3E / 255, blue: 0x44 / 255, alpha: 1),
            NSColor(srgbRed: 0x1F / 255, green: 0x22 / 255, blue: 0x26 / 255, alpha: 1),
        ])
        background?.draw(in: NSRect(origin: .zero, size: scene), angle: 0)

        func rectFromTop(_ top: CGFloat, x: CGFloat, width: CGFloat, height: CGFloat) -> NSRect {
            NSRect(x: x, y: scene.height - top - height, width: width, height: height)
        }

        // 收起态：一条白线 + 2/3 处的拉绳锚点。
        let ropeX: CGFloat = 40
        let ropeWidth: CGFloat = 900
        CardPainter.drawRope(in: rectFromTop(18, x: ropeX, width: ropeWidth, height: 3))

        let cordRect = rectFromTop(
            18,
            x: ropeX + ropeWidth * Metrics.cordRatio - Metrics.cordWidth / 2,
            width: Metrics.cordWidth,
            height: Metrics.cordHeight
        )
        CardPainter.drawCord(in: cordRect, hovered: false)

        // 展开态：白线 + 四张牛皮纸便签（图文同宽，最新的一张挂最右）。
        // 绳线在卡片上方 6pt：面板里 lineOffset=18、线高 3、线顶 12，这里照搬。
        CardPainter.drawRope(in: rectFromTop(112, x: ropeX, width: ropeWidth, height: 3))

        let samples: [ClipItem] = [
            text("git rebase --interactive HEAD~3", mono: true),
            text("https://github.com/JieJingKe/clipline"),
            text("Clipline 把刚复制的内容晾在屏幕顶边，需要时再取。"),
            text("⌃⌥T 开关绳子，滚轮沿着绳子翻看更早的卡片。"),
        ]

        for (index, item) in samples.enumerated() {
            let x = ropeX + 30 + CGFloat(index) * Metrics.step
            CardPainter.drawCard(item, in: rectFromTop(118, x: x, width: Metrics.cardWidth, height: Metrics.cardHeight))
        }

        NSGraphicsContext.restoreGraphicsState()

        guard let png = rep.representation(using: .png, properties: [:]) else { return 1 }
        do {
            try png.write(to: URL(fileURLWithPath: path))
        } catch {
            Log.write("render-preview write failed: \(error.localizedDescription)")
            return 1
        }

        Log.write("render-preview → \(path)")
        return 0
    }

    private static func text(_ value: String, mono: Bool = false) -> ClipItem {
        ClipItem(
            kind: .text,
            text: value,
            imagePath: nil,
            label: "preview",
            isMonospace: mono
        )
    }
}
