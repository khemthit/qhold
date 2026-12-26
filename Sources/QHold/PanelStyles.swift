import SwiftUI

/// What the panel looks like while ⌘Q is held. The order is that of the menu.
enum PanelStyle: String, CaseIterable, Sendable {
    case drop, merge, lyrics, fill, dial, shutter, card, lens, capsule, edge, water

    var title: String { rawValue.capitalized }
}

/// The panel: every picture of it follows from the model and from how far the hold is, 0 to 1.
struct HoldView: View {
    let model: HoldModel

    var body: some View {
        TimelineView(.animation(paused: model.hold == nil || model.releasedAt != nil)) { _ in
            let p = model.progress(at: ProcessInfo.processInfo.systemUptime)
            if #available(macOS 26, *) {
                // Liquid Glass casts a shadow of its own, 45 points far. The window has to have room for it.
                styled(p).padding(48)
            } else {
                Card(model: model, p: p)
            }
        }
    }

    @available(macOS 26, *)
    @ViewBuilder private func styled(_ p: Double) -> some View {
        switch model.style {
        case .drop: Drop(model: model, p: p)
        case .merge: Merge(model: model, p: p)
        case .lyrics: Lyrics(model: model, p: p)
        case .fill: Fill(model: model, p: p)
        case .dial: Dial(model: model, p: p)
        case .shutter: Shutter(model: model, p: p)
        case .card: Card(model: model, p: p).glassEffect(.cloudy(0.25), in: .rect(cornerRadius: 28))
        case .lens: Lens(model: model, p: p)
        case .capsule: CapsulePanel(model: model, p: p)
        case .edge: Edge(model: model, p: p)
        case .water: Water(model: model, p: p)
        }
    }
}

// MARK: Shared pieces

@available(macOS 26, *)
extension Glass {
    /// Glass with some of the window's own colour in it. The tint keeps the words readable: in dark mode, plain glass over
    /// a white window is too light for white text. Pieces less than about 90 points high need 0.5 or more.
    static func cloudy(_ amount: Double) -> Glass { .regular.tint(Color(nsColor: .windowBackgroundColor).opacity(amount)) }
}

/// White in dark mode and black in light mode, and the colour that is readable on top of it.
private let ink = Color(nsColor: .labelColor), paper = Color(nsColor: .windowBackgroundColor)

private struct AppIcon: View {
    let model: HoldModel, size: CGFloat
    var body: some View { if let icon = model.icon { Image(nsImage: icon).resizable().frame(width: size, height: size) } }
}

private struct Ring: View {
    let p: Double, width: CGFloat
    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: width)
            Circle().trim(from: 0, to: p).stroke(.primary, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }.padding(width / 2)
    }
}

/// The sentence "Hold to quit <App>": as wide as one line needs, at most `most`, then a second line.
private struct Hug: View {
    let model: HoldModel, align: TextAlignment
    var most: CGFloat = 230
    var body: some View {
        // verbatim: an app name is data, never formatting.
        Text(verbatim: model.title).font(.title3.weight(.medium)).lineLimit(2).multilineTextAlignment(align)
            .frame(width: min(most, width(of: model.title, 15, .medium)), alignment: align == .leading ? .leading : .center)
            .fixedSize(horizontal: false, vertical: true)
    }
}
/// How wide a line of text in the system font is.
private func width(of text: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
    (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width.rounded(.up) + 2
}
/// The sentence in a small glass of its own.
@available(macOS 26, *)
private struct Words: View {
    let model: HoldModel
    var body: some View { Hug(model: model, align: .center).padding(.horizontal, 17).padding(.vertical, 9).glassEffect(.cloudy(0.25), in: .rect(cornerRadius: 20)) }
}

// MARK: The styles


private func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * min(max(t, 0), 1) }

/// The plate that carries the sentence: one line or two.
@MainActor private func plate(for model: HoldModel) -> CGSize {
    let w = width(of: model.title, 15, .medium)
    return CGSize(width: max(min(w, 230) + 44, 168), height: w > 230 ? 62 : 42)
}

