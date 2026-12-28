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

/// Chiffres qui battent à la couleur de l'alerte, quand la voiture demande les mains.
struct HandsBeat: Equatable {
    var level: Level
    var beats: Double

    /// Deux coups rapprochés, comme un cœur.
    func scale(at time: Double) -> Double {
        let q = (time * beats).truncatingRemainder(dividingBy: 1)
        return 1 + 0.08 * exp(-q * 7) + (q > 0.22 ? 0.045 * exp(-(q - 0.22) * 9) : 0)
    }
}

private struct AssistGlowKey: EnvironmentKey { static let defaultValue: AssistGlow? = nil }
private struct HandsBeatKey: EnvironmentKey { static let defaultValue: HandsBeat? = nil }

extension EnvironmentValues {
    var handsBeat: HandsBeat? {
        get { self[HandsBeatKey.self] }
        set { self[HandsBeatKey.self] = newValue }
    }
    var assistGlow: AssistGlow? {
        get { self[AssistGlowKey.self] }
        set { self[AssistGlowKey.self] = newValue }
    }
}

/// Lit l'aide en marche à part : la vue qu'il entoure n'est pas reconstruite. Rien en édition.
struct AssistGlowReader: ViewModifier {
    let model: DashModel

    func body(content: Content) -> some View { content.environment(\.assistGlow, glow).environment(\.handsBeat, beat) }

    private var beat: HandsBeat? {
        guard !model.isEditing, let effect = model.config.hands(model.hands), effect.draws(.digits) else { return nil }
        return HandsBeat(level: model.hands, beats: effect.beats)
    }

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
    @Environment(\.handsBeat) private var beat
    @Environment(\.accessibilityReduceMotion) private var isStill
    let speed: Double?
    /// En points, déjà à l'échelle de l'écran.
    let size: CGFloat
    let kerning: CGFloat
    let level: Level
    var scales = false
    @State private var clock = AssistClock()

