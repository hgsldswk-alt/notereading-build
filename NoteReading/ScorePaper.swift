import SwiftUI

struct ScorePaper: View {
    var clef: Clef
    var notes: [Note]
    var colors: [Color] = []
    var highlight: Color?
    var stems = true
    var labels: ReadingLabels?
    var body: some View {
        Canvas { context, size in
            let positions = notes.map { clef.position(of: $0) }
            let top = max(8, positions.max() ?? 8)
            let bottom = min(0, positions.min() ?? 0)
            let above = CGFloat(top - 4) * 0.5
            let below = CGFloat(4 - bottom) * 0.5
            let room = size.height - (labels == nil ? 0 : 24)
            if room <= 8 || size.width <= 0 { return }
            let g = min(size.width / 15.4, room / (2 * max(3.65, above + 0.95, below + 0.95)))
            let cy = room / 2
            let left = size.width * 0.045
            let right = size.width - left
            let stroke = max(1, g * 0.087)
            var staff = Path()
            for index in -2...2 {
                let y = cy + CGFloat(index) * g
                staff.move(to: CGPoint(x: left, y: y))
                staff.addLine(to: CGPoint(x: right, y: y))
            }
            context.stroke(staff, with: .color(NR.ink), lineWidth: stroke)
            var key = context
            key.translateBy(x: left + 1.42 * g, y: cy + (clef == .bass ? -g : g))
            key.scaleBy(x: g, y: g)
            Self.drawClef(in: &key, bass: clef == .bass)
            let start = left + 3.25 * g
            let usable = right - start
            for (index, note) in notes.enumerated() {
                let pos = positions[index]
                let x = start + (CGFloat(index) + 0.5) * usable / CGFloat(max(1, notes.count))
                let y = cy + CGFloat(4 - pos) * g / 2
                let color = index < colors.count ? colors[index] : NR.ink
                if index == notes.count - 1, let highlight {
                    context.fill(Path(ellipseIn: CGRect(x: x - g * 1.25, y: y - g * 1.25,
                                                        width: g * 2.5, height: g * 2.5)), with: .color(highlight))
                }
                for line in Clef.ledgerLines(for: pos) {
                    let ly = cy + CGFloat(4 - line) * g / 2
                    var ledger = Path()
                    ledger.move(to: CGPoint(x: x - g, y: ly))
                    ledger.addLine(to: CGPoint(x: x + g, y: ly))
                    context.stroke(ledger, with: .color(NR.ink), lineWidth: stroke)
                }
                var head = context
                head.translateBy(x: x, y: y)
                head.rotate(by: .degrees(-23))
                let rect = CGRect(x: -g * 0.64, y: -g * 0.465, width: g * 1.28, height: g * 0.93)
                head.fill(Path(ellipseIn: rect), with: .color(color))
                if stems && (notes.count == 1 || highlight == nil || index > 0) {
                    let direction: CGFloat = pos < 4 ? 1 : -1
                    let sx = x + 0.55 * g * direction
                    var stem = Path()
                    stem.move(to: CGPoint(x: sx, y: y - 0.12 * g * direction))
                    stem.addLine(to: CGPoint(x: sx, y: y - 3.36 * g * direction))
                    context.stroke(stem, with: .color(color), lineWidth: max(1.2, 0.12 * g))
                }
                if note.accidental != .natural {
                    let sign = note.accidental == .flat ? "♭" : "♯"
                    let glyph = Text(verbatim: sign).font(.system(size: g * 1.84, weight: .semibold)).foregroundColor(color)
                    context.draw(glyph, at: CGPoint(x: x - 1.2 * g, y: y))
                }
                if let labels {
                    let glyph = Text(verbatim: note.name(labels)).font(.system(size: 13, weight: .bold)).foregroundColor(color)
                    context.draw(glyph, at: CGPoint(x: x, y: room + 11))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NR.text(clef == .bass ? "Bass clef" : "Treble clef"))
        .accessibilityValue(notes.map { String(clef.position(of: $0)) }.joined(separator: ", "))
    }

    private static func drawClef(in ctx: inout GraphicsContext, bass: Bool) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        }
        var path = Path()
        if bass {
            path.move(to: p(-1, 0.02))
            path.addCurve(to: p(0.82, -0.1), control1: p(-0.98, -1.44), control2: p(0.78, -1.39))
            path.addCurve(to: p(-1.11, 2.48), control1: p(0.9, 1.08), control2: p(-0.27, 2.14))
            path.addCurve(to: p(0.23, -0.16), control1: p(-0.42, 1.86), control2: p(0.37, 1.01))
            path.addCurve(to: p(-0.94, 0.13), control1: p(0.19, -1.22), control2: p(-0.87, -1.08))
            ctx.fill(path, with: .color(NR.blue))
            ctx.fill(dot(-0.72, 0, 0.35), with: .color(NR.blue))
            ctx.fill(dot(1.15, -0.49, 0.15), with: .color(NR.blue))
            ctx.fill(dot(1.15, 0.49, 0.15), with: .color(NR.blue))
        } else {
            path.move(to: p(-0.4, 0.58))
            path.addCurve(to: p(0.97, 0.07), control1: p(-1.16, -0.31), control2: p(0.67, -1.39))
            path.addCurve(to: p(-1.17, 0.08), control1: p(1.21, 1.5), control2: p(-0.99, 1.56))
            path.addCurve(to: p(0.35, -3.84), control1: p(-1.49, -1.63), control2: p(0.72, -2.11))
            path.addCurve(to: p(-0.28, -2.49), control1: p(0.22, -4.8), control2: p(-0.69, -3.9))
            path.addLine(to: p(0.48, 1.84))
            path.addCurve(to: p(-0.48, 2.04), control1: p(0.68, 2.89), control2: p(-0.55, 2.73))
            ctx.stroke(path, with: .color(NR.blue), style: StrokeStyle(lineWidth: 0.19, lineCap: .round))
            ctx.fill(dot(-0.39, 1.96, 0.26), with: .color(NR.blue))
            var curl = Path()
            curl.move(to: p(-1.17, 0.08))
            curl.addCurve(to: p(0.35, -3.84), control1: p(-1.87, -1.71), control2: p(0.69, -2.44))
            curl.addCurve(to: p(-1.17, 0.08), control1: p(1.01, -1.72), control2: p(-1.32, -1.47))
            ctx.fill(curl, with: .color(NR.blue))
        }
    }
}

struct RaisedButton: ButtonStyle {
    var color = NR.gold
    var text = NR.ink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.68)
            .foregroundStyle(text)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: 55)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(color)
                    .shadow(color: NR.ink.opacity(0.22), radius: 0, y: configuration.isPressed ? 1 : 4)
            }
            .offset(y: configuration.isPressed ? 3 : 0)
    }
}

struct RoundButton: View {
    let icon: String
    let title: String
    var dark = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(dark ? Color.white : NR.blue)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(dark ? 0.16 : 1), in: Circle())
        }
        .accessibilityLabel(NR.text(title))
    }
}

extension View {
    func paperCard(_ color: Color = .white, spacing: CGFloat = 16) -> some View {
        padding(spacing)
            .frame(maxWidth: .infinity)
            .background(color, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: NR.ink.opacity(0.08), radius: 8, y: 4)
    }
}
