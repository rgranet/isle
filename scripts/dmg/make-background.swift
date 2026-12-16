// Isle — draws the DMG window background (scripts/dmg/background.tiff).
// GPL v3 — see LICENSE at the repository root.
//
// Only needed to change the artwork: swift scripts/dmg/make-background.swift
// Icon positions must match scripts/make-dmg.sh.
import AppKit

let size = NSSize(width: 640, height: 400)
let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "scripts/dmg/background.tiff")

func draw() {
    // Finder draws the icon names in black or white depending on the system
    // appearance, so the background stays mid-tone to keep both readable.
    NSGradient(
        starting: NSColor(srgbRed: 0.33, green: 0.50, blue: 0.58, alpha: 1),
        ending: NSColor(srgbRed: 0.27, green: 0.45, blue: 0.54, alpha: 1)
    )!.draw(in: NSRect(origin: .zero, size: size), angle: -90)

    func text(_ string: String, size fontSize: CGFloat, weight: NSFont.Weight, top: CGFloat) {
        let attributed = NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: fontSize, weight: weight),
            .foregroundColor: NSColor.white,
        ])
        let bounds = attributed.size()
        attributed.draw(at: NSPoint(x: (size.width - bounds.width) / 2, y: size.height - top - bounds.height))
    }
    text("Drag Isle onto the Applications folder", size: 22, weight: .semibold, top: 40)
    text("Glissez Isle sur le dossier Applications", size: 15, weight: .medium, top: 72)
    text("Then open Isle from Applications  ·  Ouvrez ensuite Isle depuis Applications", size: 12, weight: .medium, top: 346)

    // Arrow between the two icons, centred on their row (200 pt from the top).
    let arrow = NSBezierPath()
    arrow.lineWidth = 7
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 272, y: 200))
    arrow.line(to: NSPoint(x: 368, y: 200))
    arrow.move(to: NSPoint(x: 344, y: 224))
    arrow.line(to: NSPoint(x: 368, y: 200))
    arrow.line(to: NSPoint(x: 344, y: 176))
    NSColor.white.setStroke()
    arrow.stroke()
}

// One TIFF holding a 1x and a 2x representation, so it stays sharp on Retina.
let representations = [1, 2].map { scale -> NSBitmapImageRep in
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}
try NSBitmapImageRep.representationOfImageReps(
    in: representations, using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue]
)!.write(to: output)