    private var value: String { speed.map { Reading.number($0) } ?? Reading.missing }
    /// Couleur imposée : dépassement d'abord, puis mains sur le volant.
    private var alert: Color? { look.color(level) ?? beat.flatMap { look.color($0.level) } }
    private var fill: AssistEffect.Fill {
        guard let glow, alert == nil, glow.hands == .normal else { return .none }
        return glow.effect.fill
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: beat == nil || isStill)) { time in
            digits.scaleEffect(isStill ? 1 : beat?.scale(at: time.date.timeIntervalSinceReferenceDate) ?? 1)
        }
        // Sans cela, la zone d'horloge prendrait toute la place offerte.
        .fixedSize(horizontal: !scales, vertical: !scales)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vitesse")
        .accessibilityValue(speed.map { "\(Reading.number($0)) kilomètres par heure" } ?? "inconnue")
    }

    private var digits: some View {
        // Les vrais chiffres restent dessous : la vitesse ne disparaît jamais, même pendant le fondu.
        text(alert ?? look.text)
            // Tube et liquide ont besoin d'un fond sombre dans les chiffres ; leur contour garde la vitesse lisible.
            .opacity(fill == .neon ? 0.14 : fill == .liquid ? 0.3 : 1)
            .overlay {
                // Le fondu reste dans les décors : les chiffres, eux, ne doivent jamais glisser.
                ZStack { if let glow { filling(glow) } }
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .animation(.easeInOut(duration: 0.4), value: fill)
            }
            .overlay {
                ZStack {
                    if let glow, glow.effect[.outline] { animated(glow) { running(glow, $0) }.padding(-margin).transition(.opacity) }
                }
                .allowsHitTesting(false).accessibilityHidden(true)
                .animation(.easeInOut(duration: 0.4), value: glow == nil)
            }
            .background {
                ZStack {
                    if let glow {
                        Group {
                            if glow.effect[.aurora] { animated(glow) { aurora(glow, $0) } }
                            if glow.effect[.waves] { animated(glow) { waves(glow, $0) } }
                            if glow.effect[.trail] { animated(glow) { trail(glow, $0) } }
                            if glow.effect[.sparks] { animated(glow) { sparks(glow, $0) } }
                            if glow.effect.flames != .none { animated(glow) { flames(glow, $0) } }
                        }
                        .padding(-margin)
                        .transition(.opacity)
                    }
                }
                .allowsHitTesting(false).accessibilityHidden(true)
                .animation(.easeInOut(duration: 0.4), value: glow == nil)
            }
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
            content(AssistPaint(effect: glow.effect, look: look, alert: alert ?? look.color(glow.hands), phase: clock.phase))
        }
    }

    private static func stops(_ color: (Double) -> Color) -> [Gradient.Stop] {
        (0...16).map { .init(color: color(Double($0) / 16), location: Double($0) / 16) }
    }

    // MARK: - Dans les chiffres

    @ViewBuilder private func filling(_ glow: AssistGlow) -> some View {
        switch fill {
        case .none: EmptyView()
        case .colors:
            animated(glow) { paint in
                LinearGradient(stops: Self.stops { paint.digit($0) }, startPoint: .leading, endPoint: .trailing)
            }
            .mask { text(.black) }.transition(.opacity)
        case .shine:
            animated(glow) { paint in shine(paint) }.mask { text(.black) }.transition(.opacity)
        case .liquid:
            ZStack {
                animated(glow) { paint in liquid(paint) }.mask { text(.black) }
                animated(glow) { _ in rim }.padding(-margin)
            }
            .transition(.opacity)
        case .neon: animated(glow) { paint in neon(glow, paint) }.padding(-margin).transition(.opacity)
        }
    }

    /// Bande de couleur qui traverse des chiffres restés blancs.
    private func shine(_ paint: AssistPaint) -> some View {
        let at = isStill ? 0.5 : -0.4 + 1.8 * (paint.phase * 1.4).truncatingRemainder(dividingBy: 1), half = 0.36
        let stops = (0...10).map { i -> Gradient.Stop in
            let x = Double(i) / 10
            return .init(color: paint.solid(x * 0.85).opacity(min(1, sin(x * .pi) * 1.8)), location: x)
        }
        return LinearGradient(stops: stops, startPoint: UnitPoint(x: at - half, y: 0.3), endPoint: UnitPoint(x: at + half, y: 0.7))
    }

    private func liquid(_ paint: AssistPaint) -> some View {
        let time = clock.time
        return Canvas { context, canvas in
            let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: Self.stops { paint.solid($0 * 0.8 - paint.phase) }),
                                                                 startPoint: .zero, endPoint: CGPoint(x: canvas.width, y: 0))
            for (opacity, lift, pace) in [(0.5, 0.055, 1.7), (1.0, 0.0, 2.3)] {
                let wave = Path { path in
                    path.move(to: CGPoint(x: 0, y: canvas.height))
                    for x in stride(from: 0, through: canvas.width + 4, by: 4) {
                        let at = x / size
                        let y = canvas.height * 0.45 + size * (0.045 * sin(at * 4.8 + time * pace) + 0.022 * sin(at * 9.7 - time * 1.4) - lift)
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                    path.addLine(to: CGPoint(x: canvas.width, y: canvas.height))
                }
                context.opacity = opacity
                context.fill(wave, with: shading)
            }
        }
    }

    private var rim: some View {
        glyphs { context, space in
            context.stroke(space.path, with: .color(look.text.opacity(0.75)), lineWidth: size * 0.012)
        }
    }

    private func neon(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        let breath = 0.7 + 0.3 * cos(clock.time * 2.2)
        return glyphs { context, space in
            let shading = space.gradient { paint.solid($0 * 0.8 - paint.phase) }
            for (width, blur, opacity) in [(0.09, 0.075, 0.55), (0.045, 0.03, 0.8)] {
                var halo = context
                halo.opacity = opacity * breath * glow.effect.flameOpacity
                halo.addFilter(.blur(radius: size * blur))
                halo.stroke(space.path, with: shading, style: Self.round(size * width))
            }
            context.stroke(space.path, with: shading, style: Self.round(size * 0.034))
            context.stroke(space.path, with: .color(look.text.opacity(0.8)), style: Self.round(size * 0.01))
        }
    }

    // MARK: - Autour des chiffres

    private static func round(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    /// Place laissée autour des chiffres pour les décors les plus larges.
    private var margin: CGFloat { size * (glow.map { $0.effect[.trail] || $0.effect[.aurora] } == true ? 0.9 : 0.5) }

    /// Repère des dessins : 0, 0 au début de la ligne de base, y négatif vers le haut.
    private struct Space {
        let outline: [Glyphs.Contour], path: Path, width: CGFloat, cap: CGFloat

        func gradient(_ color: (Double) -> Color) -> GraphicsContext.Shading {
            .linearGradient(Gradient(stops: SpeedDigits.stops(color)), startPoint: .zero, endPoint: CGPoint(x: width, y: 0))
        }
    }

    private func glyphs(_ draw: @escaping (inout GraphicsContext, Space) -> Void) -> some View {
        let value = value
        return Canvas { context, canvas in
            let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
            let box = CGSize(width: canvas.width - 2 * margin, height: canvas.height - 2 * margin)
            // Le texte peut avoir été réduit pour tenir dans sa zone.
            let scale = scales ? min(1, box.height / font.lineHeight) : 1
            // Un texte réduit garde son espacement d'origine, qui compte alors davantage.
            let outline = Glyphs.outline(value, font: font, kerning: kerning / scale)
            context.translateBy(x: margin, y: margin + font.ascender * scale)
            context.scaleBy(x: scale, y: scale)
            draw(&context, Space(outline: outline, path: Path { p in outline.forEach { p.addPath($0.path) } },
                                 width: box.width / scale, cap: font.capHeight))
        }
    }

    /// Un liseré vide détache les chiffres de ce qui est dessiné derrière.
    private func cut(_ layer: GraphicsContext, _ space: Space, _ width: CGFloat) {
        var layer = layer
        layer.blendMode = .destinationOut
        layer.stroke(space.path, with: .color(.black), style: StrokeStyle(lineWidth: size * width, lineJoin: .round))
    }

    /// Hasard fixe, entre 0 et 1.
    private static func seed(_ i: Double) -> Double {
        let v = sin(i * 127.1) * 43758.5453
        return v - floor(v)
    }

    private func running(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        glyphs { context, space in
            let shading = space.gradient { paint.solid($0 * 0.8 - paint.phase + 0.3) }
            for contour in space.outline {
                let length = max(1, contour.length), at = -length * (paint.phase * 1.6).truncatingRemainder(dividingBy: 1)
                func style(_ width: CGFloat) -> StrokeStyle {
                    StrokeStyle(lineWidth: size * width, lineCap: .round, lineJoin: .round, dash: [length * 0.42, length * 0.58], dashPhase: at)
                }
                var halo = context
                halo.opacity = 0.7 * glow.effect.flameOpacity
                halo.addFilter(.blur(radius: size * 0.03))
                halo.stroke(contour.path, with: shading, style: style(0.06))
                context.stroke(contour.path, with: shading, style: style(0.036))
            }
        }
    }

    private func waves(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        glyphs { context, space in
            context.drawLayer { layer in
                let all = (0..<4).map { (paint.phase * 1.3 + Double($0) / 4).truncatingRemainder(dividingBy: 1) }.sorted(by: >)
                for part in all {
                    let inner = size * (0.05 + 0.6 * part)
                    layer.blendMode = .normal; layer.opacity = (1 - part) * glow.effect.flameOpacity
                    layer.stroke(space.path, with: .color(paint.solid(part * 0.8 + paint.phase * 0.4)), style: Self.round(inner + size * 0.036))
                    layer.blendMode = .destinationOut; layer.opacity = 1
                    layer.stroke(space.path, with: .color(.black), style: Self.round(inner))
                }
            }
        }
    }

    private func trail(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        glyphs { context, space in
            context.drawLayer { layer in
                let reach = space.width * 0.5 + size * 0.2
                for i in 0..<26 {
                    let n = Double(i), part = (paint.phase * (1.4 + 1.6 * Self.seed(n + 50)) + Self.seed(n + 9)).truncatingRemainder(dividingBy: 1)
                    let length = size * (0.3 + 0.35 * Self.seed(n)), x = space.width * 0.5 - part * reach, y = -space.cap * (n + 0.5) / 26
                    let color = paint.solid(n / 26 + paint.phase * 0.4)
                    layer.opacity = sin(part * .pi) * glow.effect.flameOpacity
                    layer.fill(Path(CGRect(x: x - length, y: y, width: length, height: size * 0.013)),
                               with: .linearGradient(Gradient(colors: [color, color.opacity(0)]), startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x - length, y: 0)))
                }
                layer.opacity = 1
                cut(layer, space, 0.05)
            }
        }
    }

    private func sparks(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        let time = clock.time
        return glyphs { context, space in
            context.drawLayer { layer in
                for i in 0..<60 {
                    let n = Double(i), part = (time * (0.2 + 0.28 * Self.seed(n)) + Self.seed(n + 7)).truncatingRemainder(dividingBy: 1)
                    let x = space.width * Self.seed(n + 21) + size * 0.07 * sin(time * 2 + n), y = -part * (space.cap + size * 0.45)
                    let radius = (1 - part) * size * 0.024 * (0.4 + Self.seed(n + 3)), color = paint.solid(Self.seed(n + 31) + paint.phase * 0.3)
                    for (grow, opacity) in [(3.0, 0.22), (1.0, 1.0)] {
                        layer.opacity = min(1, part * 6) * (1 - part) * opacity * glow.effect.flameOpacity
                        layer.fill(Path(ellipseIn: CGRect(x: x - radius * grow, y: y - radius * grow, width: 2 * radius * grow, height: 2 * radius * grow)), with: .color(color))
                    }
                }
                layer.opacity = 1
                cut(layer, space, 0.035)
            }
        }
    }

    private func aurora(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        let time = clock.time
        return glyphs { context, space in
            let from = -size * 0.55, to = space.width + size * 0.55
            context.addFilter(.blur(radius: size * 0.08))
            for k in 0..<4 {
                let n = Double(k), top = -space.cap * 1.15 + n * space.cap * 0.32
                func y(_ x: CGFloat, _ wide: Double, _ pace: Double) -> CGFloat { top + size * 0.15 * sin(x / size * wide + time * pace + n * 1.7) }
                let veil = Path { path in
                    path.move(to: CGPoint(x: from, y: y(from, 2.3, 0.6 + n * 0.17)))
                    for x in stride(from: from, through: to, by: size * 0.07) { path.addLine(to: CGPoint(x: x, y: y(x, 2.3, 0.6 + n * 0.17))) }
                    for x in stride(from: to, through: from, by: -size * 0.07) { path.addLine(to: CGPoint(x: x, y: y(x, 2.6, 0.5 + n * 0.2) + size * 0.2)) }
                    path.closeSubpath()
                }
                let color = paint.solid(n / 4 + paint.phase * 0.3)
                context.opacity = 0.65 * glow.effect.flameOpacity
                context.fill(veil, with: .linearGradient(Gradient(colors: [color.opacity(0), color, color, color.opacity(0)]),
                                                         startPoint: CGPoint(x: from, y: 0), endPoint: CGPoint(x: to, y: 0)))
            }
        }
    }

    // MARK: - Flammes

    private func flames(_ glow: AssistGlow, _ paint: AssistPaint) -> some View {
        let time = clock.time
        return glyphs { context, space in
            let height = size * glow.effect.flames.height, shading = space.gradient { paint.flame($0) }
            context.drawLayer { layer in
                for (i, part) in [(1.0, 0.35), (0.72, 0.6), (0.42, 1.0)].enumerated() {
                    var tongue = layer
                    tongue.opacity = part.1 * glow.effect.flameOpacity
                    tongue.addFilter(.blur(radius: size * (i == 0 ? 0.02 : 0.008)))
                    tongue.fill(Self.burning(space.outline, height: height * part.0, size: size, time: time + Double(i) * 1.7), with: shading)
                }
                cut(layer, space, 0.035)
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
    struct Contour { var points: [Point]; var path: Path; var length: CGFloat }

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
            let length = line.indices.reduce(0) { $0 + gap(line[$1], line[($1 + 1) % line.count]) }
            return Contour(points: points, path: Path { $0.addLines(line); $0.closeSubpath() }, length: length)
        }
    }
}
