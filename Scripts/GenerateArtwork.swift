import AppKit

func image(width: Int, height: Int, draw: (CGContext) -> Void) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    draw(context.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

func shield(_ context: CGContext) {
    context.setLineJoin(.round)
    context.setLineCap(.round)
    context.setStrokeColor(NSColor(red: 0.95, green: 0.93, blue: 0.88, alpha: 1).cgColor)
    context.setLineWidth(34)
    let outline = CGMutablePath()
    outline.move(to: .init(x: 512, y: 796))
    outline.addLine(to: .init(x: 728, y: 704))
    outline.addLine(to: .init(x: 728, y: 508))
    outline.addCurve(to: .init(x: 512, y: 224), control1: .init(x: 728, y: 368), control2: .init(x: 626, y: 276))
    outline.addCurve(to: .init(x: 296, y: 508), control1: .init(x: 398, y: 276), control2: .init(x: 296, y: 368))
    outline.addLine(to: .init(x: 296, y: 704)); outline.closeSubpath()
    context.addPath(outline); context.strokePath()
    let half = CGMutablePath()
    half.move(to: .init(x: 512, y: 754)); half.addLine(to: .init(x: 338, y: 679)); half.addLine(to: .init(x: 338, y: 508))
    half.addCurve(to: .init(x: 512, y: 269), control1: .init(x: 338, y: 395), control2: .init(x: 418, y: 317)); half.closeSubpath()
    context.setFillColor(NSColor(red: 0.9, green: 0.63, blue: 0.44, alpha: 1).cgColor)
    context.addPath(half); context.fillPath()
    context.setLineWidth(28)
    context.move(to: .init(x: 512, y: 602)); context.addLine(to: .init(x: 622, y: 602))
    context.addLine(to: .init(x: 622, y: 408)); context.addLine(to: .init(x: 512, y: 408)); context.strokePath()
    context.setFillColor(NSColor(red: 0.95, green: 0.93, blue: 0.88, alpha: 1).cgColor)
    for y in [602, 408] { context.fillEllipse(in: .init(x: 597, y: y - 25, width: 50, height: 50)) }
}

@main enum GenerateArtwork {
    static func main() throws {
        let destination = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let iconset = destination.appendingPathComponent("AppIcon.iconset")
        try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let size = base * scale
                let bitmap = image(width: size, height: size) { context in
                    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
                    let shape = CGPath(roundedRect: .init(x: 64, y: 64, width: 896, height: 896), cornerWidth: 208, cornerHeight: 208, transform: nil)
                    context.addPath(shape); context.clip()
                    let colors = [NSColor(red: 0.1, green: 0.12, blue: 0.1, alpha: 1).cgColor,
                                  NSColor(red: 0.2, green: 0.23, blue: 0.21, alpha: 1).cgColor] as CFArray
                    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
                    context.drawLinearGradient(gradient, start: .zero, end: .init(x: 1024, y: 1024), options: [])
                    shield(context)
                }
                let suffix = scale == 2 ? "@2x" : ""
                try bitmap.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent("icon_\(base)x\(base)\(suffix).png"))
            }
        }
    }
}
