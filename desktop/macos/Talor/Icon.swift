import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        let side = CGFloat(pixels)
        ctx.cgContext.scaleBy(x: side / 512, y: side / 512)
        NSColor(calibratedRed: 0.135, green: 0.145, blue: 0.13, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 35, y: 35, width: 442, height: 442), xRadius: 94, yRadius: 94).fill()
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont(name: "Didot-Italic", size: 340) ?? NSFont.systemFont(ofSize: 340),
                                                   .foregroundColor: NSColor(calibratedWhite: 0.97, alpha: 1)]
        let glyph = "T" as NSString
        glyph.draw(at: NSPoint(x: (512 - glyph.size(withAttributes: attrs).width) / 2 - 10, y: 57), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: destination.appendingPathComponent(name))
    }
}