/// A plate and a drop that hangs from it, one outline. The neck gets thinner until it breaks; both ends then draw back.
struct DropShape: Shape {
    let plate: CGSize, progress: CGFloat
    private var p: CGFloat { progress }
    static let breaks: CGFloat = 0.94
    var r: CGFloat { mix(48, 54, p) }
    /// The drop's middle, below the plate's lower edge.
    var deep: CGFloat { mix(40, 108, p) }
    func path(in b: CGRect) -> Path {
        let top = b.minY + plate.height, x = b.midX, c = top + deep
        let body = Path(roundedRect: CGRect(x: x - plate.width / 2, y: b.minY, width: plate.width, height: plate.height), cornerRadius: 21, style: .continuous)
            .union(Path(ellipseIn: CGRect(x: x - r, y: c - r, width: 2 * r, height: 2 * r)))
        let q = (p - Self.breaks) / (1 - Self.breaks)
        if q >= 1 { return body }
        let n = mix(38, 1, p / Self.breaks)                      // half the neck
        let a = mix(mix(1.2, 0.6, p), 0.05, q)                    // where the neck leaves the circle, from its top
        let tx = r * sin(a), ty = c - r * cos(a), bend = ty - (tx - n) * tan(a)
        let m = top + (bend - top) * 0.7                         // the thinnest place
        let up = mix(m, top, q), low = mix(m, c - r, q), spread = (n + mix(14, 26, p)) * mix(1, 0.4, q)
        func half(_ s: CGFloat) -> Path {
            Path { d in
                d.move(to: CGPoint(x: x, y: top - 1)); d.addLine(to: CGPoint(x: x + s * spread, y: top - 1)); d.addLine(to: CGPoint(x: x + s * spread, y: top))
                d.addCurve(to: CGPoint(x: x + s * n, y: up), control1: CGPoint(x: x + s * mix(spread, n, 0.6), y: top), control2: CGPoint(x: x + s * n, y: mix(up, top, 0.6)))
                if q > 0 { d.addLine(to: CGPoint(x: x, y: up)); d.closeSubpath(); d.move(to: CGPoint(x: x, y: low)) }
                d.addLine(to: CGPoint(x: x + s * n, y: low))
                d.addCurve(to: CGPoint(x: x + s * tx, y: ty), control1: CGPoint(x: x + s * n, y: mix(low, bend, 0.7)), control2: CGPoint(x: x + s * mix(tx, n, 0.6), y: mix(ty, bend, 0.6)))
                d.addLine(to: CGPoint(x: x, y: c)); d.closeSubpath()
            }
        }
        return body.union(half(1)).union(half(-1))
    }
}
/// The app hangs from the words like a drop from a tap.
@available(macOS 26, *)
struct Drop: View {
    let model: HoldModel, p: Double
    var body: some View {
        let s = plate(for: model), shape = DropShape(plate: s, progress: p), icon: CGFloat = 68
        ZStack(alignment: .top) {
            Hug(model: model, align: .center).frame(height: s.height)
            AppIcon(model: model, size: icon).offset(y: s.height + shape.deep - icon / 2)
        }
        .frame(width: s.width, height: s.height + 108 + 54, alignment: .top)
        .glassEffect(.cloudy(0.25), in: shape)
    }
}

/// Three round pieces that move together, and the plate with the sentence below them, one glass. Between two circles
/// stands a neck of the half height `neck`, rounded by two circles that touch both: at its full height the three are one bar.
struct MergeShape: Shape {
    let plate: CGSize, r: CGFloat, pitch: CGFloat, neck: CGFloat
    func path(in b: CGRect) -> Path {
        let y = b.minY + r, x = b.midX, h = min(neck, r)
        var path = Path(roundedRect: CGRect(x: x - plate.width / 2, y: b.maxY - plate.height, width: plate.width, height: plate.height), cornerRadius: 21, style: .continuous)
        if h > r - 0.05 { path.addPath(Path(roundedRect: CGRect(x: x - pitch - r, y: y - r, width: 2 * (pitch + r), height: 2 * r), cornerRadius: r, style: .circular)); return path }
        for i in -1...1 { path = path.union(Path(ellipseIn: CGRect(x: x + CGFloat(i) * pitch - r, y: y - r, width: 2 * r, height: 2 * r))) }
        guard h > 0 else { return path }
        let dx = pitch / 2, f = (dx * dx + h * h - r * r) / (2 * (r - h)), k = r / (r + f), a = atan2(h + f, dx)
        for m in [x - dx, x + dx] {
            path = path.union(Path { d in
                d.move(to: CGPoint(x: m - dx + k * dx, y: y - k * (h + f)))
                d.addArc(center: CGPoint(x: m, y: y - h - f), radius: f, startAngle: .radians(.pi - a), endAngle: .radians(a), clockwise: true)
                d.addLine(to: CGPoint(x: m + dx - k * dx, y: y + k * (h + f)))
                d.addArc(center: CGPoint(x: m, y: y + h + f), radius: f, startAngle: .radians(-a), endAngle: .radians(a - .pi), clockwise: true)
                d.closeSubpath()
            })
        }
        return path
    }
}
/// The two keys close in on the app.
@available(macOS 26, *)
struct Merge: View {
    let model: HoldModel, p: Double
    var body: some View {
        let s = plate(for: model), r: CGFloat = 42, pitch = mix(118, 72, p)
        ZStack(alignment: .top) {
            AppIcon(model: model, size: 64).frame(height: 2 * r)
            Image(systemName: "command").font(.system(size: 32, weight: .medium)).frame(height: 2 * r).offset(x: -pitch)
            Text(verbatim: "Q").font(.system(size: 36, weight: .medium)).frame(height: 2 * r).offset(x: pitch)
            Hug(model: model, align: .center).frame(height: s.height).offset(y: 2 * r + 10)
        }
        .frame(width: max(s.width, 2 * (118 + r)), height: 2 * r + 10 + s.height, alignment: .top)
        .glassEffect(.cloudy(0.25), in: MergeShape(plate: s, r: r, pitch: pitch, neck: mix(0, r, (p - 0.5) / 0.5)))
    }
}


