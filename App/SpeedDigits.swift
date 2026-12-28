import SwiftUI
import UIKit
import DashCore

/// Ce que l'aide en marche ajoute aux chiffres de la vitesse.
struct AssistGlow: Equatable {
    var effect: AssistEffect
    /// Demande de reprendre le volant.
    var hands = Level.normal
    /// Vitesse du défilement, en tours de couleurs par seconde.
    var rate: Double
}

private struct AssistGlowKey: EnvironmentKey { static let defaultValue: AssistGlow? = nil }

extension EnvironmentValues {
    var assistGlow: AssistGlow? {
        get { self[AssistGlowKey.self] }
        set { self[AssistGlowKey.self] = newValue }
    }
}

/// Lit l'aide en marche à part : la vue qu'il entoure n'est pas reconstruite. Rien en édition.
struct AssistGlowReader: ViewModifier {
    let model: DashModel

    func body(content: Content) -> some View { content.environment(\.assistGlow, glow) }

    private var glow: AssistGlow? {
        guard !model.isEditing, model.face.showsAssist, let assist = model.assist else { return nil }
        let effect = model.config.effect(assist)
        guard effect.touchesDigits else { return nil }
        let rate = effect.rate(speed: model.isPreviewingAssist ? nil : model.now.state.speed)
        return AssistGlow(effect: effect, hands: model.config.assistWarns ? model.now.handsOnLevel : .normal, rate: (rate * 20).rounded() / 20)
    }
}

/// Avance d'un dessin, cumulée : un changement de vitesse ne fait pas sauter les couleurs.
final class AssistClock {
    private(set) var phase = 0.0
    /// Secondes écoulées, pour ce qui ne dépend pas de la vitesse.
    private(set) var time = 0.0
    private var last: Date?

    func advance(to date: Date, rate: Double) {
        if let last {
            let step = min(0.2, max(0, date.timeIntervalSince(last)))
            phase += step * rate; time += step
        }
        last = date
    }
}

/// Chiffres de la vitesse. Le dépassement de la limite passe toujours avant les couleurs de l'aide.
struct SpeedDigits: View {
    @Environment(\.look) private var look
    @Environment(\.assistGlow) private var glow
    @Environment(\.accessibilityReduceMotion) private var isStill
    let speed: Double?
    /// En points, déjà à l'échelle de l'écran.
    let size: CGFloat
    let kerning: CGFloat
    let level: Level
    var scales = false
    @State private var clock = AssistClock()

    private var value: String { speed.map { Reading.number($0) } ?? Reading.missing }

    var body: some View {
        let over = look.color(level), colors = glow?.effect.colorsDigits == true && over == nil && glow?.hands == .normal
        // Les vrais chiffres restent dessous : la vitesse ne disparaît jamais, même pendant le fondu.
        text(over ?? look.text)
            .overlay {
                // Le fondu reste dans les décors : les chiffres, eux, ne doivent jamais glisser.
                ZStack {
                    if colors, let glow {
                        animated(glow) { paint in
                            LinearGradient(stops: Self.stops { paint.digit($0) }, startPoint: .leading, endPoint: .trailing)
                        }
                        .mask { text(.black) }
                        .accessibilityHidden(true)
                    }
                }
                .animation(.easeInOut(duration: 0.4), value: colors)
            }
            .background {
                ZStack {
                    if let glow, glow.effect.flames != .none {
                        animated(glow) { paint in flames(glow, paint) }
                            .padding(-margin)
                            .allowsHitTesting(false).accessibilityHidden(true)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.4), value: glow == nil)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Vitesse")
            .accessibilityValue(speed.map { "\(Reading.number($0)) kilomètres par heure" } ?? "inconnue")
    }

    private func text(_ color: Color) -> some View {
        Text(value)
            .font(.system(size: size, weight: .medium)).monospacedDigit().kerning(kerning)
            .foregroundStyle(color)
            .contentTransition(.identity)
            .animation(.easeOut(duration: 0.2), value: level)
            .lineLimit(1).minimumScaleFactor(scales ? 0.4 : 1).fixedSize(horizontal: !scales, vertical: !scales)
            .transaction(value: value) { $0.animation = nil }
    }

    private func animated<V: View>(_ glow: AssistGlow, @ViewBuilder _ content: @escaping (AssistPaint) -> V) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { time in
            let _ = clock.advance(to: time.date, rate: glow.rate)
            content(AssistPaint(effect: glow.effect, look: look, alert: look.color(level) ?? look.color(glow.hands), phase: clock.phase))
        }
    }

