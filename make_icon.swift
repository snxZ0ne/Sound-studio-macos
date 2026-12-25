import Foundation
import AppKit

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let size = 1024
let fSize = CGFloat(size)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: size * 4,
    bitsPerPixel: 32
), let graphicsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphicsCtx
let ctx = graphicsCtx.cgContext

// Rounded square background
let rect = CGRect(x: 40, y: 40, width: fSize - 80, height: fSize - 80)
let path = CGPath(roundedRect: rect, cornerWidth: 210, cornerHeight: 210, transform: nil)
ctx.addPath(path)
ctx.clip()

let colorSpace = CGColorSpaceCreateDeviceRGB()
let bgColors = [
    CGColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1.0),
    CGColor(red: 0.03, green: 0.035, blue: 0.06, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: fSize), end: CGPoint(x: fSize, y: 0), options: [])
}

// Glowing red halo
let center = CGPoint(x: fSize / 2, y: fSize / 2)
let redGlow = [
    CGColor(red: 1.0, green: 0.16, blue: 0.28, alpha: 0.42),
    CGColor(red: 1.0, green: 0.16, blue: 0.28, alpha: 0.0)
] as CFArray
if let rg = CGGradient(colorsSpace: colorSpace, colors: redGlow, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(rg, startCenter: center, startRadius: 0, endCenter: center, endRadius: 430, options: [])
}

// Concentric echo rings
let ringSpecs: [(CGFloat, CGFloat, CGColor)] = [
    (360, 12, CGColor(red: 0.08, green: 0.84, blue: 1.0, alpha: 0.30)),
    (280, 16, CGColor(red: 1.0, green: 0.18, blue: 0.30, alpha: 0.55)),
    (205, 22, CGColor(red: 1.0, green: 0.18, blue: 0.30, alpha: 0.90))
]
for (r, lw, col) in ringSpecs {
    ctx.setStrokeColor(col)
    ctx.setLineWidth(lw)
    ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
}

// Inner equalizer bars
let barHeights: [CGFloat] = [120, 220, 310, 240, 150]
let barW: CGFloat = 34
let gap: CGFloat = 22
let totalW = CGFloat(barHeights.count) * barW + CGFloat(barHeights.count - 1) * gap
let startX = center.x - totalW / 2

for (i, bh) in barHeights.enumerated() {
    let bx = startX + CGFloat(i) * (barW + gap)
    let by = center.y - bh / 2
    let bRect = CGRect(x: bx, y: by, width: barW, height: bh)
    let bPath = CGPath(roundedRect: bRect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
    ctx.addPath(bPath)
    if i == 2 {
        ctx.setFillColor(CGColor(red: 0.10, green: 0.88, blue: 1.0, alpha: 1.0))
    } else {
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.94))
    }
    ctx.fillPath()
}

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    exit(1)
}
try png.write(to: URL(fileURLWithPath: outPath))