/// The light that runs through the letters: line after line, in the direction in which each line is read.
@available(macOS 26, *)
struct Sung: TextRenderer {
    let p: Double, dim: Double
    var edge = 44.0
    var displayPadding: EdgeInsets { EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        // How far the light has come, measured from the start of the line that is being drawn.
        var front = p * (layout.reduce(0) { $0 + $1.typographicBounds.width } + edge)
        for line in layout {
            let box = line.typographicBounds.rect, back = line.first?.layoutDirection == .rightToLeft
            func at(_ way: Double) -> CGPoint { CGPoint(x: back ? box.maxX - way : box.minX + way, y: 0) }
            let light = GraphicsContext.Shading.linearGradient(Gradient(colors: [.black, .clear]), startPoint: at(front - edge), endPoint: at(front))
            var weak = context; weak.opacity = dim; weak.draw(line)
            context.drawLayer { layer in
                layer.clipToLayer { $0.fill(Path(box.insetBy(dx: -12, dy: -12)), with: light) }
                layer.draw(line)
            }
            front -= box.width
        }
    }
}

@available(macOS 26, *)
struct Lyrics: View {
    @Environment(\.colorScheme) private var scheme
    let model: HoldModel, p: Double
    var body: some View {
        let name = fitted
        HStack(spacing: 18) {
            AppIcon(model: model, size: 88)
            Text(text(name.size)).lineLimit(3).textRenderer(Sung(p: p, dim: scheme == .dark ? 0.5 : 0.62))
                .frame(width: name.width, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ink).padding(22).glassEffect(.cloudy(0.6), in: .rect(cornerRadius: 34))
    }
    func text(_ size: CGFloat) -> AttributedString {
        var hold = AttributedString("Hold to quit\n"), name = AttributedString(model.name)
        hold.font = .system(size: 24, weight: .bold); name.font = .system(size: size, weight: .heavy)
        return hold + name
    }
    /// The largest letters that need no more than two lines for the name, and the width of these lines.
    var fitted: (size: CGFloat, width: CGFloat) {
        var size: CGFloat = 36
        while true {
            let font = NSFont.systemFont(ofSize: size, weight: .heavy)
            let box = (model.name as NSString).boundingRect(with: CGSize(width: size > 30 ? 210 : 270, height: 999), options: .usesLineFragmentOrigin, attributes: [.font: font])
            if box.height < font.boundingRectForFont.height * 2.4 && (size <= 30 || box.height < size * 1.6) || size <= 20 { return (size, max(width(of: "Hold to quit", 24, .bold), box.width.rounded(.up) + 2)) }
            size -= 2
        }
    }
}


/// The sentence on two lines: "Hold to quit" small, the name large, on at most two lines of its own.
struct Sentence: View {
    let model: HoldModel, align: HorizontalAlignment
    var most: CGFloat = 270
    var body: some View {
        VStack(alignment: align, spacing: 1) {
            Text(verbatim: "Hold to quit").font(.system(size: 13, weight: .medium))
            Text(verbatim: model.name).font(.system(size: 20, weight: .semibold)).lineLimit(2)
                .multilineTextAlignment(align == .leading ? .leading : .center)
                .frame(width: min(most, max(width(of: model.name, 20, .semibold), width(of: "Hold to quit", 13, .medium))), alignment: align == .leading ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The hold-to-confirm button: ink runs through it, and what it has passed turns to the opposite colour.
@available(macOS 26, *)
struct Fill: View {
    let model: HoldModel, p: Double
    let pill = Capsule(style: .circular)
    var body: some View {
        content(ink)
            .overlay {
                GeometryReader { g in
                    ZStack { pill.fill(ink); content(paper) }.mask(pill.offset(x: g.size.width * (p - 1)))
                }
            }
            .clipShape(pill).padding(5)
            .glassEffect(.cloudy(0.6), in: pill)
    }
    func content(_ colour: Color) -> some View {
        HStack(spacing: 10) {
            AppIcon(model: model, size: 64).shadow(color: colour.opacity(0.4), radius: 0.7)
            Sentence(model: model, align: .leading)
        }
        .foregroundStyle(colour).padding(.leading, 12).padding(.trailing, 30).frame(height: 80)
    }
}


/// A timer: a bezel of 120 ticks around the app's icon; they light up one after the other, clockwise from the top.
@available(macOS 26, *)
struct Dial: View {
    let model: HoldModel, p: Double
    static let side: CGFloat = 160, shape = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
    /// Foot (on the outer line) and inward direction of every tick, at equal distances along the edge. The first stands at the top middle.
    static let ticks: [(foot: CGPoint, into: CGVector)] = {
        let line = shape.inset(by: 9).path(in: CGRect(x: 0, y: 0, width: side, height: side)), n = 120
        func at(_ t: Double) -> CGPoint { let f = t - t.rounded(.down); return line.trimmedPath(from: 0, to: f == 0 ? 1 : f).currentPoint ?? .zero }
        let start = (0..<2000).map { Double($0) / 2000 }.min { hypot(at($0).x - side / 2, at($0).y) < hypot(at($1).x - side / 2, at($1).y) } ?? 0
        return (0..<n).map { i in
            let t = start + Double(i) / Double(n), a = at(t - 0.0005), b = at(t + 0.0005), l = hypot(b.x - a.x, b.y - a.y)
            return (at(t), CGVector(dx: (a.y - b.y) / l, dy: (b.x - a.x) / l))
        }
    }()
    var body: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: 8) {
                ZStack {
                    Canvas { c, _ in
                        for (i, t) in Self.ticks.enumerated() {
                            let lit = min(max(p * 120 - Double(i), 0), 1), long = i % 10 == 0 ? 11.0 : i % 5 == 0 ? 8.5 : 6
                            let tick = Path { $0.move(to: t.foot); $0.addLine(to: CGPoint(x: t.foot.x + t.into.dx * long, y: t.foot.y + t.into.dy * long)) }
                            c.stroke(tick, with: .color(ink.opacity(0.17 + 0.83 * lit)), lineWidth: 2)
                        }
                    }
                    AppIcon(model: model, size: 122)
                }.frame(width: Self.side, height: Self.side).glassEffect(.cloudy(0.25), in: Self.shape)
                Words(model: model)
            }
        }
    }
}

/// A camera's iris: seven blades, each turning about its pivot on the rim, close over the app's icon.
@available(macOS 26, *)
struct Shutter: View {
    let model: HoldModel, p: Double
    let n = 7, r: CGFloat = 74
    /// The part of blade k that is not under its neighbour. Its edge is an arc of radius r that always runs through the pivot;
    /// the centre of that arc is r * p away from the middle, so at p = 1 all edges meet there.
    func blade(_ k: Int, edgeOnly: Bool = false) -> Path {
        let o = CGPoint(x: r, y: r), step = 2 * Double.pi / Double(n), d = r * p
        func on(_ a: Double, _ l: Double) -> CGPoint { CGPoint(x: o.x + l * cos(a), y: o.y + l * sin(a)) }
        func pivot(_ k: Int) -> Double { step * Double(k) - .pi / 2 }
        func centre(_ k: Int) -> CGPoint { on(pivot(k) + acos(p / 2), d) }
        func corner(_ k: Int) -> CGPoint { on(pivot(k) + acos(p / 2) + .pi + step / 2, sqrt(r * r - pow(d * sin(step / 2), 2)) - d * cos(step / 2)) }
        func arc(_ path: inout Path, _ k: Int, from a: CGPoint, to b: CGPoint, _ way: Double) {
            let c = centre(k), s = atan2(a.y - c.y, a.x - c.x); var e = (atan2(b.y - c.y, b.x - c.x) - s) * way
            while e < 0 { e += 2 * .pi }
            path.addRelativeArc(center: c, radius: r, startAngle: .radians(s), delta: .radians(e * way))
        }
        return Path { b in
            arc(&b, k, from: corner(edgeOnly ? k : k - 1), to: on(pivot(k), r), 1)
            if edgeOnly { return }
            b.addRelativeArc(center: o, radius: r, startAngle: .radians(pivot(k)), delta: .radians(-step))
            arc(&b, k - 1, from: on(pivot(k - 1), r), to: corner(k - 1), -1)
            b.closeSubpath()
        }
    }
    var body: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: 8) {
                ZStack {
                    AppIcon(model: model, size: 112)
                    Canvas { c, _ in
                        for k in 0..<n {
                            c.fill(blade(k), with: .color(paper))
                            c.fill(blade(k), with: .color(ink.opacity(0.85 + 0.12 * cos(2 * .pi * Double(k) / Double(n)))))
                        }
                        for k in 0..<n { c.stroke(blade(k), with: .color(paper), lineWidth: 1) }
                    }.frame(width: 2 * r, height: 2 * r)
                }.frame(width: 164, height: 164).glassEffect(.cloudy(0.25), in: .circle)
                Words(model: model)
            }
        }
    }
}

