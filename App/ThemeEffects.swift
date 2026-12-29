import SwiftUI
import DashCore

/// Hasard fixe, entre 0 et 1.
func themeSeed(_ i: Double) -> Double {
    let v = sin(i * 127.1 + 3.7) * 43758.5453
    return v - floor(v)
}

/// Effets du thème, à mélanger à la vue : le texte reste lisible.
struct ThemeEffects: View {
    @Environment(\.look) private var look
    let options: ThemeOptions
    let time: Double
    let isCalm: Bool

    private static let bleed: CGFloat = 40
    private var w: CGFloat { Look.size.width }
    private var h: CGFloat { Look.size.height }

    var body: some View {
        let u = look.u
        Canvas { context, _ in
            context.scaleBy(x: u, y: u)
            context.translateBy(x: Self.bleed, y: Self.bleed)
            context.opacity = options.opacity * (isCalm ? 0.5 : 1)
            switch options.effects {
            case .none, .custom: break
            case .storm: storm(context)
            case .elements: elements(context)
            case .guardians: guardians(context)
            case .ink: ink(context)
            }
        }
        .padding(-Self.bleed * u)
    }

    private func tint(_ night: UInt32, _ day: UInt32) -> Color { Color(hex: look.dark ? night : day) }

    /// Avance de 0 à 1 puis recommence, à son propre rythme.
    private func cycle(_ n: Double, _ speed: Double) -> Double {
        (time * speed * (0.6 + 0.8 * themeSeed(n)) * (isCalm ? 0.5 : 1) + themeSeed(n + 40)).truncatingRemainder(dividingBy: 1)
    }

    // MARK: - Orage

    private func storm(_ context: GraphicsContext) {
        let rain = tint(0x7C8CFF, 0x4A55C8)
        SkyPaint.rain(context, count: 46, slant: 0.12, time: time * (isCalm ? 0.5 : 1), color: rain)
        if !isCalm { SkyPaint.bolt(context, time: time, color: tint(0x9FF3FF, 0x0C7C96), halo: rain) }
    }

    // MARK: - Petits éléments

