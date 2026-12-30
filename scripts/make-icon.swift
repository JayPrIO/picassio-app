// Draws the app icon. Usage: swift scripts/make-icon.swift <folder.iconset>
import CoreGraphics
import Foundation
import ImageIO

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.displayP3)!

func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

func gradient(_ top: CGColor, _ bottom: CGColor) -> CGGradient {
    CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
}

/// Everything is laid out on a 1024-point canvas.
func draw(_ c: CGContext) {
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0, 0, 0, 0.35))
    c.addPath(tile); c.setFillColor(color(0.1, 0.11, 0.16)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(tile); c.clip()
    c.drawLinearGradient(gradient(color(0.2, 0.22, 0.31), color(0.07, 0.08, 0.12)), start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
    c.restoreGState()

    // Two photos fanned out behind the front one: there is always a next photo.
    for (angle, fill) in [(0.2, color(0.36, 0.72, 0.68)), (0.09, color(0.98, 0.72, 0.3))] {
        c.saveGState()
        c.translateBy(x: 512, y: 500); c.rotate(by: angle)
        c.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: color(0, 0, 0, 0.35))
        c.addPath(CGPath(roundedRect: CGRect(x: -270, y: -205, width: 540, height: 410), cornerWidth: 34, cornerHeight: 34, transform: nil))
        c.setFillColor(fill); c.fillPath()
        c.restoreGState()
    }

    c.saveGState()
    c.translateBy(x: 512, y: 500); c.rotate(by: -0.03)
    let card = CGRect(x: -270, y: -205, width: 540, height: 410)
    c.setShadow(offset: CGSize(width: 0, height: -8), blur: 24, color: color(0, 0, 0, 0.45))
    c.addPath(CGPath(roundedRect: card, cornerWidth: 34, cornerHeight: 34, transform: nil))
    c.setFillColor(color(1, 1, 1)); c.fillPath()
    c.setShadow(offset: .zero, blur: 0, color: nil)

    let picture = card.insetBy(dx: 26, dy: 26)
    c.addPath(CGPath(roundedRect: picture, cornerWidth: 16, cornerHeight: 16, transform: nil)); c.clip()
    c.drawLinearGradient(gradient(color(0.98, 0.45, 0.4), color(1, 0.8, 0.5)), start: CGPoint(x: 0, y: picture.maxY), end: CGPoint(x: 0, y: -80), options: [.drawsAfterEndLocation])
    c.setFillColor(color(1, 0.96, 0.8)); c.fillEllipse(in: CGRect(x: 70, y: 30, width: 96, height: 96))
    func hills(_ points: [(Double, Double)], _ fill: CGColor) {
        c.beginPath(); c.move(to: CGPoint(x: picture.minX, y: picture.minY))
        for (x, y) in points { c.addLine(to: CGPoint(x: x, y: y)) }
        c.addLine(to: CGPoint(x: picture.maxX, y: picture.minY)); c.closePath()
        c.setFillColor(fill); c.fillPath()
    }
    hills([(-244, -40), (-110, 92), (20, -50), (120, 30), (244, -70)], color(0.43, 0.27, 0.55))
    hills([(-244, -120), (-60, -30), (60, -110), (160, -50), (244, -110)], color(0.19, 0.16, 0.36))
    c.restoreGState()
}

try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high
        c.scaleBy(x: Double(pixels) / 1024, y: Double(pixels) / 1024)
        draw(c)
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let out = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(out, c.makeImage()!, nil)
        guard CGImageDestinationFinalize(out) else { fatalError("couldn't write \(name)") }
    }
}
