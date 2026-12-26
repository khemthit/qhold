import AppKit
import Testing
@testable import QHold

/// Draws the icon as the menu bar does, on a screen with two pixels per point.
@MainActor
@Suite("Menu bar icon")
struct MenuBarIconTests {
    @Test("macOS gives it the color that suits the menu bar, and VoiceOver reads the name of the app")
    func template() {
        #expect(NSImage.menuBarIcon.isTemplate)
        #expect(NSImage.menuBarIcon.accessibilityDescription == "QHold")
    }

    @Test("It is as large as the icons of other apps: 16 to 18 points of the menu bar's 24")
    func size() throws {
        let ink = try #require(inked(NSImage.menuBarIcon))
        #expect((16...18).contains(ink.width))
        #expect((16...18).contains(ink.height))
    }

    /// The part of the image that is not clear, in points.
    private func inked(_ image: NSImage) -> NSRect? {
        let scale = 2, width = Int(image.size.width) * scale, height = Int(image.size.height) * scale
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        bitmap.size = image.size  // The context takes its scale from this, so it has to come first.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        var ink = NSRect.null
        for y in 0..<height {
            for x in 0..<width where bitmap.colorAt(x: x, y: y)!.alphaComponent > 0.3 {
                ink = ink.union(NSRect(x: x, y: y, width: 1, height: 1))
            }
        }
        return ink.isNull ? nil : ink.applying(CGAffineTransform(scaleX: 1 / Double(scale), y: 1 / Double(scale)))
    }
}
