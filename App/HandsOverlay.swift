import SwiftUI
import DashCore

/// Animations posées sur la vue quand la voiture demande les mains sur le volant.
struct HandsOverlay: View {
    @Environment(\.look) private var look
    let model: DashModel

    var body: some View {
        let level = model.isEditing || model.showsOverview ? .normal : model.hands
        ZStack {
            if let effect = model.config.hands(level), let color = look.color(level) {
                HandsDrawing(model: model, face: model.face, config: model.config, isFocused: model.focused, effect: effect, color: color, isUrgent: level == .critical)
                    .id(level)
                    .transition(.opacity)
            }
        }
        .frame(width: Look.size.width * look.u, height: Look.size.height * look.u)
        .animation(.easeInOut(duration: 0.3), value: level)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HandsDrawing: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var isStill
    /// `nil` dans l'aperçu des réglages.
    let model: DashModel?
    let face: Face
    let config: DashConfig
    var isFocused = false
    let effect: HandsEffect
    let color: Color
    let isUrgent: Bool
    @State private var start = Date()

    private var u: CGFloat { look.u }
    private var text: String { model?.handsOnAlert?.text ?? "Pose les mains sur le volant" }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { time in
            let beat = isStill ? 0 : time.date.timeIntervalSince(start) * effect.beats
            ZStack {
                if effect.draws(.full) {
                    full(beat).modifier(BlindSpotGap(model: model))
                } else {
                    if effect.draws(.edges) || effect.draws(.wave) || effect.draws(.contour) {
                        Blended(model: model) { HandsPaint(effect: effect, isUrgent: isUrgent, beat: beat, isStill: isStill) }
                    }
                    if effect.draws(.hands) { card(beat) }
                    // Le bandeau orange ou rouge se lirait mal sur sa propre couleur.
                    if config.handsOnBanner, effect.draws(.edges) || effect.draws(.wave) { message }
                }
            }
            .frame(width: Look.size.width * u, height: Look.size.height * u)
        }
    }

    // MARK: - Les mains se posent

    /// De 0, mains écartées, à 1, mains posées. Un geste toutes les deux pulsations.
    private func grip(_ beat: Double) -> Double {
        guard !isStill else { return 1 }
        let t = min(1, (beat / 2).truncatingRemainder(dividingBy: 1) * 1.9)
        return t * t * (3 - 2 * t)
    }

    /// Du côté opposé à la vitesse.
    private var cardX: CGFloat { speedX > 560 ? 158 : 842 }

    private var speedX: CGFloat {
        if isFocused { return 500 }
        if face.style.isFree { return StyleLayout(face, focused: false, turnRight: config.turnPlace == .right).center.midX }
        return face.style == .bento ? BentoLayout(face, showsStrip: true).center.midX : FaceLayout.center.x
    }

