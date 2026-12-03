#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let fm = FileManager.default
let tempDir = fm.temporaryDirectory.appendingPathComponent("ai-usage-icon-\(UUID().uuidString)")
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset")
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempDir) }

func drawIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let scale = s / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 185
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft outer drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -14),
        blur: 28,
        color: NSColor.black.withAlphaComponent(0.45).cgColor
    )
    ctx.addPath(tilePath)
    ctx.setFillColor(NSColor(red: 0.055, green: 0.071, blue: 0.114, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // Background obsidian-indigo gradient
    let cs = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(red: 0.047, green: 0.063, blue: 0.106, alpha: 1.0).cgColor,
        NSColor(red: 0.094, green: 0.125, blue: 0.200, alpha: 1.0).cgColor,
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    }

    // Subtle radial ambient glow
    let glowColors = [
        NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 0.22).cgColor,
        NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 0.0).cgColor,
    ] as CFArray
    if let rad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            rad,
            startCenter: CGPoint(x: 512, y: 512),
            startRadius: 20,
            endCenter: CGPoint(x: 512, y: 512),
            endRadius: 380,
            options: []
        )
    }

    // Base ring track
    let center = CGPoint(x: 512, y: 512)
    let ringRadius: CGFloat = 235
    let ringWidth: CGFloat = 52
    ctx.setLineWidth(ringWidth)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Three segmented quota arcs: emerald, coral, sky blue
    let segments: [(CGFloat, CGFloat, NSColor)] = [
        (95, 200, NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)),
        (230, 325, NSColor(red: 0.878, green: 0.478, blue: 0.373, alpha: 1.0)),
        (355, 65, NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0)),
    ]
    for (startDeg, endDeg, color) in segments {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 18, color: color.withAlphaComponent(0.45).cgColor)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(ringWidth)
        ctx.setLineCap(.round)
        ctx.addArc(
            center: center,
            radius: ringRadius,
            startAngle: startDeg * .pi / 180.0,
            endAngle: endDeg * .pi / 180.0,
            clockwise: false
        )
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Luminous 4-point AI spark centerpiece
    let outer: CGFloat = 128
    let inner: CGFloat = 42
    let spark = CGMutablePath()
    spark.move(to: CGPoint(x: center.x, y: center.y + outer))
    spark.addLine(to: CGPoint(x: center.x + inner, y: center.y + inner))
    spark.addLine(to: CGPoint(x: center.x + outer, y: center.y))
    spark.addLine(to: CGPoint(x: center.x + inner, y: center.y - inner))
    spark.addLine(to: CGPoint(x: center.x, y: center.y - outer))
    spark.addLine(to: CGPoint(x: center.x - inner, y: center.y - inner))
    spark.addLine(to: CGPoint(x: center.x - outer, y: center.y))
    spark.addLine(to: CGPoint(x: center.x - inner, y: center.y + inner))
    spark.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: 24,
        color: NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 0.65).cgColor
    )
    ctx.addPath(spark)
    ctx.setFillColor(NSColor(red: 0.945, green: 0.969, blue: 1.0, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Inner glass rim highlight
    ctx.addPath(tilePath)
    ctx.setLineWidth(6)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in entries {
    let data = drawIcon(size: px)
    try data.write(to: iconsetDir.appendingPathComponent(name))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outputPath]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
