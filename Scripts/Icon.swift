import AppKit

let folder = URL(fileURLWithPath: "build/Menu.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = side * scale
        let bmp = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let draw = NSGraphicsContext(bitmapImageRep: bmp)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = draw
        draw.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        let outer = NSBezierPath(
            roundedRect: NSRect(x: 104, y: 104, width: 816, height: 816), xRadius: 184, yRadius: 184)
        let top = NSColor(srgbRed: 0.05, green: 0.77, blue: 0.68, alpha: 1)
        let bottom = NSColor(srgbRed: 0, green: 0.26, blue: 0.34, alpha: 1)
        NSGradient(starting: bottom, ending: top)!.draw(in: outer, angle: 68)
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ c: NSColor) {
            c.setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
        }
        let white = NSColor.white
        rect(463, 264, 98, 113, 25, white)
        rect(367, 233, 290, 44, 22, white)
        rect(196, 318, 632, 451, 70, white)
        rect(231, 369, 562, 363, 36, NSColor(srgbRed: 0.02, green: 0.17, blue: 0.23, alpha: 1))
        let mint = NSColor(srgbRed: 0.33, green: 0.96, blue: 0.79, alpha: 1)
        let p = NSBezierPath()
        p.appendArc(
            withCenter: NSPoint(x: 512, y: 549), radius: 105, startAngle: 142, endAngle: 38, clockwise: false)
        p.lineWidth = 45
        p.lineCapStyle = .round
        mint.setStroke()
        p.stroke()
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 568, y: 590))
        arrow.line(to: NSPoint(x: 630, y: 682))
        arrow.line(to: NSPoint(x: 690, y: 590))
        arrow.close()
        mint.setFill()
        arrow.fill()
        rect(468, 513, 86, 86, 43, white)
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try bmp.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(file))
    }
}
