import SwiftUI
import DashCore

/// Dessine un personnage dans un carré de 100 × 100 centré sur 0. `act` : avancée de sa petite animation.
struct Actor {
    let c: GraphicsContext
    let t: Double
    let act: Double?

    /// 0 au repos, 1 au milieu de l'animation.
    private var peak: Double { act.map { sin($0 * .pi) } ?? 0 }
    /// Deux petits bonds.
    private var hop: Double { act.map { abs(sin($0 * .pi * 2)) } ?? 0 }
    private var breath: Double { sin(t * 2) }

    func draw(_ character: ThemeCharacter) {
        switch character {
        case .firefly: firefly()
        case .ember: ember()
        case .drop: drop()
        case .moss: moss()
        case .golem: golem()
        case .whale: whale()
        case .tree: tree()
        case .crane: crane()
        case .brush: brush()
        }
    }

    // MARK: - Outils

    private func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
    }
    private func fill(_ path: Path, _ hex: UInt32, _ opacity: Double = 1, in context: GraphicsContext? = nil) {
        (context ?? c).fill(path, with: .color(Color(hex: hex).opacity(opacity)))
    }
    private func shade(_ path: Path, _ top: UInt32, _ bottom: UInt32, _ from: CGFloat, _ to: CGFloat, in context: GraphicsContext? = nil) {
        (context ?? c).fill(path, with: .linearGradient(Gradient(colors: [Color(hex: top), Color(hex: bottom)]),
                                                        startPoint: CGPoint(x: 0, y: from), endPoint: CGPoint(x: 0, y: to)))
    }
    private func line(_ points: [CGPoint], _ hex: UInt32, _ width: CGFloat, _ opacity: Double = 1, in context: GraphicsContext? = nil) {
        (context ?? c).stroke(Path { $0.addLines(points) }, with: .color(Color(hex: hex).opacity(opacity)),
                              style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
    private func glow(_ path: Path, _ hex: UInt32, _ blur: CGFloat, _ opacity: Double, in context: GraphicsContext? = nil) {
        var soft = context ?? c
        soft.addFilter(.blur(radius: blur))
        soft.fill(path, with: .color(Color(hex: hex).opacity(opacity)))
    }
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    static func leaf(_ size: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: -size, y: 0))
            path.addQuadCurve(to: CGPoint(x: size, y: 0), control: CGPoint(x: 0, y: -size * 0.95))
            path.addQuadCurve(to: CGPoint(x: -size, y: 0), control: CGPoint(x: 0, y: size * 0.95))
        }
    }

    /// Yeux ronds qui clignent et regardent parfois de côté.
    private func eyes(_ x: CGFloat, _ y: CGFloat, gap: CGFloat, size: CGFloat, _ hex: UInt32, in context: GraphicsContext) {
        let blinks = (t * 0.31).truncatingRemainder(dividingBy: 1) < 0.045, side = 1.6 * sin(t * 0.5) * (act == nil ? 1 : 0)
        for s in [-1.0, 1.0] {
            let ex = x + s * gap + side
            if blinks {
                line([p(ex - size, y), p(ex + size, y)], hex, 2, in: context)
            } else {
                fill(oval(ex, y, size, size * 1.25), hex, in: context)
                fill(oval(ex + size * 0.3, y - size * 0.45, size * 0.36, size * 0.36), 0xFFFFFF, in: context)
            }
        }
    }

    /// Sourire, qui s'ouvre pendant l'animation.
    private func smile(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ hex: UInt32, in context: GraphicsContext) {
        let open = size * (0.5 + 1.1 * peak)
        let mouth = Path { path in
            path.move(to: p(x - size, y)); path.addQuadCurve(to: p(x + size, y), control: p(x, y + open * 1.6))
            if peak > 0.25 { path.closeSubpath() }
        }
        if peak > 0.25 { fill(mouth, hex, in: context) } else {
            context.stroke(mouth, with: .color(Color(hex: hex)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    // MARK: - Orage

    private func firefly() {
        var b = c
        b.translateBy(x: 3 * sin(t * 1.1), y: 3 * breath - 9 * peak)
        for s in [-1.0, 1.0] {
            var wing = b
            wing.translateBy(x: s * 14, y: -4)
            wing.rotate(by: .radians(s * (-0.5 + 0.28 * sin(t * 16))))
            fill(oval(s * 17, -4, 18, 9), 0xBFD4FF, 0.55, in: wing)
        }
        // Lanterne sous le corps.
        let light = 0.55 + 0.2 * breath + 0.4 * peak
        glow(oval(0, 25, 17, 15), 0x4FE3F2, 8, light, in: b)
        shade(oval(0, 23, 12, 13), 0xB8FBFF, 0x35C4DA, 10, 36, in: b)
        shade(oval(0, 0, 23, 21), 0x7A62D9, 0x46349C, -21, 21, in: b)
        line([p(-17, 11), p(0, 16), p(17, 11)], 0x2F2270, 3, in: b)
        let left = p(-17, -37 + 2 * sin(t * 3)), right = p(17, -37 + 2 * cos(t * 3))
        for (root, tip) in [(p(-8, -18), left), (p(8, -18), right)] {
            b.stroke(Path { $0.move(to: root); $0.addQuadCurve(to: tip, control: p(root.x * 1.1, -34)) }, with: .color(Color(hex: 0x5B47B5)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            glow(oval(tip.x, tip.y, 6, 6), 0x4FE3F2, 4, 0.5 + 0.5 * peak, in: b)
            fill(oval(tip.x, tip.y, 4, 4), 0xB8FBFF, in: b)
        }
        eyes(0, -3, gap: 9, size: 4.4, 0xF4F0FF, in: b)
        for s in [-1.0, 1.0] { fill(oval(s * 9, -2.5, 2.3, 3), 0x1C1445, in: b) }
        smile(0, 6, 4, 0x1C1445, in: b)
        guard let act else { return }
        // Un arc électrique saute d'une antenne à l'autre.
        let step = floor(act * 14)
        let arc = (0...8).map { i -> CGPoint in
            let f = Double(i) / 8, bend = -14 * sin(f * .pi)
            let jump = i == 0 || i == 8 ? 0 : 8 * (themeSeed(step * 9 + Double(i)) - 0.5)
            return p(left.x + (right.x - left.x) * f, left.y + (right.y - left.y) * f + bend + jump)
        }
        var halo = b
        halo.addFilter(.blur(radius: 3))
        line(arc, 0x4FE3F2, 5, peak * 0.8, in: halo)
        line(arc, 0xE9FEFF, 1.8, peak, in: b)
        for i in 0..<6 {
            let a = Double(i) / 6 * 2 * .pi + 0.4, r = 32 + 14 * act
            line([p(r * cos(a), r * sin(a)), p((r + 6) * cos(a), (r + 6) * sin(a))], 0x7BEBF7, 2, peak, in: b)
        }
    }

    // MARK: - Petits éléments

    private func ember() {
        var b = c
        b.translateBy(x: 0, y: -10 * hop)
        fill(oval(0, 41 + 10 * hop, 18 - 5 * hop, 3), 0x000000, 0.25, in: b)
        let tip = 5 * sin(t * 3.1), tall = 36 + 8 * peak + 2 * breath
        func flame(_ k: CGFloat) -> Path {
            Path { path in
                path.move(to: p(tip * k, 14 - (tall + 14) * k))
                path.addCurve(to: p(25 * k, 14), control1: p(5 * k, 14 - 32 * k), control2: p(27 * k, 14 - 22 * k))
                path.addCurve(to: p(-25 * k, 14), control1: p(24 * k, 14 + 28 * k), control2: p(-24 * k, 14 + 28 * k))
                path.addCurve(to: p(tip * k, 14 - (tall + 14) * k), control1: p(-28 * k, 14 - 16 * k), control2: p(-9 * k, 14 - 24 * k))
            }
        }
        glow(flame(1.05), 0xFF3F6E, 7, 0.45 + 0.35 * peak, in: b)
        shade(flame(1), 0xFF8FA8, 0xD9265C, -30, 34, in: b)
        shade(flame(0.68), 0xFFD9C2, 0xFF7E79, -14, 28, in: b)
        // Petits pieds de charbon.
        for s in [-1.0, 1.0] { fill(oval(s * 10, 37, 7, 4.5), 0x4A3440, in: b) }
        eyes(0, 12, gap: 8, size: 3.8, 0x3B1226, in: b)
        smile(0, 20, 4, 0x3B1226, in: b)
        guard let act else { return }
        for i in 0..<9 {
            let n = Double(i), a = -.pi / 2 + (themeSeed(n) - 0.5) * 2.6, r = 20 + 34 * act * (0.6 + 0.6 * themeSeed(n + 4))
            fill(oval(r * cos(a), 4 + r * sin(a), 2.6 * peak, 2.6 * peak), 0xFFB46E, in: b)
        }
    }

    private func drop() {
        var b = c
        let squash = 0.05 * breath + 0.12 * (act == nil ? 0 : cos(hop * .pi))
        b.translateBy(x: 0, y: 36 - 16 * hop)
        b.scaleBy(x: 1 + squash, y: 1 - squash)
        let body = Path { path in
            path.move(to: p(4, -72))
            path.addCurve(to: p(26, -23), control1: p(7, -54), control2: p(26, -42))
            path.addCurve(to: p(-26, -23), control1: p(26, 8), control2: p(-26, 8))
            path.addCurve(to: p(4, -72), control1: p(-26, -42), control2: p(-3, -52))
        }
        // Nageoires, qui saluent pendant l'animation.
        for s in [-1.0, 1.0] {
            var fin = b
            fin.translateBy(x: s * 23, y: -22)
            fin.rotate(by: .radians(s * (0.5 - 1.3 * peak + 0.12 * sin(t * 3 + s))))
            fill(oval(s * 8, 0, 10, 5), 0x2E9FC4, in: fin)
        }
        shade(body, 0x9BE8F5, 0x2A93BE, -72, 0, in: b)
        fill(oval(-12, -33, 4, 9), 0xFFFFFF, 0.55, in: b)
        eyes(1, -23, gap: 8, size: 3.8, 0x0D3550, in: b)
        smile(1, -14, 4, 0x0D3550, in: b)
        guard let act else { return }
        for i in 0..<8 {
            let s = i % 2 == 0 ? -1.0 : 1.0, n = Double(i), far = 14 + 26 * themeSeed(n), part = (act * 2).truncatingRemainder(dividingBy: 1)
            fill(oval(s * (10 + far * part), 34 - 60 * part * (1 - part) * (0.6 + themeSeed(n + 3)), 2.8 * (1 - part), 3.4 * (1 - part)), 0x7BD9EE)
        }
    }

    private func moss() {
        var b = c
        b.translateBy(x: 0, y: 14 - 5 * hop)
        b.rotate(by: .radians(0.05 * sin(t * 1.4) + 0.14 * sin((act ?? 0) * .pi * 4)))
        // Deux longues feuilles en guise d'oreilles, une fleur au bout d'une tige.
        for s in [-1.0, 1.0] {
            var ear = b
            ear.translateBy(x: s * 15, y: -18)
            ear.rotate(by: .radians(-.pi / 2 + s * (0.75 + 0.1 * sin(t * 1.8 + s))))
            ear.translateBy(x: 13, y: 0)
            fill(Self.leaf(14), s < 0 ? 0x6DB33F : 0x84C94F, in: ear)
            line([p(-11, 0), p(9, 0)], 0x4A8428, 1.4, in: ear)
        }
        line([p(0, -20), p(1 + 2 * sin(t * 1.8), -36)], 0x4A8428, 3, in: b)
        var flower = b
        flower.translateBy(x: 1 + 2 * sin(t * 1.8), y: -39)
        flower.rotate(by: .radians(3 * (act ?? 0)))
        for i in 0..<6 {
            var petal = flower
            petal.rotate(by: .radians(Double(i) / 6 * 2 * .pi))
            let open = 3.5 + 6 * peak
            fill(oval(open, 0, open, 3 + 1.4 * peak), 0xF3A6D8, in: petal)
        }
        fill(oval(0, 0, 3.2, 3.2), 0xFFF2B8, in: flower)
        // Corps en boule, bord touffu.
        let fluff = Path { path in
            for i in 0...72 {
                let a = Double(i) / 72 * 2 * .pi, r = 25 + 1.8 * sin(a * 14 + 0.4 * sin(t))
                let point = p(r * cos(a), r * 0.92 * sin(a))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        shade(fluff, 0x8FCB62, 0x3F7F3A, -24, 24, in: b)
        eyes(0, -1, gap: 9, size: 3.8, 0x16331A, in: b)
        smile(0, 7, 4, 0x16331A, in: b)
        for s in [-1.0, 1.0] { fill(oval(s * 9, 24, 7, 4), 0x35692F, in: b) }
        guard let act else { return }
        for i in 0..<6 {
            let n = Double(i), x = (themeSeed(n) - 0.5) * 80, y = -34 + 60 * act * (0.6 + 0.6 * themeSeed(n + 2))
            var petal = c
            petal.translateBy(x: x + 5 * sin(t * 3 + n), y: y)
            petal.rotate(by: .radians(t * 2 + n))
            fill(Self.leaf(4), 0xF3A6D8, peak, in: petal)
        }
    }

    // MARK: - Grands gardiens

    private func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ cut: CGFloat) -> Path {
        Path { path in
            path.addLines([p(x - w + cut, y - h), p(x + w - cut * 0.6, y - h), p(x + w, y - h + cut), p(x + w - 1, y + h - cut),
                           p(x + w - cut, y + h), p(x - w + cut * 0.7, y + h), p(x - w, y + h - cut), p(x - w + 1, y - h + cut)])
            path.closeSubpath()
        }
    }

    private func golem() {
        let heat = 0.6 + 0.2 * breath + 0.5 * peak
        // Les poings se lèvent, puis frappent le sol.
        let raise = act.map { $0 < 0.55 ? sin($0 / 0.55 * .pi / 2) : max(0, 1 - ($0 - 0.55) / 0.1) } ?? 0
        let struck = act.map { $0 > 0.65 ? ($0 - 0.65) / 0.35 : 0 } ?? 0
        var b = c
        b.translateBy(x: 0, y: 1.2 * breath - 3 * raise)
        for s in [-1.0, 1.0] { shade(block(s * 13, 35, 9, 9, 4), 0x7E6E78, 0x4E434D, 26, 44) }
        shade(block(0, 4, 27, 25, 10), 0x94838C, 0x574A55, -21, 29, in: b)
        shade(block(0, -30, 14, 11, 5), 0xA3929B, 0x6B5C67, -41, -19, in: b)
        let cracks: [[CGPoint]] = [[p(-20, -6), p(-9, 0), p(-12, 10), p(-2, 17)], [p(-9, 0), p(3, -7), p(12, -2), p(22, -12)], [p(12, -2), p(9, 12), p(17, 22)]]
        for crack in cracks {
            var halo = b
            halo.addFilter(.blur(radius: 4))
            line(crack, 0xFF5A1F, 6, heat * 0.8, in: halo)
            line(crack, 0xFFB347, 2.6, min(1, heat + 0.2), in: b)
        }
        for s in [-1.0, 1.0] {
            fill(block(s * 6, -30, 3.4, 2.2, 1), 0xFFB347, in: b)
            glow(oval(s * 6, -30, 5, 4), 0xFF5A1F, 3, heat * 0.7, in: b)
            var arm = b
            arm.translateBy(x: s * 28, y: -10)
            arm.rotate(by: .radians(-s * 1.9 * raise))
            shade(block(s * 6, 13, 7, 14, 4), 0x8A7982, 0x5E505B, -2, 28, in: arm)
            shade(block(s * 7, 33, 10, 9, 4), 0xA3929B, 0x62545F, 24, 42, in: arm)
        }
        guard struck > 0 else { return }
        for i in 0..<10 {
            let n = Double(i), s = i % 2 == 0 ? -1.0 : 1.0
            fill(oval(s * (32 + 16 * struck * themeSeed(n)), 40 - 34 * struck * (1 - struck * 0.6) * (0.5 + themeSeed(n + 5)), 2.4, 2.4), 0xFF8A3D, 1 - struck)
        }
    }

    private func whale() {
        var b = c
        b.translateBy(x: 0, y: 6 + 3 * breath - 8 * peak)
        b.rotate(by: .radians(0.05 * sin(t * 1.3) - 0.16 * peak))
        var tail = b
        tail.translateBy(x: 34, y: -2)
        tail.rotate(by: .radians(-0.45 + 0.25 * sin(t * 2.2) - 0.3 * peak))
        shade(Path { path in
            path.move(to: p(-10, 8)); path.addQuadCurve(to: p(12, -10), control: p(6, 4))
            path.addQuadCurve(to: p(-2, -22), control: p(4, -20)); path.addQuadCurve(to: p(14, -15), control: p(9, -22))
            path.addQuadCurve(to: p(28, -14), control: p(22, -20)); path.addQuadCurve(to: p(16, -4), control: p(26, -4))
            path.addQuadCurve(to: p(-8, 16), control: p(10, 14)); path.closeSubpath()
        }, 0x5F86B8, 0x3A5C8C, -20, 16, in: tail)
        let body = Path { path in
            path.move(to: p(-44, 2))
            path.addCurve(to: p(36, 0), control1: p(-44, -32), control2: p(8, -32))
            path.addCurve(to: p(-20, 26), control1: p(26, 22), control2: p(4, 27))
            path.addCurve(to: p(-44, 2), control1: p(-36, 26), control2: p(-44, 16))
        }
        shade(body, 0x7FA6D6, 0x3A5C8C, -26, 26, in: b)
        var belly = b
        belly.clip(to: body)
        fill(oval(-26, 24, 34, 14), 0xDCE8F2, in: belly)
        for i in 0..<4 { line([p(-46 + 9 * Double(i), 26), p(-40 + 11 * Double(i), 13)], 0x9FB6CC, 1.5, in: belly) }
        var fin = b
        fin.translateBy(x: -4, y: 14)
        fin.rotate(by: .radians(0.7 + 0.25 * sin(t * 2.2)))
        fill(oval(10, 0, 13, 5.5), 0x33527D, in: fin)
        // Vue de côté : un seul œil.
        let blinks = (t * 0.31).truncatingRemainder(dividingBy: 1) < 0.045
        if blinks { line([p(-31, 1), p(-24, 1)], 0x12233A, 2, in: b) } else {
            fill(oval(-27, 0, 3.4, 4), 0x12233A, in: b); fill(oval(-26, -1.6, 1.2, 1.2), 0xFFFFFF, in: b)
        }
        b.stroke(Path { $0.move(to: p(-41, 10)); $0.addQuadCurve(to: p(-27, 11), control: p(-34, 15)) }, with: .color(Color(hex: 0x12233A)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        // Le souffle.
        guard act != nil else { return }
        for i in 0..<14 {
            let n = Double(i), s = i % 2 == 0 ? -1.0 : 1.0, part = (t * 1.4 + themeSeed(n)).truncatingRemainder(dividingBy: 1)
            let x = -14 + s * 20 * part * (0.4 + themeSeed(n + 6)), y = -24 - 62 * part * (1 - part * 0.75) * peak
            fill(oval(x, y, 2.6, 3), 0xA8DDF2, peak * (1 - part), in: b)
        }
    }

    private func tree() {
        let step = act.map { sin($0 * .pi * 6) } ?? 0, sway = 0.04 * sin(t * 1.2) + 0.08 * step
        for s in [-1.0, 1.0] {
            // Les racines servent de jambes.
            let up = 6 * max(0, s * step)
            line([p(s * 6, 20), p(s * 11, 32 - up), p(s * 17, 43 - up)], 0x6E4E33, 7)
            line([p(s * 11, 32 - up), p(s * 6, 43 - up)], 0x6E4E33, 4)
        }
        var b = c
        b.translateBy(x: 0, y: 22 - 2 * abs(step))
        b.rotate(by: .radians(sway))
        for s in [-1.0, 1.0] {
            let lift = 12 * peak + 2 * sin(t * 1.6 + s)
            line([p(s * 10, -14), p(s * 24, -10 - lift), p(s * 33, -18 - lift * 1.4)], 0x7D5A3B, 5, in: b)
            var hand = b
            hand.translateBy(x: s * 37, y: -21 - lift * 1.4)
            hand.rotate(by: .radians(-s * 0.7))
            fill(Self.leaf(8), 0x7CB856, in: hand)
        }
        shade(Path { path in
            path.move(to: p(-11, 0)); path.addQuadCurve(to: p(-12, -34), control: p(-15, -16))
            path.addLine(to: p(12, -34)); path.addQuadCurve(to: p(11, 0), control: p(15, -16)); path.closeSubpath()
        }, 0x9A7048, 0x6B4A2F, -34, 0, in: b)
        for (i, blob) in [(-20.0, -40.0, 15.0), (20, -41, 15), (-10, -53, 16), (11, -54, 15), (0, -42, 17)].enumerated() {
            let r = blob.2 + 0.8 * sin(t * 1.5 + Double(i))
            fill(oval(blob.0, blob.1, r, r * 0.9), [0x3F7D3C, 0x478A42, 0x5BA350, 0x66B159, 0x529A49][i], in: b)
        }
        eyes(0, -19, gap: 5.5, size: 3, 0x2A1A0E, in: b)
        smile(0, -11, 3.6, 0x2A1A0E, in: b)
        guard let act else { return }
        for i in 0..<9 {
            let n = Double(i), part = min(1, act * (0.8 + 0.6 * themeSeed(n)))
            var leaf = c
            leaf.translateBy(x: (themeSeed(n + 1) - 0.5) * 84 + 6 * sin(t * 2.5 + n), y: -24 + 64 * part)
            leaf.rotate(by: .radians(t * 1.8 + n))
            fill(Self.leaf(4.5), i % 2 == 0 ? 0x8CCB62 : 0xD9A441, 1 - part * part, in: leaf)
        }
    }

    // MARK: - Encre et or

    private func crane() {
        let flap = sin(t * (act == nil ? 1.6 : 9)) * (act == nil ? 0.5 : 1)
        var b = c
        b.translateBy(x: 0, y: 8 + 2 * breath - 12 * peak)
        func face(_ points: [CGPoint], _ hex: UInt32) {
            let path = Path { $0.addLines(points); $0.closeSubpath() }
            fill(path, hex, in: b)
            // Arêtes dorées du pliage.
            b.stroke(path, with: .color(Color(hex: 0xC99A35)), style: StrokeStyle(lineWidth: 1.1, lineJoin: .round))
        }
        let tip = -34 * (0.55 + 0.45 * flap)
        face([p(6, 4), p(-8, 0), p(20, tip - 6)], 0xBFC4D6)          // aile du fond
        face([p(10, 8), p(16, 2), p(45, -20)], 0xD5D8E4)             // queue
        face([p(-10, 8), p(-14, 1), p(-36, -28)], 0xE6E8F0)          // cou
        face([p(-36, -28), p(-31, -21), p(-47, -17)], 0xD9A93F)      // bec
        face([p(-16, 4), p(0, 24), p(16, 4), p(0, -4)], 0xF6F4EE)    // corps
        face([p(0, 24), p(16, 4), p(0, -4)], 0xDDDFE8)
        face([p(-12, 4), p(12, 5), p(-10, tip - 12)], 0xFFFFFF)      // aile de devant
        fill(oval(-36, -23, 1.5, 1.5), 0x2B3763, in: b)
        guard let act else { return }
        for i in 0..<8 {
            let n = Double(i), a = themeSeed(n) * 2 * .pi, r = 18 + 30 * act
            fill(oval(r * cos(a), r * sin(a), 2, 2 * abs(cos(t * 5 + n))), 0xE8BE5A, peak, in: b)
        }
    }

    private func brush() {
        // Il trace une boucle d'or, puis la regarde s'effacer.
        func loop(_ f: Double) -> CGPoint { p(-26 + 52 * f + 13 * sin(f * 2 * .pi), 34 - 15 * sin(f * .pi) * sin(f * .pi * 2 + 0.6)) }
        let drawn = act.map { min(1, $0 / 0.7) } ?? 0
        if let act {
            let points = (0...40).map { loop(Double($0) / 40 * drawn) }, opacity = min(1, (1 - act) / 0.25)
            line(points, 0xC99A35, 5.5, opacity); line(points, 0xF1D07A, 2, opacity)
        }
        let rest = p(0, 34 + breath), at = act == nil ? rest : loop(drawn)
        let ease = act.map { min(1, $0 / 0.08, (1 - $0) / 0.12) } ?? 0
        var b = c
        b.translateBy(x: rest.x + (at.x - rest.x) * ease, y: rest.y + (at.y - rest.y) * ease)
        b.rotate(by: .radians(0.22 + 0.06 * sin(t * 1.5) + 0.2 * peak * sin((act ?? 0) * 12)))
        shade(Path { path in
            path.move(to: p(0, 0)); path.addQuadCurve(to: p(9, -26), control: p(12, -13)); path.addLine(to: p(-9, -26))
            path.addQuadCurve(to: p(0, 0), control: p(-12, -13))
        }, 0xE9DCC3, 0x33416F, -26, -6, in: b)
        shade(Path(roundedRect: CGRect(x: -10, y: -34, width: 20, height: 10), cornerRadius: 3), 0xF1D07A, 0xB9862A, -34, -24, in: b)
        shade(Path { path in
            path.move(to: p(-8, -34)); path.addQuadCurve(to: p(-3, -78), control: p(-9, -56))
            path.addQuadCurve(to: p(3, -78), control: p(0, -82)); path.addQuadCurve(to: p(8, -34), control: p(9, -56)); path.closeSubpath()
        }, 0x8C5A78, 0x5A3352, -78, -34, in: b)
        eyes(0, -48, gap: 3.8, size: 2.2, 0xFFF4E0, in: b)
        smile(0, -41, 2.4, 0xFFF4E0, in: b)
    }
}
