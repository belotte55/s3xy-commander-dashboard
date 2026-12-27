import SwiftUI
import DashCore

/// Le cercle central : anneau de puissance et contenu au choix.
struct CenterView: View {
    @Environment(\.look) private var look
    let face: Face
    let now: Snapshot
    let config: DashConfig
    let item: CenterItem
    var showsContent = true
    var showsLamps = false

    static let radius: CGFloat = 154
    private var u: CGFloat { look.u }
    private var state: CarState { now.state }

    var body: some View {
        ZStack {
            if face.style == .classic { ring }
            if showsContent { content.allowsHitTesting(false) }
        }
        .frame(width: 2 * Self.radius * u, height: 2 * Self.radius * u)
    }

    // MARK: - Anneau

    private static let marks: [Double] = [10, 50, 100, 200, -10, -50]

    @ViewBuilder private var ring: some View {
        switch face.ring {
        case .power: powerRing
        case .battery: batteryRing
        case .none: Circle().stroke(look.line, lineWidth: 2 * u).accessibilityHidden(true)
        }
    }

    /// Tour complet = 100 %, depuis le bas. Le repère marque l'objectif de charge.
    private var batteryRing: some View {
        let fraction = Complication.battery.reading(now).fraction
        return ZStack {
            Circle().stroke(look.line, lineWidth: 2 * u)
            Arc(start: 90, sweep: 359.9 * max(0.005, fraction ?? 0))
                .stroke(look.color(now.level(.battery)) ?? look.color(.energy),
                        style: StrokeStyle(lineWidth: 8 * u, lineCap: .round))
                .opacity(fraction == nil ? 0 : 1)
                .animation(.linear(duration: 0.3), value: fraction)
            Capsule().fill(look.text).frame(width: 4 * u, height: 26 * u)
                .offset(y: Self.radius * u)
                .rotationEffect(.degrees(Double(config.chargeTarget) * 3.6))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var powerRing: some View {
        let power = state.power ?? 0
        return ZStack {
            Circle().stroke(look.line, lineWidth: 2 * u)
            // Repères : 10, 50, 100 et 200 kW à droite, 10 et 50 kW en récupération à gauche.
            ForEach(Self.marks, id: \.self) { mark in
                Rectangle().fill(look.line).frame(width: 2 * u, height: 9 * u)
                    .offset(y: (Self.radius - 9) * u)
                    .rotationEffect(.degrees((mark < 0 ? 1 : -1) * PowerScale.fraction(mark) * 170))
            }
            Arc(start: 90, sweep: (power < 0 ? 1 : -1) * PowerScale.fraction(power) * 170)
                .stroke(look.color(power < 0 ? .energy : .power), style: StrokeStyle(lineWidth: 7 * u, lineCap: .round))
                .opacity(state.power == nil ? 0 : 1)
                .animation(.linear(duration: 0.12), value: power)
            Rectangle().fill(look.muted).frame(width: 2 * u, height: 14 * u).offset(y: Self.radius * u)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Contenu

    @ViewBuilder private var content: some View {
        ZStack {
            switch item {
            case .speed: speed
            case .trip:
                let t = now.trip
                block("Trajet", Reading.number(t.distance, 1), "km", [
                    ("Durée", Reading.minutes(t.duration)), ("Énergie", "\(Reading.number(t.energy, 1)) kWh"),
                    ("Moyenne", t.consumption.map { "\(Reading.number($0, 1)) kWh/100" }),
                ])
            case .battery:
                block("Batterie", state.soc.map { Reading.number($0) }, "%", [
                    ("Autonomie", state.range.map { "\(Reading.number($0)) km" }),
                    ("Énergie", state.usableEnergy.map { "\(Reading.number($0, 1)) kWh" }),
                ])
            case .charge:
                block("Charge", state.power.map { Reading.number(max(0, -$0)) }, "kW", [
                    ("Batterie", state.soc.map { "\(Reading.number($0)) %" }),
                    ("Ajouté", "\(Reading.number(now.charge.energy, 1)) kWh"),
                    ("\(config.chargeTarget) % dans", ChargeSession.minutes(to: target, state).map { $0 == 0 ? "atteint" : Reading.minutes($0 * 60) }),
                ])
            case .chargeLevel: chargeLevel
            case .clock:
                TimelineView(.everyMinute) { context in
                    VStack(spacing: 4 * u) {
                        Text(context.date, format: .dateTime.hour().minute())
                            .font(.system(size: 78 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                        Caption(context.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    }
                }
                .offset(y: -12 * u)
            }
            GearRow(gear: state.gear).offset(y: 98 * u)
            if showsLamps { LampRow(lit: state.lamps, config: config, width: 156).offset(y: 126 * u) }
        }
    }

    private var target: Double { Double(config.chargeTarget) }

    private var chargeLevel: some View {
        VStack(spacing: 2 * u) {
            (Text(state.soc.map { Reading.number($0) } ?? Reading.missing).font(.system(size: 92 * u, weight: .medium))
             + Text(" %").font(.system(size: 36 * u))).monospacedDigit().foregroundStyle(look.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            if let power = state.power, power < -0.1 {
                ValueText(reading: Complication.charge.reading(now), size: 32)
                Caption(chargeEnd)
            } else {
                Caption("Pas de charge en cours")
            }
        }
        .frame(width: 230 * u)
        .offset(y: -22 * u)
        .accessibilityElement(children: .combine)
    }

    private var chargeEnd: String {
        if let soc = state.soc, soc >= target { return "\(config.chargeTarget) % atteints" }
        guard let end = ChargeSession.end(at: target, state, from: .now) else { return "\(config.chargeTarget) % : \(Reading.missing)" }
        return "\(config.chargeTarget) % à \(end.formatted(.dateTime.hour().minute()))"
    }

    private var speedLevel: Level { now.speedLevel(config) }

    private var speed: some View {
        ZStack {
            HStack(spacing: 120 * u) {
                SignalArrow(left: true, signal: state.left)
                SignalArrow(left: false, signal: state.right)
            }
            .offset(y: -96 * u)
            if config.showsSpeedLimit, let limit = state.speedLimit {
                LimitSign(limit: limit).offset(y: -100 * u)
            }
            Text(state.speed.map { Reading.number($0) } ?? Reading.missing)
                .font(.system(size: face.speedPoints * u, weight: .medium)).monospacedDigit()
                .kerning(-3 * u)
                .foregroundStyle(look.color(speedLevel) ?? look.text)
                .contentTransition(.identity)
                .animation(.easeOut(duration: 0.2), value: speedLevel)
                .lineLimit(1).fixedSize()
                .offset(y: -8 * u)
                .accessibilityLabel("Vitesse")
                .accessibilityValue(state.speed.map { "\(Reading.number($0)) kilomètres par heure" } ?? "inconnue")
            Caption("km/h").offset(y: 62 * u).accessibilityHidden(true)
        }
    }

    private func block(_ title: String, _ value: String?, _ unit: String, _ rows: [(String, String?)]) -> some View {
        VStack(spacing: 2 * u) {
            Caption(title)
            (Text(value ?? Reading.missing).font(.system(size: 66 * u, weight: .medium))
             + Text(" \(unit)").font(.system(size: 26 * u))).monospacedDigit().foregroundStyle(look.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            ForEach(rows, id: \.0) { label, text in
                HStack {
                    Caption(label)
                    Spacer()
                    Text(text ?? Reading.missing).font(.system(size: 19 * u, weight: .medium)).monospacedDigit()
                        .foregroundStyle(look.text).lineLimit(1).fixedSize()
                }
            }
        }
        .frame(width: 206 * u)
        .offset(y: -20 * u)
    }
}

/// Remplace la vitesse tant que la voiture n'est pas connectée.
struct LinkView: View {
    @Environment(\.look) private var look
    let model: DashModel
    @State private var showHelp = false

    private var u: CGFloat { look.u }

    var body: some View {
        let (icon, title, detail) = message
        VStack(spacing: 9 * u) {
            Image(systemName: icon).font(.system(size: 42 * u, weight: .light))
                .foregroundStyle(look.muted)
                .symbolEffect(.pulse, isActive: isWorking)
            Text(title).font(.system(size: 25 * u, weight: .medium)).foregroundStyle(look.text)
                .lineLimit(1).minimumScaleFactor(0.7)
            Caption(detail)
            Button { showHelp = true } label: {
                Text("Aide").font(.system(size: 21 * u)).foregroundStyle(look.text)
                    .frame(width: 130 * u, height: 48 * u)
                    .background(look.tile, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 6 * u)
        }
        .frame(width: 236 * u)
        .sheet(isPresented: $showHelp) { LinkHelpView(model: model) }
    }

    private var isWorking: Bool {
        switch model.link.status {
        case .searching, .connecting, .retrying: return true
        default: return false
        }
    }

    private var message: (String, String, String) {
        switch model.link.status {
        case .idle, .searching, .streaming: return ("dot.radiowaves.left.and.right", "Recherche…", "S3XY Commander")
        case .connecting(let step): return ("dot.radiowaves.left.and.right", "Connexion", step)
        case .pairing: return ("steeringwheel", "Autorisation", "Double appui, molette droite")
        case .retrying(let reason): return ("antenna.radiowaves.left.and.right.slash", reason, "Nouvel essai automatique")
        case .unauthorized: return ("hand.raised", "Bluetooth refusé", "À autoriser dans Réglages")
        }
    }
}

struct LinkHelpView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let model: DashModel

    var body: some View {
        NavigationStack {
            Form {
                Section("À vérifier") {
                    Label("Ferme complètement l'app S3XY : une seule app peut se connecter.", systemImage: "xmark.app")
                    Label("Réveille la voiture, en ouvrant une porte par exemple.", systemImage: "car")
                    Label("Vérifie que le Bluetooth de l'iPhone est allumé.", systemImage: "wave.3.right")
                    Label("Au premier essai, appuie deux fois sur la molette droite du volant.", systemImage: "steeringwheel")
                }
                Section {
                    if model.link.status == .unauthorized {
                        Button("Autoriser le Bluetooth dans Réglages") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                    Button("Passer en simulation") { dismiss(); model.source = .simulation }
                    Button("Copier le journal de connexion") {
                        UIPasteboard.general.string = model.link.log.joined(separator: "\n")
                    }
                }
            }
            .navigationTitle("Connexion au Commander")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }
}