/// A ring around the app's icon on one large plate. The only style without Liquid Glass of its own, for older systems too.
struct Card: View {
    let model: HoldModel, p: Double
    var body: some View {
        VStack(spacing: 18) {
            ZStack { Ring(p: p, width: 7); AppIcon(model: model, size: 72) }.frame(width: 127, height: 127)
            Hug(model: model, align: .center, most: 244)
        }
        .padding(28).frame(width: 300)
    }
}

/// A round glass with the ring on its edge.
@available(macOS 26, *)
struct Lens: View {
    let model: HoldModel, p: Double
    var body: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: 8) {
                ZStack { Ring(p: p, width: 7).padding(8); AppIcon(model: model, size: 92) }
                    .frame(width: 164, height: 164).glassEffect(.cloudy(0.25), in: .circle)
                Words(model: model)
            }
        }
    }
}

/// One low piece: the ring at the left, the words beside it.
@available(macOS 26, *)
struct CapsulePanel: View {
    let model: HoldModel, p: Double
    var body: some View {
        HStack(spacing: 14) {
            ZStack { Ring(p: p, width: 5); AppIcon(model: model, size: 36) }.frame(width: 58, height: 58)
            Hug(model: model, align: .leading)
        }
        .padding(.leading, 9).padding(.trailing, 28).frame(height: 76).fixedSize()
        .glassEffect(.cloudy(0.5), in: .capsule)
    }
}

