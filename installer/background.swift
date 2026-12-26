// Draws the picture behind the icons in the window of QHold.dmg. build.sh runs it.
//
// The window is 600 x 400 points. installer/DS_Store holds its size and puts the icons, 120 points wide,
// at (160, 136) and (440, 136), measured from the top left. Finder can cover the lowest 60 points with its bars.
import AppKit

let size = NSSize(width: 600, height: 400)
let ink = NSColor(srgbRed: 0.114, green: 0.114, blue: 0.122, alpha: 1)
let grey = NSColor(srgbRed: 0.40, green: 0.40, blue: 0.42, alpha: 1)

func write(_ words: String, _ points: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, y: CGFloat) {
    let text = NSAttributedString(
        string: words, attributes: [.font: NSFont.systemFont(ofSize: points, weight: weight), .foregroundColor: color])
    text.draw(at: NSPoint(x: (size.width - text.size().width) / 2, y: y))
}

func draw() {
    // Light also in dark mode: over a picture, Finder writes the names of the icons in black.
    NSGradient(
        starting: NSColor(srgbRed: 0.985, green: 0.985, blue: 0.99, alpha: 1),
        ending: NSColor(srgbRed: 0.925, green: 0.93, blue: 0.945, alpha: 1))!
        .draw(in: NSRect(origin: .zero, size: size), angle: 90)

    // On its way to Applications the arrow goes round once, like the ring that fills while ⌘Q is held.
    let arrow = NSBezierPath()
    arrow.lineWidth = 5.5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 232, y: 164))
    arrow.curve(
        to: NSPoint(x: 310.7, y: 148.2), controlPoint1: NSPoint(x: 258, y: 168), controlPoint2: NSPoint(x: 292, y: 162))
    arrow.appendArc(withCenter: NSPoint(x: 296, y: 128), radius: 25, startAngle: 54, endAngle: -234, clockwise: true)
    arrow.curve(
        to: NSPoint(x: 367, y: 124), controlPoint1: NSPoint(x: 300, y: 164), controlPoint2: NSPoint(x: 340, y: 150))
    arrow.move(to: NSPoint(x: 349, y: 121))
    arrow.line(to: NSPoint(x: 367, y: 124))
    arrow.line(to: NSPoint(x: 362, y: 141.5))
    ink.setStroke()
    arrow.stroke()

    write("Drag QHold to Applications", 22, .semibold, ink, y: 243)
    write("Then open it there to finish the setup.", 14, .regular, grey, y: 275)
    write("If macOS blocks it, click Open Anyway in System Settings › Privacy & Security.", 12, .regular, grey, y: 301)
}

// One picture for ordinary screens and one for Retina screens, in the same file.
let pictures = [1, 2].map { scale in
    let picture = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!.retagging(with: .sRGB)!
    picture.size = size
    let context = NSGraphicsContext(bitmapImageRep: picture)!.cgContext
    // Measure from the top, as Finder does.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    draw()
    return picture
}
try NSBitmapImageRep.representationOfImageReps(in: pictures, using: .tiff, properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