    private func card(_ beat: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: 34 * u, style: .continuous)
        return Wheel(color: color, hand: look.text, gap: look.background, grip: grip(beat))
            .opacity(0.4 + 0.6 * effect.opacity)
            .frame(width: 210 * u, height: 170 * u)
            .background(look.background, in: shape)
            .overlay { shape.strokeBorder(color, lineWidth: 4 * u) }
            .position(x: cardX * u, y: 231 * u)
    }

    // MARK: - Message

    private var messageAt: CGPoint {
        if isFocused { return CGPoint(x: 500, y: 438) }
        if face.style.isFree {
            let footer = StyleLayout(face, focused: false, turnRight: config.turnPlace == .right).footer
            return CGPoint(x: footer.x, y: footer.y)
        }
        if face.style == .bento, let strip = BentoLayout(face, showsStrip: true).strip { return CGPoint(x: strip.midX, y: strip.midY) }
        return CGPoint(x: 500, y: 422)
    }

    private var message: some View {
        Text(text).font(.system(size: 22 * u, weight: .medium)).foregroundStyle(look.text)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 18 * u)
            .frame(width: 400 * u, height: 42 * u)
            .background(look.background, in: Capsule())
            .overlay { Capsule().strokeBorder(color, lineWidth: 2 * u) }
            .position(x: messageAt.x * u, y: messageAt.y * u)
    }

    // MARK: - Plein écran

    private func full(_ beat: Double) -> some View {
        let state = (model?.now ?? FacePreview.sample(for: face, config)).state, pulse = 0.5 + 0.5 * cos(beat * 2 * .pi), ink = look.background
        return ZStack {
            // Débords compris, sans agrandir la zone qui sert de repère au reste.
            Group {
                Rectangle().fill(ink)
                Rectangle().fill(color.opacity(1 - (0.45 - 0.35 * effect.opacity) * (1 - pulse)))
            }
            .padding(-40 * u)
            Wheel(color: ink, hand: look.text, gap: color, grip: grip(beat))
                .frame(width: 400 * u, height: 290 * u)
                .position(x: 500 * u, y: 190 * u)
            Text(text).font(.system(size: 36 * u, weight: .semibold)).foregroundStyle(ink)
                .lineLimit(1).minimumScaleFactor(0.6).frame(width: 780 * u)
                .position(x: 500 * u, y: 402 * u)
            // La vitesse et la limite restent visibles.
            VStack(spacing: 0) {
                Text(state.speed.map { Reading.number($0) } ?? Reading.missing)
                    .font(.system(size: 92 * u, weight: .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .transaction { $0.animation = nil }
                Text("km/h").font(.system(size: 22 * u, weight: .medium))
            }
            .foregroundStyle(ink)
            .frame(width: 190 * u)
            .position(x: 180 * u, y: 104 * u)
            if config.showsSpeedLimit, let limit = state.speedLimit {
                LimitSign(limit: limit).environment(\.look, scaled(1.5)).position(x: 820 * u, y: 92 * u)
            }
        }
    }

    private func scaled(_ scale: CGFloat) -> Look {
        var big = look
        big.u *= scale
        return big
    }
}

/// Bords, contour et vague, à mélanger à la vue.
private struct HandsPaint: View {
    @Environment(\.look) private var look
    let effect: HandsEffect
    let isUrgent: Bool
    let beat: Double
    let isStill: Bool
    /// Déborde pour couvrir l'écran jusqu'au bord.
    private static let bleed: CGFloat = 40

    var body: some View {
        // `look` est inversé sur le panneau de Duo : la couleur suit.
        let u = look.u, color = isUrgent ? look.critical : look.warning
        Canvas { context, _ in
            context.scaleBy(x: u, y: u)
            context.translateBy(x: Self.bleed, y: Self.bleed)
            if effect.draws(.wave) { wave(context, color) }
            if effect.draws(.edges) { edges(context, color) }
            if effect.draws(.contour) { contour(context, color) }
        }
        .padding(-Self.bleed * u)
    }

    private func edges(_ context: GraphicsContext, _ color: Color) {
        var context = context
        context.opacity = effect.opacity * (0.35 + 0.65 * (0.5 + 0.5 * cos(beat * 2 * .pi)))
        let depth: CGFloat = isUrgent ? 150 : 100, w = Look.size.width, h = Look.size.height
        let all = CGRect(origin: .zero, size: Look.size).insetBy(dx: -Self.bleed, dy: -Self.bleed), reach = depth + Self.bleed
        let sides: [(CGRect, CGPoint, CGPoint)] = [
            (CGRect(x: all.minX, y: all.minY, width: reach, height: all.height), CGPoint(x: 0, y: 0), CGPoint(x: depth, y: 0)),
            (CGRect(x: w - depth, y: all.minY, width: reach, height: all.height), CGPoint(x: w, y: 0), CGPoint(x: w - depth, y: 0)),
            (CGRect(x: all.minX, y: all.minY, width: all.width, height: reach), CGPoint(x: 0, y: 0), CGPoint(x: 0, y: depth)),
            (CGRect(x: all.minX, y: h - depth, width: all.width, height: reach), CGPoint(x: 0, y: h), CGPoint(x: 0, y: h - depth)),
        ]
        for (rect, from, to) in sides {
            context.fill(Path(rect), with: .linearGradient(Gradient(colors: [color, color.opacity(0)]), startPoint: from, endPoint: to))
        }
    }

    /// Se vide des deux côtés à la fois, depuis le haut, en six pulsations. Un rythme, pas un compte à rebours.
    private func contour(_ context: GraphicsContext, _ color: Color) {
        let width: CGFloat = 16, left = isStill ? 1 : 1 - (beat / 6).truncatingRemainder(dividingBy: 1)
        for right in [true, false] {
            let line = HaloShape(right: right).path(in: CGRect(origin: .zero, size: Look.size).insetBy(dx: 5, dy: 5))
            context.stroke(line, with: .color(look.line), lineWidth: width)
            context.stroke(line.trimmedPath(from: 0, to: left), with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }

    private func wave(_ context: GraphicsContext, _ color: Color) {
        let w = Look.size.width, h = Look.size.height, height: CGFloat = isUrgent ? 175 : 105
        for (opacity, lift, pace) in [(0.4, 24.0, 2.2), (0.8, 0.0, 3.1)] {
            let path = Path { path in
                path.move(to: CGPoint(x: -Self.bleed, y: h + Self.bleed))
                for x in stride(from: -Self.bleed, through: w + Self.bleed, by: 10) {
                    let y = h - height - lift + 15 * sin(x / 105 + beat * pace) + 8 * sin(x / 48 - beat * 2.4) - 16 * sin(beat * 2 * .pi)
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                path.addLine(to: CGPoint(x: w + Self.bleed, y: h + Self.bleed))
            }
            var layer = context
            layer.opacity = opacity * effect.opacity
            layer.fill(path, with: .color(color))
        }
    }
}

/// Volant et deux mains qui viennent le saisir ; `grip` : 0 écartées, 1 posées.
private struct Wheel: View {
    let color: Color
    let hand: Color
    /// Sépare les doigts.
    let gap: Color
    let grip: Double

    var body: some View {
        Canvas { context, size in
            // Mains comprises, le dessin fait 5 rayons de large quand elles sont écartées.
            let r = min(size.width / 4.9, size.height / 2.5), middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let ring = Path(ellipseIn: CGRect(x: middle.x - r, y: middle.y - r, width: 2 * r, height: 2 * r))
            context.stroke(ring, with: .color(color), lineWidth: r * 0.18)
            let spokes = Path { path in
                path.move(to: CGPoint(x: middle.x - r, y: middle.y)); path.addLine(to: CGPoint(x: middle.x + r, y: middle.y))
                path.move(to: middle); path.addLine(to: CGPoint(x: middle.x, y: middle.y + r))
            }
            context.stroke(spokes, with: .color(color), lineWidth: r * 0.16)
            context.fill(Path(ellipseIn: CGRect(x: middle.x - r * 0.28, y: middle.y - r * 0.28, width: r * 0.56, height: r * 0.56)), with: .color(color))
            for side in [-1.0, 1.0] {
                var part = context
                part.translateBy(x: middle.x + side * r * (1 + 0.75 * (1 - grip)), y: middle.y - r * 0.08)
                part.scaleBy(x: -side * r / 118, y: r / 118)
                part.opacity = 0.45 + 0.55 * grip
                let palm = Path(roundedRect: CGRect(x: -62, y: -44, width: 42, height: 88), cornerRadius: 20)
                let fingers = (0..<4).map { Path(roundedRect: CGRect(x: -34, y: -44 + 22 * Double($0), width: 60, height: 20), cornerRadius: 10) }
                for finger in fingers {
                    part.stroke(finger, with: .color(gap), lineWidth: 5)
                    part.fill(finger, with: .color(hand))
                }
                part.fill(palm, with: .color(hand))
            }
        }
    }
}

/// Une animation par niveau de demande.
struct HandsSettings: View {
    @Bindable var model: DashModel
    let close: () -> Void
    @State private var level = Level.warning

    var body: some View {
        Form {
            section("Première demande", .warning, $model.config.handsFirst)
            section("Demande urgente", .critical, $model.config.handsUrgent)
            Section {} footer: {
                Text("Le premier niveau est orange, le second rouge. « Volant plein écran » remplace les autres choix ; la vitesse et l'angle mort restent visibles. En cas de dépassement, « Chiffres en alerte » garde la couleur du dépassement. L'écran de la voiture reste la référence.")
            }
        }
        // Reste en haut quand la page défile : chaque choix se voit aussitôt.
        .safeAreaInset(edge: .top, spacing: 0) { HandsPreview(config: model.config, level: $level) }
        // L'aperçu suit la demande qu'on est en train de régler.
        .onChange(of: model.config.handsFirst) { level = .warning }
        .onChange(of: model.config.handsUrgent) { level = .critical }
        .navigationTitle("Mains sur le volant")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, _ level: Level, _ effect: Binding<HandsEffect>) -> some View {
        Section(title) {
            ForEach(HandsEffect.Shape.allCases) { shape in
                Toggle(shape.title, isOn: effect[shape])
                    .disabled(shape != .full && effect.wrappedValue[.full])
            }
            if !effect.wrappedValue.shapes.isEmpty {
                step("Rythme", ["Lent", "Moyen", "Rapide"], effect.pace)
                step("Intensité", ["Légère", "Moyenne", "Forte"], effect.strength)
                Button("Voir pendant 8 secondes") { close(); model.previewHands(level) }
                    .accessibilityLabel("Voir la \(title.lowercased()) pendant 8 secondes")
            }
        }
    }

    private func step(_ title: String, _ names: [String], _ value: Binding<Bento.Step>) -> some View {
        Picker(title, selection: value) { ForEach(Bento.Step.allCases) { Text(Bento.Step.title(names)($0)).tag($0) } }
    }
}

/// Vue classique miniature, avec l'animation réglée.
private struct HandsPreview: View {
    @Environment(\.colorScheme) private var scheme
    let config: DashConfig
    @Binding var level: Level

    private static let width: CGFloat = 330

    private var face: Face {
        var face = config.faces.first { $0.style == .classic } ?? .daily
        face.center = .speed
        return face
    }

    var body: some View {
        let look = Look(u: Self.width / Look.size.width, dark: scheme == .dark, mode: config.colorMode, accent: config.accent)
        let effect = config.hands(level), shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        HStack(spacing: 20) {
            ZStack {
                FacePreview(face: face, config: config, width: Self.width)
                    .environment(\.handsBeat, effect.flatMap { $0.draws(.digits) ? HandsBeat(level: level, beats: $0.beats) : nil })
                if let effect, let color = look.color(level) {
                    HandsDrawing(model: nil, face: face, config: config, effect: effect, color: color, isUrgent: level == .critical).id(level)
                }
                if config.handsOnBanner, let color = look.color(level), ![.edges, .wave, .full].contains(where: { effect?.draws($0) == true }) {
                    BentoMessage(text: "Pose les mains sur le volant", color: color).frame(width: 400 * look.u)
                        .background(look.background)
                        .position(x: 500 * look.u, y: 422 * look.u)
                }
            }
            .environment(\.look, look)
            .frame(width: Self.width, height: Look.size.height * look.u)
            .compositingGroup()
            .clipShape(shape)
            .overlay { shape.strokeBorder(look.line, lineWidth: 1) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Aperçu des réglages")
            Picker("Demande à montrer", selection: $level) {
                Text("Première").tag(Level.warning)
                Text("Urgente").tag(Level.critical)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 240)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}