/// A rounded rectangle that starts in the middle of its top edge, clockwise.
private struct Rim: Shape {
    let radius: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: radius)
        p.closeSubpath()
        return p
    }
}

/// The edge of the glass is the ring.
@available(macOS 26, *)
struct Edge: View {
    let model: HoldModel, p: Double
    var body: some View {
        VStack(spacing: 12) {
            AppIcon(model: model, size: 104)
            Hug(model: model, align: .center)
        }
        .padding(.vertical, 28).padding(.horizontal, 22).frame(minWidth: 252)
        .overlay {
            ZStack {
                Rim(radius: 37).stroke(.quaternary, lineWidth: 6)
                Rim(radius: 37).trim(from: 0, to: p).stroke(.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }.padding(8)
        }
        .glassEffect(.cloudy(0.25), in: .rect(cornerRadius: 45))
    }
}

/// The surface of the water.
private struct Wave: Shape {
    let level: Double, phase: Double
    func path(in r: CGRect) -> Path {
        var p = Path(); let y = r.maxY - r.height * level, a = 4 * max(0, min(1, level * 8, (1 - level) * 8))
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        for x in stride(from: r.minX, through: r.maxX, by: 2) { p.addLine(to: CGPoint(x: x, y: y + a * sin((x / r.width * 2 + phase) * .pi * 2 * 0.75))) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
        return p
    }
}

/// The round glass fills up like a glass of water.
@available(macOS 26, *)
struct Water: View {
    let model: HoldModel, p: Double
    var body: some View {
        GlassEffectContainer(spacing: 0) {
            VStack(spacing: 8) {
                ZStack {
                    Wave(level: p + 0.012, phase: p * 2 + 0.55).fill(ink.opacity(0.375))
                    Wave(level: p, phase: p * 2).fill(ink.opacity(0.75))
                    AppIcon(model: model, size: 92)
                }
                .frame(width: 164, height: 164).clipShape(.circle).glassEffect(.cloudy(0.25), in: .circle)
                Words(model: model)
            }
        }
    }
}