    private static func stops(_ color: (Double) -> Color) -> [Gradient.Stop] {
        (0...16).map { .init(color: color(Double($0) / 16), location: Double($0) / 16) }
    }

    // MARK: - Flammes

    /// Place laissée autour des chiffres pour les flammes les plus hautes.
    private var margin: CGFloat { size * 0.5 }

    private func flames(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        let value = value, time = clock.time
        return Canvas { context, canvas in
            let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
            let box = CGSize(width: canvas.width - 2 * margin, height: canvas.height - 2 * margin)
            // Le texte peut avoir été réduit pour tenir dans sa zone.
            let scale = scales ? min(1, box.height / font.lineHeight) : 1
            let outline = Glyphs.outline(value, font: font, kerning: kerning)
            context.translateBy(x: margin, y: margin + font.ascender * scale)
            context.scaleBy(x: scale, y: scale)
            let width = box.width / scale, height = size * glow.effect.flames.height
            let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: Self.stops { paint.flame($0) }),
                                                                 startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
            context.drawLayer { layer in
                for (i, part) in [(1.0, 0.35), (0.72, 0.6), (0.42, 1.0)].enumerated() {
                    var tongue = layer
                    tongue.opacity = part.1 * glow.effect.flameOpacity
                    tongue.addFilter(.blur(radius: size * (i == 0 ? 0.02 : 0.008)))
                    tongue.fill(Self.burning(outline, height: height * part.0, size: size, time: time + Double(i) * 1.7), with: shading)
                }
                // Un liseré vide détache les chiffres des flammes.
                layer.blendMode = .destinationOut
                for contour in outline { layer.stroke(contour.path, with: .color(.black), style: StrokeStyle(lineWidth: size * 0.035, lineJoin: .round)) }
            }
        }
    }

    /// Contour dont les bords tournés vers le haut s'étirent en langues de feu.
    private static func burning(_ outline: [Glyphs.Contour], height: CGFloat, size: CGFloat, time: Double) -> Path {
        Path { path in
            for contour in outline {
                for (i, point) in contour.points.enumerated() {
                    let lift = height * point.up * tongue(x: point.at.x / size, time: time)
                    let sway = lift * 0.35 * sin(time * 3.1 + point.at.x / size * 5)
                    let to = CGPoint(x: point.at.x + sway, y: point.at.y - lift)
                    if i == 0 { path.move(to: to) } else { path.addLine(to: to) }
                }
                path.closeSubpath()
            }
        }
    }

    /// Hauteur entre 0 et 1 : des pointes serrées, chacune à son rythme.
    private static func tongue(x: Double, time: Double) -> Double {
        func row(_ width: Double, _ drift: Double, _ seed: Double) -> Double {
            let at = x / width + drift * time, cell = floor(at), inside = at - cell
            let peak = pow(1 - abs(2 * inside - 1), 1.5)
            let life = 0.6 + 0.4 * sin(time * (5 + 2 * sin(cell * 1.9 + seed)) + cell * 2.4 + seed)
            return peak * life
        }
        return min(1, 0.12 + max(row(0.13, 0.35, 0), 0.75 * row(0.085, -0.5, 4)))
    }
}

/// Contours des chiffres, découpés en petits segments.
private enum Glyphs {
    struct Point { var at: CGPoint; var up: CGFloat }
    struct Contour { var points: [Point]; var path: Path }

