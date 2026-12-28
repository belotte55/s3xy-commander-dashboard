import SwiftUI
import DashCore

struct SignalArrow: View {
    @Environment(\.look) private var look
    let left: Bool
    let signal: CarState.Signal

    var body: some View {
        Image(systemName: left ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill").font(.system(size: 24 * look.u))
            .foregroundStyle(signal == .lit ? (look.onColor ? look.text : look.color(.teal as Accent)) : look.line)
            .accessibilityHidden(signal == .off)
    }
}

struct LimitSign: View {
    @Environment(\.look) private var look
    let limit: Int

    var body: some View {
        Text("\(limit)").font(.system(size: 21 * look.u, weight: .bold)).foregroundStyle(.black)
            .frame(width: 48 * look.u, height: 48 * look.u)
            .background(.white, in: Circle())
            .overlay(Circle().strokeBorder(Color(hex: 0xC8102E), lineWidth: 5 * look.u))
            .accessibilityLabel("Limitation \(limit)")
    }
}

struct GearRow: View {
    @Environment(\.look) private var look
    let gear: String?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(["P", "R", "N", "D"], id: \.self) { name in
                Text(name)
                    .font(.system(size: 23 * look.u, weight: name == gear ? .semibold : .regular))
                    .foregroundStyle(name == gear ? look.text : look.onColor ? look.text.opacity(0.4) : look.line)
                    .frame(width: 36 * look.u)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rapport")
        .accessibilityValue(gear ?? "inconnu")
    }
}

extension Snapshot {
    /// La plus grave des deux : alerte choisie, ou dépassement de la limitation.
    func speedLevel(_ config: DashConfig) -> Level {
        let levels = [level(metric: .speed), config.overspeed(state)]
        return levels.contains(.critical) ? .critical : levels.contains(.warning) ? .warning : .normal
    }
}

/// Une info en texte : titre et valeur, l'un sous l'autre ou sur une ligne.
struct TextCell: View {
    @Environment(\.look) private var look
    let placed: Placed
    let now: Snapshot
    let face: Face
    var isEditing = false

    private var u: CGFloat { look.u }
    private var item: Complication { placed.item }

    /// Dans un coin, même présentation que les jauges voisines : valeur puis titre.
    private var isCorner: Bool { placed.id.place == .corner }

    private var alignment: HorizontalAlignment {
        if isCorner { return placed.id.index == 0 ? .leading : .trailing }
        switch face.style {
        case .halo: return placed.id.index % 2 == 0 ? .leading : .trailing
        case .city: return .center
        case .ribbon: return placed.id.index < (face.textCount + 1) / 2 ? .leading : .trailing
        default: return .leading
        }
    }

