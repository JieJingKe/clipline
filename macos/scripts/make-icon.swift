#!/usr/bin/env swift
// 生成 Clipline 的 App 图标（.icns）。
//
// 图形和 app 内部保持一致：牛皮纸便签 + 银白晾衣夹 + 一根绳线。
// 每个尺寸单独绘制（不是缩放大图），保证 16px 下也能认出"夹在绳上的便签"。
//
// 用法：
//   swift scripts/make-icon.swift Packaging/AppIcon.icns
//
// 只在改图标时才需要跑；产物已随仓库提交，build-app.sh 直接打包用它。

import AppKit
import Foundation

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Packaging/AppIcon.icns"
let outputURL = URL(fileURLWithPath: outputPath)

// MARK: - 画一张

func drawIcon(pixels: Int) -> NSBitmapImageRep {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { fatalError("无法创建位图") }

    guard let context = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("无法创建绘图上下文") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context

    let size = CGFloat(pixels)
    let s = size / 1024.0            // 所有几何按 1024 画布书写，再整体缩放
    let full = NSRect(x: 0, y: 0, width: size, height: size)

    // 背景：圆角矩形（macOS Big Sur 之后图标的圆角约占边长 22.4%），暖琥珀渐变。
    let radius = 224.0 * s
    let plate = NSBezierPath(roundedRect: full.insetBy(dx: 24 * s, dy: 24 * s), xRadius: radius, yRadius: radius)
    plate.addClip()
    NSGradient(colors: [
        NSColor(srgbRed: 0.98, green: 0.89, blue: 0.72, alpha: 1),
        NSColor(srgbRed: 0.91, green: 0.74, blue: 0.49, alpha: 1),
        NSColor(srgbRed: 0.82, green: 0.61, blue: 0.36, alpha: 1),
    ])?.draw(in: full, angle: -90)

    // 绳线：偏上的一条横线，两端略向外溢，像绷在画框外。
    let lineY = 745.0 * s
    let rope = NSBezierPath()
    rope.move(to: NSPoint(x: -40 * s, y: lineY))
    rope.line(to: NSPoint(x: size + 40 * s, y: lineY))
    rope.lineWidth = max(1, 22 * s)
    rope.lineCapStyle = .round
    NSColor(srgbRed: 1.0, green: 0.98, blue: 0.94, alpha: 0.95).setStroke()
    rope.stroke()

    // 便签：绳子下方挂着的一张方形便签，略微歪一点，才有"晾着"的感觉。
    NSGraphicsContext.saveGraphicsState()
    let center = NSPoint(x: size / 2, y: 400 * s)
    let rotate = NSAffineTransform()
    rotate.translateX(by: center.x, yBy: center.y)
    rotate.rotate(byDegrees: -3)
    rotate.translateX(by: -center.x, yBy: -center.y)
    rotate.concat()

    let cardW = 470.0 * s
    let cardH = 470.0 * s
    let card = NSRect(x: center.x - cardW / 2, y: center.y - cardH / 2, width: cardW, height: cardH)
    let cardPath = NSBezierPath(roundedRect: card, xRadius: 26 * s, yRadius: 26 * s)
    NSColor(srgbRed: 0.99, green: 0.96, blue: 0.89, alpha: 1).setFill()
    cardPath.fill()
    NSColor(srgbRed: 0.78, green: 0.67, blue: 0.52, alpha: 1).setStroke()
    cardPath.lineWidth = max(1, 6 * s)
    cardPath.stroke()

    // 便签上的两行"内容"，大尺寸才画，小尺寸画了只会糊成噪点。
    if pixels >= 128 {
        NSColor(srgbRed: 0.35, green: 0.27, blue: 0.17, alpha: 0.55).setFill()
        for (index, w) in [0.62, 0.44].enumerated() {
            let barH = 26.0 * s
            let bar = NSRect(
                x: card.minX + 66 * s,
                y: card.maxY - (150.0 + CGFloat(index) * 78) * s,
                width: cardW * CGFloat(w),
                height: barH
            )
            NSBezierPath(roundedRect: bar, xRadius: barH / 2, yRadius: barH / 2).fill()
        }
    }

    // 晾衣夹：压着便签上沿，两瓣 + 中间那道缝。
    let pinW = 132.0 * s
    let pinH = 210.0 * s
    let pinRect = NSRect(
        x: card.midX - pinW / 2,
        y: card.maxY - pinH * 0.42,
        width: pinW,
        height: pinH
    )
    let pin = NSBezierPath(roundedRect: pinRect, xRadius: pinW * 0.28, yRadius: pinW * 0.28)
    NSColor(srgbRed: 0.97, green: 0.96, blue: 0.94, alpha: 1).setFill()
    pin.fill()
    NSColor(srgbRed: 0.55, green: 0.53, blue: 0.50, alpha: 1).setStroke()
    pin.lineWidth = max(1, 7 * s)
    pin.stroke()

    // 夹子中间那道缝
    let seam = NSRect(
        x: pinRect.midX - 3 * s,
        y: pinRect.minY + pinH * 0.18,
        width: 6 * s,
        height: pinH * 0.46
    )
    NSColor(srgbRed: 0.55, green: 0.53, blue: 0.50, alpha: 0.75).setFill()
    seam.fill()

    // 夹子上方的弹簧扣（小圆头），让轮廓更像夹子而不是一张白卡。
    let knob = NSRect(
        x: pinRect.midX - pinW * 0.16,
        y: pinRect.maxY - pinH * 0.16,
        width: pinW * 0.32,
        height: pinW * 0.32
    )
    let knobPath = NSBezierPath(ovalIn: knob)
    NSColor(srgbRed: 0.86, green: 0.84, blue: 0.81, alpha: 1).setFill()
    knobPath.fill()
    NSColor(srgbRed: 0.55, green: 0.53, blue: 0.50, alpha: 1).setStroke()
    knobPath.lineWidth = max(1, 6 * s)
    knobPath.stroke()

    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// MARK: - 生成 iconset

let fileManager = FileManager.default
let iconsetURL = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? fileManager.removeItem(at: iconsetURL)
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

// iconutil 认的命名：1x 与 2x 成对出现，内容宽度覆盖 16…512 共 10 个文件。
let entries: [(name: String, pixels: Int)] = [
    ("icon_16x16", 16),
    ("icon_16x16@2x", 32),
    ("icon_32x32", 32),
    ("icon_32x32@2x", 64),
    ("icon_128x128", 128),
    ("icon_128x128@2x", 256),
    ("icon_256x256", 256),
    ("icon_256x256@2x", 512),
    ("icon_512x512", 512),
    ("icon_512x512@2x", 1024),
]

for entry in entries {
    let rep = drawIcon(pixels: entry.pixels)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG 编码失败：\(entry.name)")
    }
    try data.write(to: iconsetURL.appendingPathComponent("\(entry.name).png"))
}

// MARK: - 打包成 icns

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]
try process.run()
process.waitUntilExit()

guard process.terminationStatus == 0 else {
    FileHandle.standardError.write(Data("iconutil 失败，退出码 \(process.terminationStatus)\n".utf8))
    exit(1)
}

try? fileManager.removeItem(at: iconsetURL)

let bytes = ((try? fileManager.attributesOfItem(atPath: outputURL.path))?[.size] as? Int) ?? 0
print("已生成 \(outputURL.path)（\(bytes) 字节，10 个尺寸）")