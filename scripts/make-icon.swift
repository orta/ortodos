#!/usr/bin/env swift
// Draws Ortodos's app icon at every size the asset catalog lists.
// Usage: swift scripts/make-icon.swift Ortodos/Assets.xcassets/AppIcon.appiconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Ortodos/Assets.xcassets/AppIcon.appiconset")

func draw(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s / 1024, y: s / 1024)

    // The body, on macOS's icon grid: 824pt square, 100pt in.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.28).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [
            NSColor(srgbRed: 0.36, green: 0.40, blue: 0.98, alpha: 1).cgColor,
            NSColor(srgbRed: 0.16, green: 0.64, blue: 0.98, alpha: 1).cgColor,
        ] as CFArray,
        locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 200, y: 924), end: CGPoint(x: 824, y: 100), options: [])
    // A soft highlight across the top.
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.08).cgColor)
    ctx.fillEllipse(in: CGRect(x: -100, y: 560, width: 1224, height: 700))
    ctx.restoreGState()

    // Three rows: a done circle and two open ones, each with a line.
    let rows: [(y: CGFloat, done: Bool, width: CGFloat)] = [(640, true, 300), (480, false, 360), (320, false, 250)]
    for row in rows {
        let circle = CGRect(x: 250, y: row.y - 55, width: 110, height: 110)
        if row.done {
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: circle)
            ctx.setStrokeColor(NSColor(srgbRed: 0.24, green: 0.50, blue: 0.98, alpha: 1).cgColor)
            ctx.setLineWidth(18)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: 280, y: row.y + 2))
            ctx.addLine(to: CGPoint(x: 302, y: row.y - 22))
            ctx.addLine(to: CGPoint(x: 333, y: row.y + 24))
            ctx.strokePath()
        } else {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
            ctx.setLineWidth(16)
            ctx.strokeEllipse(in: circle.insetBy(dx: 8, dy: 8))
        }
        let line = CGRect(x: 410, y: row.y - 20, width: row.width, height: 40)
        ctx.setFillColor(NSColor.white.withAlphaComponent(row.done ? 0.55 : 0.92).cgColor)
        ctx.addPath(CGPath(roundedRect: line, cornerWidth: 20, cornerHeight: 20, transform: nil))
        ctx.fillPath()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 64, 128, 256, 512, 1024] {
    try! draw(size: size).write(to: out.appendingPathComponent("icon_\(size).png"))
}
print("wrote icons to \(out.path)")
