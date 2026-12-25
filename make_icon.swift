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

// Liquid Glass rounded square
let rect = CGRect(x: 40, y: 40, width: fSize - 80, height: fSize - 80)
let path = CGPath(roundedRect: rect, cornerWidth: 225, cornerHeight: 225, transform: nil)
ctx.addPath(path)
ctx.clip()

let colorSpace = CGColorSpaceCreateDeviceRGB()
let bgColors = [
    CGColor(red: 0.08, green: 0.14, blue: 0.10, alpha: 1.0),
    CGColor(red: 0.02, green: 0.05, blue: 0.04, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: fSize), end: CGPoint(x: fSize, y: 0), options: [])
}

// Electric lime radial glow
let center = CGPoint(x: fSize / 2, y: fSize / 2)
let limeGlow = [
    CGColor(red: 0.64, green: 1.0, blue: 0.12, alpha: 0.44),
    CGColor(red: 0.24, green: 0.96, blue: 0.78, alpha: 0.14),
    CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
] as CFArray
if let lg = CGGradient(colorsSpace: colorSpace, colors: limeGlow, locations: [0.0, 0.48, 1.0]) {
    ctx.drawRadialGradient(lg, startCenter: center, startRadius: 0, endCenter: center, endRadius: 460, options: [])
}

// Top specular Liquid Glass highlight
let sheenRect = CGRect(x: 80, y: fSize * 0.52, width: fSize - 160, height: fSize * 0.42)
let sheenPath = CGPath(ellipseIn: sheenRect, transform: nil)
ctx.saveGState()
ctx.addPath(sheenPath)
ctx.clip()
let sheenColors = [
    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
] as CFArray
if let sg = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(sg, start: CGPoint(x: center.x, y: fSize - 60), end: CGPoint(x: center.x, y: fSize * 0.52), options: [])
}
ctx.restoreGState()

// Concentric glass echo rings (Lime & Mint)
let ringSpecs: [(CGFloat, CGFloat, CGColor)] = [
    (365, 11, CGColor(red: 0.24, green: 0.96, blue: 0.78, alpha: 0.34)),
    (285, 15, CGColor(red: 0.64, green: 1.0, blue: 0.12, alpha: 0.58)),
    (208, 22, CGColor(red: 0.64, green: 1.0, blue: 0.12, alpha: 0.92))
]
for (r, lw, col) in ringSpecs {
    ctx.setStrokeColor(col)
    ctx.setLineWidth(lw)
    ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
}

// Frosted glass equalizer bars
let barHeights: [CGFloat] = [130, 235, 325, 255, 160]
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
        ctx.setFillColor(CGColor(red: 0.64, green: 1.0, blue: 0.12, alpha: 1.0))
    } else {
        ctx.setFillColor(CGColor(red: 0.96, green: 1.0, blue: 0.96, alpha: 0.90))
    }
    ctx.fillPath()
}

// Glass rim stroke
ctx.resetClip()
let rimPath = CGPath(roundedRect: rect, cornerWidth: 225, cornerHeight: 225, transform: nil)
ctx.addPath(rimPath)
ctx.setStrokeColor(CGColor(red: 0.85, green: 1.0, blue: 0.72, alpha: 0.45))
ctx.setLineWidth(10)
ctx.strokePath()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    exit(1)
}
try png.write(to: URL(fileURLWithPath: outPath))