    private struct Key: Hashable { let text: String, size: CGFloat, kerning: CGFloat }
    private static var cache: [Key: [Contour]] = [:]

    /// Origine : début de la ligne de base, y vers le bas.
    @MainActor static func outline(_ text: String, font: UIFont, kerning: CGFloat) -> [Contour] {
        let key = Key(text: text, size: font.pointSize, kerning: kerning)
        if let known = cache[key] { return known }
        var all: [Contour] = []
        // Mis en ligne par Core Text : mêmes chiffres à largeur fixe et mêmes places que le texte affiché.
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .kern: kerning]))
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run), everything = CFRange(location: 0, length: 0)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, everything, &glyphs); CTRunGetPositions(run, everything, &places)
            let used: CTFont = ((CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as? UIFont) ?? font
            for (glyph, place) in zip(glyphs, places) {
                var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: 0)
                if let shape = CTFontCreatePathForGlyph(used, glyph, &flip) { all += contours(shape, step: font.pointSize * 0.014) }
            }
        }
        if cache.count > 60 { cache.removeAll() }
        cache[key] = all
        return all
    }

    private static func contours(_ shape: CGPath, step: CGFloat) -> [Contour] {
        var lines: [[CGPoint]] = [], now = CGPoint.zero
        func add(_ length: CGFloat, _ at: (CGFloat) -> CGPoint) {
            let count = max(1, Int(length / step))
            for i in 1...count { lines[lines.count - 1].append(at(CGFloat(i) / CGFloat(count))) }
        }
        func gap(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        shape.applyWithBlock { pointer in
            let element = pointer.pointee, p = element.points, a = now
            switch element.type {
            case .moveToPoint: lines.append([p[0]]); now = p[0]
            case .addLineToPoint:
                let b = p[0]
                add(gap(a, b)) { CGPoint(x: a.x + (b.x - a.x) * $0, y: a.y + (b.y - a.y) * $0) }; now = b
            case .addQuadCurveToPoint:
                let c = p[0], b = p[1]
                add(gap(a, c) + gap(c, b)) { t in
                    let s = 1 - t
                    return CGPoint(x: s * s * a.x + 2 * s * t * c.x + t * t * b.x, y: s * s * a.y + 2 * s * t * c.y + t * t * b.y)
                }; now = b
            case .addCurveToPoint:
                let c = p[0], d = p[1], b = p[2]
                add(gap(a, c) + gap(c, d) + gap(d, b)) { t in
                    let s = 1 - t, k = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t)
                    return CGPoint(x: k.0 * a.x + k.1 * c.x + k.2 * d.x + k.3 * b.x, y: k.0 * a.y + k.1 * c.y + k.2 * d.y + k.3 * b.y)
                }; now = b
            case .closeSubpath:
                if let b = lines.last?.first { add(gap(a, b)) { CGPoint(x: a.x + (b.x - a.x) * $0, y: a.y + (b.y - a.y) * $0) }; now = b }
            @unknown default: break
            }
        }
        lines = lines.filter { $0.count > 2 }
        func area(_ l: [CGPoint]) -> CGFloat {
            l.indices.reduce(0) { sum, i in let a = l[i], b = l[(i + 1) % l.count]; return sum + a.x * b.y - b.x * a.y }
        }
        // Les trous tournent à l'envers du contour extérieur : le même signe donne le dehors partout.
        let sign: CGFloat = (lines.map(area).max { abs($0) < abs($1) } ?? 1) > 0 ? 1 : -1
        return lines.map { line in
            let points = line.indices.map { i -> Point in
                let a = line[(i + line.count - 1) % line.count], b = line[(i + 1) % line.count], length = max(0.001, gap(a, b))
                // Sens de la normale sortante : y négatif vers le haut.
                let up = max(0, sign * (b.x - a.x) / length)
                return Point(at: line[i], up: pow(up, 0.7))
            }
            return Contour(points: points, path: Path { $0.addLines(line); $0.closeSubpath() })
        }
    }
}