    var body: some View {
        Group {
            if item == .blank {
                if isEditing { Caption("Vide") } else { Color.clear }
            } else if isCorner {
                VStack(alignment: alignment, spacing: 0) { value; Caption(title) }
            } else if face.style == .poster {
                HStack(spacing: 10 * u) {
                    Caption(title)
                    Spacer(minLength: 0)
                    value.layoutPriority(1)
                }
            } else {
                VStack(alignment: alignment, spacing: 1 * u) { Caption(title); value }
            }
        }
        .frame(width: placed.rect.width * u, height: placed.rect.height * u, alignment: Alignment(horizontal: alignment, vertical: .center))
        .overlay(alignment: .bottom) {
            if face.style == .poster, face.options.showsLines, placed.id.index < face.textCount - 1 {
                Rectangle().fill(look.line).frame(height: 1.5 * u)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        guard item == .nextTurn else {
            let title = item.title(now)
            return isCorner && title == item.title ? item.shortTitle : title
        }
        return now.turn.map { $0.road.isEmpty ? $0.maneuver.title : $0.road } ?? item.title
    }

    @ViewBuilder private var value: some View {
        switch item {
        case .clock:
            TimelineView(.everyMinute) { text($0.date.formatted(.dateTime.hour().minute())) }
        case .nextTurn:
            HStack(spacing: 6 * u) {
                arrow
                text(now.turn?.distanceText ?? Reading.missing)
            }
        case .turnDistance where isCorner:
            HStack(spacing: 5 * u) {
                arrow
                ValueText(reading: item.reading(now), size: points)
            }
        default: ValueText(reading: item.reading(now), size: points, level: now.level(item))
        }
    }

    private var points: CGFloat { isCorner ? 28 : 32 }

    @ViewBuilder private var arrow: some View {
        if let turn = now.turn {
            Image(systemName: turn.maneuver.symbol).font(.system(size: points * 0.75 * u, weight: .semibold)).foregroundStyle(look.color(.trip))
        }
    }

    private func text(_ string: String) -> some View {
        Text(string).font(.system(size: points * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// Décor et vitesse des styles Halo, Ruban, Affiche, Duo et Ville, sur tout l'écran.
struct StyleCanvas: View {
    @Environment(\.look) private var look
    let face: Face
    let layout: StyleLayout
    let now: Snapshot
    let config: DashConfig
    let item: CenterItem
    var showsContent = true
    var isEditing = false
    /// Virage affiché à la place des infos : la jauge à part s'efface aussi.
    var hidesGauge = false

    private var u: CGFloat { look.u }
    private var state: CarState { now.state }
    private var options: StyleOptions { face.options }
    private var showsLamps: Bool { config.lampPlace != .hidden }
    private var level: Level { now.speedLevel(config) }

    var body: some View {
        ZStack {
            switch face.style {
            case .classic, .bento: EmptyView()
            case .halo: halo
            case .ribbon: if showsSpeed { ribbon } else { centerView }
            case .poster: poster
            case .duo: duo
            case .city: city
            }
        }
        .frame(width: Look.size.width * u, height: Look.size.height * u)
        .allowsHitTesting(false)
    }

    private var draws: Bool { showsContent && !isEditing }
    private var showsSpeed: Bool { draws && item == .speed }

    private func at<V: View>(_ x: CGFloat, _ y: CGFloat, _ view: V) -> some View { view.position(x: x * u, y: y * u) }

    /// Contenu du cercle, agrandi pour remplir la zone.
    @ViewBuilder private var centerView: some View {
        if draws {
            let size = layout.center.size
            let scale = min((size.height - 16) / (showsLamps ? 266 : 234), size.width / 320)
            CenterView(face: face, now: now, config: config, item: item, showsLamps: showsLamps)
                .modifier(Scaled(scale: scale))
                .position(x: layout.center.midX * u, y: (layout.center.midY + (showsLamps ? -9 : 7) * scale) * u)
        }
    }

    // MARK: - Halo

    @ViewBuilder private var halo: some View {
        let thick = options.gaugeThickness, color = gaugeColor
        HaloShape(right: true).stroke(look.line, lineWidth: 3 * u)
        HaloShape(right: false).stroke(look.line, lineWidth: 3 * u)
        if draws {
            if face.ring == .battery {
                let fraction = Complication.battery.reading(now).fraction ?? 0
                // Tour complet : une moitié après l'autre, dans le sens des aiguilles d'une montre.
                HaloShape(right: false).trim(from: 0, to: min(1, fraction * 2)).stroke(color, style: stroke(thick))
                if fraction > 0.5 { HaloShape(right: true).trim(from: 2 - 2 * fraction, to: 1).stroke(color, style: stroke(thick)) }
            } else if face.ring == .power {
                let power = state.power ?? 0
                HaloShape(right: power >= 0).trim(from: 0, to: PowerScale.fraction(power)).stroke(color, style: stroke(thick))
                    .animation(.linear(duration: 0.12), value: power)
                at(500, 455, Capsule().fill(look.text).frame(width: 4 * u, height: 18 * u))
            }
        }
        centerView
    }

    private func stroke(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width * u, lineCap: .round) }

    private var gaugeColor: Color {
        if face.ring == .battery { return look.color(now.level(.battery)) ?? look.color(.energy) }
        return look.color((state.power ?? 0) < 0 ? .energy : .power)
    }

    // MARK: - Ville

    @ViewBuilder private var city: some View {
        centerView
        if showsContent {
            Group {
                if let rect = layout.map {
                    CityMap(now: now, options: options, tiles: face.tiles, size: rect.size).position(x: rect.midX * u, y: rect.midY * u)
                }
                if let rect = layout.guide {
                    CityGuide(now: now, options: options, size: rect.size).position(x: rect.midX * u, y: rect.midY * u)
                }
            }
            // En édition, les réglages du tracé se voient tout de suite.
            .opacity(isEditing ? 0.6 : 1)
        }
    }

    // MARK: - Ruban

    @ViewBuilder private var ribbon: some View {
        let limit = config.showsSpeedLimit ? state.speedLimit : nil
        at(300, 118, SignalArrow(left: true, signal: state.left))
        at(700, 118, SignalArrow(left: false, signal: state.right))
        at(500, 118, digits(options.speed.points * 1.12))
        at(700, 168, Caption("km/h"))
        at(500, 212, Image(systemName: "arrowtriangle.down.fill").font(.system(size: 20 * u)).foregroundStyle(look.text))
        Ribbon(speed: state.speed ?? 0, limit: limit, config: config, span: options.span.speeds,
               showsZones: options.showsZones, thickness: options.gaugeThickness, look: look)
            .animation(.linear(duration: 0.12), value: state.speed)
        if showsLamps { at(500, 350, LampRow(lit: state.lamps, config: config, width: 156)) }
        at(500, 390, GearRow(gear: state.gear))
    }

    // MARK: - Affiche

    @ViewBuilder private var poster: some View {
        let zone = layout.center, isRight = options.place == .right && layout.gauge != nil
        if showsSpeed {
            let size: CGFloat = options.speed == .standard ? 300 : options.speed == .large ? 350 : 400
            digits(size, scales: true)
                .frame(width: zone.width * u, height: 330 * u)
                .position(x: zone.midX * u, y: 196 * u)
            at(zone.minX + 84, 402, GearRow(gear: state.gear))
            at(zone.minX + 188, 402, Caption("km/h"))
            at(zone.minX + 246, 402, SignalArrow(left: true, signal: state.left))
            at(zone.minX + 288, 402, SignalArrow(left: false, signal: state.right))
            if showsLamps { at(zone.minX + 400, 402, LampRow(lit: state.lamps, config: config, width: 156)) }
            if config.showsSpeedLimit, let limit = state.speedLimit {
                at(layout.gauge.map { $0.midX } ?? zone.maxX + 50, 66, LimitSign(limit: limit))
            }
        } else { centerView }
        if let rect = layout.gauge, face.ring != .none, draws {
            LineGauge(face: face, now: now, target: config.chargeTarget, thickness: options.gaugeThickness)
                .frame(width: rect.height * u, height: rect.width * u)
                .rotationEffect(.degrees(-90))
                .position(x: rect.midX * u, y: rect.midY * u)
                .accessibilityHidden(isRight)
        }
    }

    private func digits(_ size: CGFloat, scales: Bool = false) -> some View {
        SpeedDigits(speed: state.speed, size: size * u, kerning: -0.035 * size * u, level: level, scales: scales)
    }

    // MARK: - Duo

    @ViewBuilder private var duo: some View {
        let reacts = options.reacts && draws && level != .normal
        let hue = reacts ? look.color(level)! : options.panel.accent.map { look.color($0) } ?? look.text
        let soft = options.isSoft && !reacts
        if let panel = layout.panel {
            // Le panneau s'écarte du bord pour laisser voir l'alerte d'angle mort.
            let left = panel.minX == 0 ? (config.showsBlindSpot && state.blindLeft ? 44 : -40) : panel.minX
            let right = panel.maxX == 1000 ? (config.showsBlindSpot && state.blindRight ? 956 : 1040) : panel.maxX
            Rectangle().fill(isEditing || !showsContent ? look.tile : soft ? hue.opacity(look.dark ? 0.3 : 0.2) : hue)
                .frame(width: (right - left) * u, height: 543 * u)
                .position(x: (left + right) / 2 * u, y: 231 * u)
                .animation(.easeOut(duration: 0.25), value: level)
        }
        centerView.environment(\.look, panelLook(soft: soft, plain: reacts))
        if let rect = layout.gauge, draws, !hidesGauge {
            LineGauge(face: face, now: now, target: config.chargeTarget, thickness: options.gaugeThickness)
                .frame(width: rect.width * u, height: rect.height * u)
                .position(x: rect.midX * u, y: rect.midY * u)
        }
    }

    /// Texte inversé sur un fond plein ; sur un panneau d'alerte, la vitesse ne reprend pas la même couleur que le fond.
    private func panelLook(soft: Bool, plain: Bool) -> Look {
        var inner = look
        if !soft { inner.dark.toggle() }
        inner.mode = .mono; inner.onColor = true; inner.hidesLevels = plain
        return inner
    }
}

/// Agrandit un contenu dessiné sur la grille, avec les couleurs de l'endroit.
private struct Scaled: ViewModifier {
    @Environment(\.look) private var look
    let scale: CGFloat
    func body(content: Content) -> some View {
        var big = look
        big.u *= scale
        return content.environment(\.look, big)
    }
}

/// Moitié du tour de l'écran, du milieu du bas au milieu du haut.
struct HaloShape: Shape {
    let right: Bool

    func path(in rect: CGRect) -> Path {
        let u = rect.width / Look.size.width, r = rect.insetBy(dx: 7 * u, dy: 7 * u), radius = 56 * u
        let side = right ? r.maxX : r.minX
        return Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.maxY))
            p.addArc(tangent1End: CGPoint(x: side, y: r.maxY), tangent2End: CGPoint(x: side, y: r.midY), radius: radius)
            p.addArc(tangent1End: CGPoint(x: side, y: r.minY), tangent2End: CGPoint(x: r.midX, y: r.minY), radius: radius)
            p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        }
    }
}

/// Vitesses qui défilent sous un repère fixe. `Animatable` : le défilement reste fluide entre deux mesures.
struct Ribbon: View, Animatable {
    var speed: Double
    let limit: Int?
    let config: DashConfig
    let span: Double
    let showsZones: Bool
    let thickness: Double
    let look: Look

    var animatableData: Double {
        get { speed }
        set { speed = newValue }
    }

    private static let edges = (left: 84.0, right: 916.0)

    private func x(_ value: Double) -> Double {
        500 + (value - speed) * (Self.edges.right - Self.edges.left) / span
    }

    var body: some View {
        let u = look.u, first = max(0, Int((speed - span / 2) / 10) * 10), last = Int((speed + span / 2) / 10) * 10
        ZStack {
            Canvas { context, _ in
                func line(_ from: Double, _ to: Double, _ color: Color) {
                    let a = min(max(from, Self.edges.left), Self.edges.right), b = min(max(to, Self.edges.left), Self.edges.right)
                    guard b > a else { return }
                    context.fill(Path(CGRect(x: a * u, y: (238 - thickness / 2) * u, width: (b - a) * u, height: thickness * u)), with: .color(color))
                }
                line(x(0), Self.edges.right, look.line)
                if showsZones, let limit {
                    let red = config.redOver.isOn ? x(config.redOver.speed(limit: limit)) : Self.edges.right
                    if config.orangeOver.isOn { line(x(config.orangeOver.speed(limit: limit)), red, look.warning) }
                    if config.redOver.isOn { line(red, Self.edges.right, look.critical) }
                }
                for value in stride(from: first, through: max(first, last), by: 10) {
                    let at = x(Double(value))
                    context.fill(Path(CGRect(x: (at - 1) * u, y: 254 * u, width: 2 * u, height: 16 * u)), with: .color(look.muted))
                    // Le panneau prend la place du chiffre voisin.
                    if let limit, abs(Double(value - limit)) * 832 / span < 44 { continue }
                    context.draw(Text("\(value)").font(.system(size: 23 * u, weight: .medium)).foregroundStyle(look.text),
                                 at: CGPoint(x: at * u, y: 292 * u))
                }
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0.08), .init(color: .black, location: 0.3),
                                         .init(color: .black, location: 0.7), .init(color: .clear, location: 0.92)],
                                 startPoint: .leading, endPoint: .trailing))
            .accessibilityHidden(true)
            if let limit {
                // Hors du ruban, le panneau reste au bord.
                LimitSign(limit: limit).environment(\.look, look)
                    .position(x: min(max(x(Double(limit)), 108), 892) * u, y: 296 * u)
                    // Déjà recalculé à chaque image : une animation de plus le ferait traîner.
                    .transaction { $0.animation = nil }
            }
        }
    }
}
