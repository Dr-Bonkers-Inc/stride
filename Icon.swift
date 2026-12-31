import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func paint(_ hex: Int) -> NSColor {
    NSColor(
        srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: 1)
}
for points in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let side = points * density
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let context = NSGraphicsContext.current!.cgContext
        context.translateBy(x: CGFloat(side) * 0.09, y: CGFloat(side) * 0.91)
        let ratio = CGFloat(side) * 0.0082
        context.scaleBy(x: ratio, y: -ratio)
        let frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        let tile = NSBezierPath(roundedRect: frame, xRadius: 23, yRadius: 23)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -3), blur: 4, color: NSColor.black.withAlphaComponent(0.22).cgColor
        )
        paint(0x115143).setFill()
        tile.fill()
        context.restoreGState()
        NSGradient(starting: paint(0x1D856A), ending: paint(0x0B4438))!.draw(in: tile, angle: 70)
        tile.lineWidth = 0.95
        paint(0x9ED8B9).withAlphaComponent(0.3).setStroke()
        tile.stroke()
        let line = NSBezierPath()
        line.move(to: CGPoint(x: 20, y: 71))
        line.line(to: CGPoint(x: 55, y: 71))
        line.curve(
            to: CGPoint(x: 55, y: 50), controlPoint1: CGPoint(x: 70, y: 71),
            controlPoint2: CGPoint(x: 70, y: 50))
        line.line(to: CGPoint(x: 40, y: 50))
        line.curve(
            to: CGPoint(x: 40, y: 29), controlPoint1: CGPoint(x: 25, y: 50),
            controlPoint2: CGPoint(x: 25, y: 29))
        line.line(to: CGPoint(x: 56, y: 29))
        line.lineCapStyle = .round
        line.lineJoinStyle = .round
        line.lineWidth = 11
        context.setShadow(
            offset: CGSize(width: 0, height: -1), blur: 2, color: NSColor.black.withAlphaComponent(0.14).cgColor
        )
        paint(0xF9FFF8).setStroke()
        line.stroke()
        let arrow = NSBezierPath()
        arrow.move(to: CGPoint(x: 66, y: 16))
        arrow.line(to: CGPoint(x: 85, y: 29))
        arrow.line(to: CGPoint(x: 66, y: 42))
        arrow.close()
        arrow.lineJoinStyle = .round
        arrow.lineWidth = 2
        let orange = paint(0xFFAD61)
        orange.setFill()
        arrow.fill()
        orange.setStroke()
        arrow.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(points)x\(points)" + (density == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: folder.appendingPathComponent(filename))
    }
}
