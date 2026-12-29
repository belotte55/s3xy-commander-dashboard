import SwiftUI
import DashCore

/// Animation posée sur la vue affichée quand le régulateur ou la conduite auto est en marche.
struct AssistOverlay: View {
    @Environment(\.look) private var look
    let model: DashModel

    var body: some View {
        let face = model.face, shown = model.isEditing || model.showsOverview || !face.showsAssist ? nil : model.assist
        ZStack {
            if let shown, !model.config.effect(shown).shapes.isEmpty {
                Blended(model: model) {
                    AssistDrawing(model: model, effect: model.config.effect(shown), isHalo: model.face.style == .halo)
                }
                .id(shown)
                .transition(.opacity)
            }
        }
        .frame(width: Look.size.width * look.u, height: Look.size.height * look.u)
        .animation(.easeInOut(duration: 0.5), value: shown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Mélange un dessin à la vue. Sur fond noir le texte blanc reste blanc, sur fond blanc le texte noir reste noir.
struct Blended<Content: View>: View {
    @Environment(\.look) private var look
    /// `nil` pour un aperçu classique : pas de panneau, pas d'alerte d'angle mort.
    let model: DashModel?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let panel { split(panel) } else { drawing() }
    }

    /// Les masques viennent avant le mélange : posés après, ils l'isoleraient de la vue et le texte serait teinté.
    private func drawing(inverted: Bool = false, in zone: CGRect? = nil) -> some View {
        var inner = look
        if inverted { inner.dark.toggle() }
        return content()
            .environment(\.look, inner)
            .modifier(BlindSpotGap(model: model))
            .mask { if let zone { Path(zone) } else { Rectangle().padding(-40 * look.u) } }
            .compositingGroup()
            .blendMode(inner.dark ? .screen : .multiply)
    }

    /// Panneau plein de Duo : son texte est inversé, le mélange aussi.
    private var panel: CGRect? {
        guard let model else { return nil }
        let face = model.face
        guard face.style == .duo, !face.options.isSoft else { return nil }
        return StyleLayout(face, focused: model.focused, turnRight: model.config.turnPlace == .right).panel
    }

    private func split(_ panel: CGRect) -> some View {
        let u = look.u, right = panel.minX > 0
        // Déborde côté écran, pour couvrir aussi le bord.
        let zone = CGRect(x: (right ? panel.minX : -40) * u, y: -40 * u, width: (panel.width + 40) * u, height: 543 * u)
        let rest = CGRect(x: (right ? -40 : panel.maxX) * u, y: -40 * u, width: (1040 - panel.width) * u, height: 543 * u)
        return ZStack {
            drawing(in: rest)
            drawing(inverted: true, in: zone)
        }
    }
}

/// L'alerte d'angle mort garde son bord pour elle.
struct BlindSpotGap: ViewModifier {
    @Environment(\.look) private var look
    let model: DashModel?

    func body(content: Content) -> some View {
        let isOn = model?.config.showsBlindSpot == true, left = isOn && model?.now.state.blindLeft == true, right = isOn && model?.now.state.blindRight == true
        content.mask {
            HStack(spacing: 0) {
                Color.black.opacity(left ? 0 : 1).frame(width: 150 * look.u)
                Color.black
                Color.black.opacity(right ? 0 : 1).frame(width: 150 * look.u)
            }
            .padding(-40 * look.u)
        }
    }
}

private struct AssistDrawing: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var isStill
    let model: DashModel
    let effect: AssistEffect
    let isHalo: Bool
    @State private var clock = AssistClock()

    var body: some View {
        let state = model.now.state, config = model.config
        // La demande de la voiture passe avant la décoration.
        let alert = config.assistWarns ? look.color(model.now.handsOnLevel) : nil
        // Le contour de l'alerte prend la place de celui de l'aide.
        let hands = config.hands(model.hands), shapes = [AssistEffect.Shape.road, .lane, .contour].filter {
            effect[$0] && !($0 == .contour && hands?.draws(.contour) == true)
        }
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { time in
            let _ = clock.advance(to: time.date, rate: effect.rate(speed: model.isPreviewingAssist ? nil : state.speed))
            let phase = clock.phase
            Canvas { context, _ in
                let paint = AssistPaint(effect: effect, look: look, alert: alert, phase: phase)
                // La route d'abord, le contour par-dessus.
                for shape in shapes {
                    // Sur le calque entier, pas trait par trait : les raccords se verraient.
                    var whole = context
                    whole.opacity = alert == nil || shape == .road ? effect.opacity(shape) : 1
                    whole.drawLayer { layer in
                        switch shape {
                        case .contour: contour(layer, paint)
                        case .road: road(layer, paint)
                        case .lane: lane(layer, paint)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Contour

    private func contour(_ context: GraphicsContext, _ paint: AssistPaint) {
        // En Halo, la jauge occupe déjà le bord : le contour se glisse entre elle et la ligne du bas.
        let u = look.u, width = (isHalo ? min(9, effect.width) : effect.width) * u
        let inset = (isHalo ? 15 : 5) * u + width / 2
        let rect = CGRect(origin: .zero, size: CGSize(width: Look.size.width * u, height: Look.size.height * u)).insetBy(dx: inset, dy: inset)
        let line = Path(roundedRect: rect, cornerRadius: (isHalo ? 44 : 58) * u, style: .circular)
        let count = effect.isDashed ? 60 : 160, part = effect.isDashed ? 0.62 : 1.15
        for i in 0..<count {
            let from = Double(i) / Double(count), to = min(1, from + part / Double(count))
            context.stroke(line.trimmedPath(from: from, to: to), with: .color(paint.color(from * 2 - paint.phase)),
                           style: StrokeStyle(lineWidth: width, lineCap: effect.isDashed ? .round : .butt))
        }
    }

    // MARK: - Route et voie

    private static let horizon = 150.0

    /// Bord de la route, du point de fuite vers le bas ; `t` de 0 à 1.
    private func edge(_ t: Double) -> (y: Double, half: Double) {
        (Self.horizon + (Look.size.height + 10 - Self.horizon) * t, 16 + 470 * t)
    }

    /// Distance vue en perspective : les couleurs se resserrent au loin.
    private func depth(_ t: Double) -> Double { 0.55 / (t + 0.12) }

    private func road(_ context: GraphicsContext, _ paint: AssistPaint) {
        let u = look.u, count = 90
        for i in 0..<count {
            let a = Double(i) / Double(count), b = Double(i + 1) / Double(count)
            let at = depth(a) + paint.phase
            if effect.isDashed, (at * 6 - floor(at * 6)) > 0.6 { continue }
            let p = edge(a), q = edge(b)
            let slice = Path { path in
                path.move(to: CGPoint(x: (500 - p.half) * u, y: p.y * u))
                path.addLine(to: CGPoint(x: (500 + p.half) * u, y: p.y * u))
                path.addLine(to: CGPoint(x: (500 + q.half) * u, y: q.y * u))
                path.addLine(to: CGPoint(x: (500 - q.half) * u, y: q.y * u))
                path.closeSubpath()
            }
            // Le lointain se fond dans la vue.
            context.fill(slice, with: .color(paint.color(at, min(1, a * 3))), style: FillStyle(antialiased: false))
        }
    }

    private func lane(_ context: GraphicsContext, _ paint: AssistPaint) {
        let u = look.u, count = 120
        for i in 0..<count {
            let a = Double(i) / Double(count), b = Double(i + 1) / Double(count), at = depth(a) + paint.phase
            if effect.isDashed, (at * 6 - floor(at * 6)) > 0.6 { continue }
            let p = edge(a), q = edge(b), w = effect.width * (0.35 + 2.2 * a), v = effect.width * (0.35 + 2.2 * b)
            for side in [-1.0, 1.0] {
                let slice = Path { path in
                    path.move(to: CGPoint(x: (500 + side * p.half - w) * u, y: p.y * u))
                    path.addLine(to: CGPoint(x: (500 + side * p.half + w) * u, y: p.y * u))
                    path.addLine(to: CGPoint(x: (500 + side * q.half + v) * u, y: q.y * u))
                    path.addLine(to: CGPoint(x: (500 + side * q.half - v) * u, y: q.y * u))
                    path.closeSubpath()
                }
                context.fill(slice, with: .color(paint.color(at, min(1, a * 4))), style: FillStyle(antialiased: false))
            }
        }
    }
}

/// Couleurs de l'aide, qui défilent avec `phase`.
struct AssistPaint {
    let effect: AssistEffect, look: Look, alert: Color?, phase: Double
    private let hue: Color.Resolved

    init(effect: AssistEffect, look: Look, alert: Color?, phase: Double) {
        self.effect = effect; self.look = look; self.alert = alert; self.phase = phase
        hue = (alert ?? effect.hue.accent.map { look.color($0) } ?? look.text).resolve(in: EnvironmentValues())
    }

    private static let night: [(Double, Double, Double)] = [(240, 120, 110), (245, 165, 45), (150, 205, 85), (75, 210, 165), (110, 175, 245), (180, 150, 245)]
    private static let day: [(Double, Double, Double)] = [(225, 80, 65), (225, 135, 15), (95, 160, 35), (15, 155, 115), (40, 120, 215), (120, 85, 215)]

    /// Couleur opaque, fondue vers le noir ou le blanc que le mélange fait disparaître : pas de raccords visibles.
    /// - Parameter at: place le long du dessin, en tours de couleurs.
    func color(_ at: Double, _ strength: Double = 1) -> Color {
        let t = at - floor(at)
        if effect.hue == .rainbow, alert == nil {
            let all = look.dark ? Self.night : Self.day, x = t * Double(all.count), i = Int(x) % all.count, f = x - floor(x)
            let a = all[i], b = all[(i + 1) % all.count]
            return faded((a.0 + (b.0 - a.0) * f) / 255, (a.1 + (b.1 - a.1) * f) / 255, (a.2 + (b.2 - a.2) * f) / 255, strength)
        }
        // Une seule couleur : c'est la lumière qui avance.
        return faded(Double(hue.red), Double(hue.green), Double(hue.blue), strength * (0.3 + 0.7 * (0.5 + 0.5 * cos(t * 2 * .pi))))
    }

    /// Chiffres : la couleur ne s'éteint jamais, elle va vers celle du texte.
    func digit(_ x: Double) -> Color {
        if effect.hue == .rainbow { return color(x * 0.8 - phase) }
        let base = look.dark ? 1.0 : 0.07, k = 0.35 + 0.65 * (0.5 + 0.5 * cos((x - phase) * 2 * .pi))
        return Color(red: base + (Double(hue.red) - base) * k, green: base + (Double(hue.green) - base) * k, blue: base + (Double(hue.blue) - base) * k)
    }

    /// Couleur franche, qui ne s'éteint pas.
    func solid(_ at: Double) -> Color {
        effect.hue == .rainbow && alert == nil ? color(at) : Color(red: Double(hue.red), green: Double(hue.green), blue: Double(hue.blue))
    }

    /// Flammes : décalées des chiffres, pour s'en détacher.
    func flame(_ x: Double) -> Color {
        solid(x * 0.8 - phase + 0.18)
    }

    private func faded(_ red: Double, _ green: Double, _ blue: Double, _ k: Double) -> Color {
        let base = look.dark ? 0.0 : 1.0
        return Color(red: base + (red - base) * k, green: base + (green - base) * k, blue: base + (blue - base) * k)
    }
}

/// Réglages de l'animation, séparés pour chaque aide.
struct AssistSettings: View {
    @Bindable var model: DashModel
    let close: () -> Void

    var body: some View {
        Form {
            section(.cruise, $model.config.cruiseEffect)
            section(.auto, $model.config.autoEffect)
            Section {
                Toggle("Orange ou rouge si la voiture demande les mains", isOn: $model.config.assistWarns)
            } footer: {
                Text("Au-delà de la limitation, la vitesse et ses flammes restent orange ou rouges. Chaque vue peut aussi s'en passer : appui long, Disposition, « Animation d'aide à la conduite ». L'angle mort garde toujours son bord de l'écran.")
            }
            Section {
                AssistCodeRow(model: model)
                codes(.cruise)
                codes(.auto)
            } header: { Text("Reconnaître l'aide en marche") } footer: {
                Text("La voiture envoie un numéro, pas un nom. Active une aide en roulant, fais lire le code reçu par un passager, puis coche-le ici à l'arrêt. Il est aussi noté dans le journal. Tant qu'aucun code n'est coché pour le régulateur, son animation ne se déclenche pas.")
            }
        }
        .navigationTitle("Aides à la conduite")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ assist: Assist, _ effect: Binding<AssistEffect>) -> some View {
        Section(assist.title) {
            ForEach(AssistEffect.Shape.allCases) { Toggle($0.title, isOn: effect[$0]) }
            choice("Chiffres de la vitesse", effect.fill, AssistEffect.Fill.allCases, \.title)
            LabeledContent("Autour des chiffres") {
                Menu(effect.wrappedValue.decors.isEmpty ? "Rien" : effect.wrappedValue.decors.map(\.title).joined(separator: ", ")) {
                    ForEach(AssistEffect.Decor.allCases) { Toggle($0.title, isOn: effect[$0]) }
                        .menuActionDismissBehavior(.disabled)
                }
            }
            choice("Flammes sur la vitesse", effect.flames, AssistEffect.Flames.allCases, \.title)
            if !effect.wrappedValue.isEmpty {
                choice("Couleur", effect.hue, AssistEffect.Hue.allCases, \.title)
                step("Intensité", ["Légère", "Moyenne", "Forte"], effect.strength)
                if effect.wrappedValue[.contour] || effect.wrappedValue[.lane] { step("Épaisseur", ["Fine", "Moyenne", "Épaisse"], effect.thickness) }
                step("Vitesse de défilement", ["Lente", "Moyenne", "Rapide"], effect.pace)
                Toggle("Plus rapide quand la voiture accélère", isOn: effect.followsSpeed)
                if !effect.wrappedValue.shapes.isEmpty { Toggle("En traits séparés", isOn: effect.isDashed) }
                Button("Voir pendant 8 secondes") { close(); model.previewAssist(assist) }
            }
        }
    }

    private func codes(_ assist: Assist) -> some View {
        let all = model.config.codes(assist)
        return LabeledContent(assist.title) {
            Menu(all.isEmpty ? "Aucun code" : all.map(String.init).joined(separator: ", ")) {
                ForEach(DashConfig.assistCodes, id: \.self) { code in
                    Toggle("Code \(code)", isOn: Binding(get: { model.config.codes(assist).contains(code) },
                                                       set: { model.config.setCode(code, assist, $0) }))
                }
                .menuActionDismissBehavior(.disabled)
            }
        }
    }

    private func choice<T: Hashable & Identifiable>(_ title: String, _ value: Binding<T>, _ all: [T], _ name: KeyPath<T, String>) -> some View {
        Picker(title, selection: value) { ForEach(all) { Text($0[keyPath: name]).tag($0) } }
    }

    private func step(_ title: String, _ names: [String], _ value: Binding<Bento.Step>) -> some View {
        Picker(title, selection: value) { ForEach(Bento.Step.allCases) { Text(Bento.Step.title(names)($0)).tag($0) } }
    }
}

/// À part : cette ligne change en direct, les menus d'à côté ne doivent pas être reconstruits.
private struct AssistCodeRow: View {
    let model: DashModel
    var body: some View { LabeledContent("Code reçu", value: model.now.state.autopilot.map(String.init) ?? Reading.missing) }
}
