import SwiftUI

extension NSImage {
    /// The key of the app icon in one color: the ⌘ is cut out of its top, and its sides are paler.
    /// As a template it gets the color that suits the menu bar from macOS.
    static let menuBarIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            fill(outline, top, opacity: 0.55)
            fill(top, command, opacity: 1)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "QHold"
        return image
    }()
}

/// Leaves out what lies inside two shapes, or any even number of them.
private func fill(_ shapes: String..., opacity: Double) {
    let path = NSBezierPath()
    path.windingRule = .evenOdd
    for shape in shapes { path.append(NSBezierPath(cgPath: Path(shape)!.cgPath)) }
    NSColor.black.withAlphaComponent(opacity).setFill()
    path.fill()
}

// The shapes in points from the upper left corner, in the notation of SwiftUI's Path:
// m = move, l = line, c = curve, h = back to the start.

private let outline = """
    0 7.64 m 0 6.3 0.75 4.99 2.23 4.08 c 7.11 1.08 l 9.83 -0.6 13.98 -0.29 16.37 1.77 c 17.46 2.72 18 3.87 18 4.99 c \
    18 8.06 l 18 9.39 17.25 10.7 15.77 11.61 c 5.54 17.91 l 5.32 18.05 4.98 18.02 4.78 17.85 c 1.75 15.25 l 1.72 \
    15.22 1.69 15.17 1.69 15.13 c 1.68 14.09 l 1.68 14.01 1.64 13.93 1.56 13.86 c 0.51 12.93 0 11.81 0 10.7 c h
    """

private let top = """
    7.11 1.08 m 9.83 -0.6 13.98 -0.29 16.37 1.77 c 18.76 3.84 18.49 6.87 15.77 8.54 c 5.54 14.84 l 5.32 14.98 4.98 \
    14.96 4.78 14.79 c 1.78 12.2 l 1.73 12.16 1.71 12.1 1.72 12.04 c 1.98 11.28 l 2 11.2 1.98 11.13 1.9 11.07 c \
    -0.65 9.12 -0.63 6.07 1.94 4.28 c 2.03 4.21 2.13 4.15 2.23 4.08 c h
    """

private let command = """
    12.2 5.34 m 13.12 4.78 14.51 4.89 15.32 5.58 c 16.12 6.27 16.03 7.29 15.12 7.86 c 14.2 8.42 12.81 8.31 12 7.62 c \
    11.42 7.12 l 9.87 8.07 l 10.46 8.57 l 11.26 9.27 11.17 10.29 10.25 10.85 c 9.34 11.41 7.94 11.31 7.14 10.62 c \
    6.34 9.92 6.43 8.9 7.34 8.34 c 8 7.93 l 6.64 6.76 l 5.98 7.17 l 5.07 7.73 3.67 7.63 2.87 6.93 c 2.06 6.24 2.15 \
    5.22 3.07 4.66 c 3.98 4.09 5.38 4.2 6.18 4.89 c 6.76 5.39 l 8.31 4.44 l 7.73 3.94 l 6.92 3.25 7.01 2.23 7.93 \
    1.66 c 8.84 1.1 10.24 1.2 11.04 1.9 c 11.85 2.59 11.76 3.61 10.84 4.17 c 10.18 4.58 l 11.54 5.75 l 12.2 5.34 l h \
    7.64 6.15 m 9 7.32 l 10.55 6.37 l 9.19 5.19 l h 12.41 6.51 m 13 7.01 l 13.32 7.29 13.88 7.33 14.24 7.1 c 14.61 \
    6.88 14.65 6.47 14.32 6.19 c 14 5.91 13.44 5.87 13.08 6.1 c h 8.88 8.68 m 8.22 9.09 l 7.85 9.32 7.81 9.73 8.13 \
    10 c 8.46 10.28 9.01 10.32 9.38 10.1 c 9.75 9.87 9.78 9.46 9.46 9.19 c h 5.77 6.01 m 5.19 5.5 l 4.87 5.23 4.31 \
    5.18 3.94 5.41 c 3.57 5.64 3.54 6.04 3.86 6.32 c 4.18 6.6 4.74 6.64 5.11 6.41 c h 9.31 3.83 m 9.97 3.42 l 10.34 \
    3.19 10.37 2.79 10.05 2.51 c 9.73 2.23 9.17 2.19 8.8 2.42 c 8.44 2.64 8.4 3.05 8.72 3.33 c h
    """