    private func elements(_ context: GraphicsContext) {
        for i in 0..<42 {
            let n = Double(i), part = cycle(n, 0.09), fade = sin(part * .pi), x = w * themeSeed(n + 21) + 22 * sin(time * 0.8 + n)
            var one = context
            one.opacity *= fade
            switch i % 3 {
            case 0: // braises, vers le haut
                let r = 2 + 3 * themeSeed(n), y = h - part * h * 0.8
                one.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(tint(0xFF6A8B, 0xC22F55)))
            case 1: // bulles
                let r = 4 + 8 * themeSeed(n), y = h - part * h
                one.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(tint(0x58C7E8, 0x1B7C9C)), lineWidth: 1.6)
            default: // feuilles, vers le bas
                one.translateBy(x: x, y: part * h)
                one.rotate(by: .radians(sin(time + n) * 1.2))
                one.fill(Actor.leaf(12), with: .color(tint(0x9AD468, 0x4C8A1C)))
            }
        }
    }

    // MARK: - Grands gardiens

    private func guardians(_ context: GraphicsContext) {
        let third = w / 3
        // Trois sols qui se rejoignent, sous les infos.
        let floors: [(ClosedRange<CGFloat>, Color)] = [(-200...third + 90, tint(0xF0622A, 0xB23C0A)), (third - 90...2 * third + 90, tint(0x3F8FD8, 0x1F63A3)), (2 * third - 90...w + 200, tint(0x58A85A, 0x2F7431))]
        for (k, floor) in floors.enumerated() {
            let from = floor.0.lowerBound, to = floor.0.upperBound
            for (lift, opacity) in [(CGFloat(12), 0.3), (0, 0.6)] {
                let path = Path { path in
                    path.move(to: CGPoint(x: from, y: h + 40))
                    for x in stride(from: from, through: to, by: 8) {
                        let ramp = max(0, min(1, (x - from) / 160, (to - x) / 160)), edge = ramp * ramp * (3 - 2 * ramp), y: CGFloat
                        switch k {
                        case 0: y = 26 + 7 * sin(x / 34 + time * 0.7)
                        case 1: y = 28 + 9 * sin(x / 40 - time * 1.5)
                        default: y = 22 + 12 * abs(sin(x / 9 + 0.35 * sin(time + x / 60)))
                        }
                        path.addLine(to: CGPoint(x: x, y: h + 40 - (30 + y + lift) * edge))
                    }
                    path.addLine(to: CGPoint(x: to, y: h + 40))
                }
                var layer = context
                layer.opacity *= opacity
                layer.fill(path, with: .linearGradient(Gradient(colors: [floor.1, floor.1.opacity(0.25)]), startPoint: CGPoint(x: 0, y: h - 40), endPoint: CGPoint(x: 0, y: h + 20)))
            }
        }
        for i in 0..<30 {
            let n = Double(i), part = cycle(n, 0.1), k = i % 3, x = third * (Double(k) + themeSeed(n + 21)), r = 2 + 3 * themeSeed(n)
            var one = context
            one.opacity *= sin(part * .pi) * 0.9
            one.fill(Path(ellipseIn: CGRect(x: x + 14 * sin(time + n) - r, y: h - part * 200 - r, width: 2 * r, height: 2 * r)), with: .color(floors[k].1))
        }
    }

    // MARK: - Encre et or

    private func ink(_ context: GraphicsContext) {
        let ink = tint(0x5C6FA8, 0x2B3763)
        for k in 0..<3 {
            let n = Double(k), life = (time * (isCalm ? 0.03 : 0.06) + n / 3), slot = floor(life), part = life - slot
            let y = h * (0.12 + 0.76 * themeSeed(slot * 3 + n)), lean = 120 * (themeSeed(slot + n * 9) - 0.5)
            let from = w * 0.9 * themeSeed(slot + n * 5) - 60, length = 320 + 260 * themeSeed(slot + n)
            let drawn = min(1, part * 2.4), eased = 1 - pow(1 - drawn, 3)
            var layer = context
            layer.opacity *= 0.5 * min(1, (1 - part) / 0.4)
            // Le trait s'épaissit au milieu et se casse un peu à la fin, comme un pinceau sec.
            for strand in 0..<7 {
                let s = Double(strand) - 3, end = eased * (1 - 0.05 * themeSeed(s + slot + 30))
                let path = Path { path in
                    for i in 0...40 {
                        let p = Double(i) / 40 * end, wide = sin(p * .pi * 0.9 + 0.2)
                        let point = CGPoint(x: from + length * p, y: y + lean * p * p + 26 * sin(p * 4 + n) + s * 3.6 * wide)
                        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }
                layer.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 4.2 - 0.5 * abs(s), lineCap: .round, lineJoin: .round))
            }
        }
        for i in 0..<34 {
            let n = Double(i), part = cycle(n, 0.07), turn = time * (0.8 + themeSeed(n)) + n, r = 3 + 5 * themeSeed(n + 2)
            var flake = context
            flake.opacity *= sin(part * .pi)
            flake.translateBy(x: w * themeSeed(n + 21) + 30 * sin(time * 0.5 + n), y: -10 + part * (h + 20))
            flake.rotate(by: .radians(turn * 0.6))
            flake.scaleBy(x: 1, y: max(0.12, abs(cos(turn))))
            // Une feuille d'or déchirée : un carré aux coins irréguliers.
            flake.fill(Path { $0.addLines([CGPoint(x: -r, y: -r * 0.8), CGPoint(x: r * 0.7, y: -r), CGPoint(x: r, y: r * 0.6), CGPoint(x: -r * 0.5, y: r)]); $0.closeSubpath() },
                       with: .color(tint(0xE8BE5A, 0x9A6F0E)))
        }
    }
}
