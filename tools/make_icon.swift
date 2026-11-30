// Usage: swiftc tools/make_icon.swift -o /tmp/make_icon && /tmp/make_icon AppIcon.iconset
import Cocoa

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let S = CGFloat(px)
    ctx.scaleBy(x: S / 1024, y: S / 1024)

    // Rounded-square "paper"
    let tile = CGRect(x: 52, y: 52, width: 920, height: 920)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 205, cornerHeight: 205, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor(white: 0, alpha: 0.3).cgColor)
    ctx.addPath(tilePath); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                        colors: [NSColor(srgbRed: 0.99, green: 0.97, blue: 0.90, alpha: 1).cgColor,
                                 NSColor(srgbRed: 0.88, green: 0.94, blue: 1.0, alpha: 1).cgColor] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 972), end: CGPoint(x: 0, y: 52), options: [])

    // Rainbow squiggle, drawn as many small colored segments
    func pt(_ t: CGFloat) -> CGPoint {
        CGPoint(x: 190 + t * 650, y: 400 + sin(t * .pi * 2.2 + 0.4) * 190 + t * 120)
    }
    ctx.setLineCap(.round)
    ctx.setLineWidth(96)
    let n = 160
    for i in 0..<n {
        let a = pt(CGFloat(i) / CGFloat(n)), b = pt(CGFloat(i + 1) / CGFloat(n))
        ctx.setStrokeColor(NSColor(hue: CGFloat(i) / CGFloat(n) * 0.85, saturation: 0.85, brightness: 1, alpha: 1).cgColor)
        ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
    }

    // Sparkles
    func star(_ p: CGPoint, _ size: CGFloat, _ color: NSColor) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let glow = CGGradient(colorsSpace: space, colors: [color.withAlphaComponent(0.6).cgColor,
                              color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(glow, startCenter: p, startRadius: 0, endCenter: p, endRadius: size * 1.3, options: [])
        let path = CGMutablePath()
        for i in 0..<8 {
            let ang = CGFloat(i) * .pi / 4 + .pi / 2
            let r = i % 2 == 0 ? size : size * 0.2
            let q = CGPoint(x: p.x + cos(ang) * r, y: p.y + sin(ang) * r)
            i == 0 ? path.move(to: q) : path.addLine(to: q)
        }
        path.closeSubpath()
        ctx.addPath(path); ctx.setFillColor(color.cgColor)
        ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(5); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: p.x - size * 0.14, y: p.y - size * 0.14, width: size * 0.28, height: size * 0.28))
    }
    star(CGPoint(x: 760, y: 790), 100, NSColor(srgbRed: 1, green: 0.75, blue: 0.1, alpha: 1))
    star(CGPoint(x: 250, y: 740), 62, NSColor(srgbRed: 0.2, green: 0.8, blue: 1, alpha: 1))
    star(CGPoint(x: 600, y: 230), 54, NSColor(srgbRed: 0.95, green: 0.3, blue: 0.7, alpha: 1))
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: URL(fileURLWithPath: "\(dir)/icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: URL(fileURLWithPath: "\(dir)/icon_\(base)x\(base)@2x.png"))
}
