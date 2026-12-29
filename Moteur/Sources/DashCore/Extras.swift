import Foundation

/// Valeurs dont l'échelle n'est pas confirmée : un facteur réglable les rend justes sans nouvelle version.
public enum CarScale: String, CaseIterable, Sendable, Identifiable {
    case brakes, coolant, torque, chargerVolts, chargerAmps

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .brakes: return "Freins"
        case .coolant: return "Liquide"
        case .torque: return "Couple"
        case .chargerVolts: return "Borne, volts"
        case .chargerAmps: return "Borne, ampères"
        }
    }

    public var unit: String {
        switch self {
        case .brakes, .coolant: return "°C"
        case .torque: return "Nm"
        case .chargerVolts: return "V"
        case .chargerAmps: return "A"
        }
    }

    /// Liquide : 131 à l'arrêt, cellules à 33 °C et 16 °C dehors. Seul 0,25 donne une valeur entre les deux.
    public var standard: Double { self == .coolant ? 0.25 : 1 }

    public static let choices = [0.01, 0.1, 0.125, 0.25, 0.5, 1, 2, 5, 10]

    /// « × 0,25 »
    public static func label(_ factor: Double) -> String {
        "× \(factor.formatted(.number.precision(.fractionLength(0...3)).locale(Locale(identifier: "fr_FR"))))"
    }
}

/// Une valeur par roue.
public struct Wheels: Equatable, Sendable {
    public var frontLeft, frontRight, rearLeft, rearRight: Double?

    public init(_ frontLeft: Double?, _ frontRight: Double?, _ rearLeft: Double?, _ rearRight: Double?) {
        self.frontLeft = frontLeft; self.frontRight = frontRight; self.rearLeft = rearLeft; self.rearRight = rearRight
    }

    public var hottest: Double? { [frontLeft, frontRight, rearLeft, rearRight].compactMap { $0 }.max() }

    func scaled(_ k: Double) -> Wheels {
        Wheels(frontLeft.map { $0 * k }, frontRight.map { $0 * k }, rearLeft.map { $0 * k }, rearRight.map { $0 * k })
    }
}

/// Demande de l'Autopilot, telle que la voiture la transmet.
public enum HandsOn: Equatable, Sendable {
    case notRequired, detected, missing, visual, chime, slowing, struckOut, suspended

    public init?(_ raw: UInt32?) {
        switch raw {
        case 0: self = .notRequired
        case 1: self = .detected
        case 2: self = .missing
        case 3: self = .visual
        case 4, 5, 9, 10: self = .chime
        case 6: self = .slowing
        case 7: self = .struckOut
        case 8: self = .suspended
        default: return nil
        }
    }

    public var title: String {
        switch self {
        case .notRequired: return "Pas demandé"
        case .detected: return "Détectées"
        case .missing: return "Non détectées"
        case .visual: return "À poser"
        case .chime: return "Alerte sonore"
        case .slowing: return "Ralentit"
        case .struckOut: return "Autopilot exclu"
        case .suspended: return "Suspendu"
        }
    }

    /// `early` : dès que la voiture ne sent plus les mains, avant sa propre alerte.
    func level(early: Bool) -> Level {
        switch self {
        case .chime, .slowing: return .critical
        case .visual, .struckOut: return .warning
        case .missing: return early ? .warning : .normal
        default: return .normal
        }
    }
}

/// Batterie de l'iPhone qui affiche le tableau de bord.
public struct PhoneBattery: Equatable, Sendable {
    /// %
    public var level: Double
    /// Branché, que la charge soit en cours ou finie.
    public var isPlugged: Bool
    public init(level: Double, isPlugged: Bool) { self.level = level; self.isPlugged = isPlugged }

    public var status: String { !isPlugged ? "Débranché" : level >= 100 ? "Chargé" : "En charge" }
}

/// Position mesurée par l'iPhone ; seuls l'altitude et le cap servent.
public struct Place: Equatable, Sendable {
    /// m
    public var altitude: Double?
    /// Sens de déplacement, en degrés depuis le nord. Gardé à l'arrêt.
    public var heading: Double?
    public init(altitude: Double? = nil, heading: Double? = nil) { self.altitude = altitude; self.heading = heading }

    public var direction: String? {
        heading.map { ["N", "NE", "E", "SE", "S", "SO", "O", "NO"][Int((($0.truncatingRemainder(dividingBy: 360) + 360) / 45).rounded()) % 8] }
    }
}

/// Dénivelé cumulé, en mètres.
public struct Climb: Codable, Equatable, Sendable {
    public private(set) var up = 0.0, down = 0.0
    private var reference: Double?
    /// Le GPS oscille de quelques mètres : un écart plus petit ne compte pas encore.
    static let step = 5.0

    public init() {}

    public mutating func add(_ altitude: Double?) {
        guard let altitude else { return }
        guard let reference else { self.reference = altitude; return }
        let change = altitude - reference
        guard abs(change) >= Self.step else { return }
        if change > 0 { up += change } else { down -= change }
        self.reference = altitude
    }

    /// Après une coupure du GPS, on ne sait pas ce qui s'est passé entre deux.
    public mutating func pause() { reference = nil }
}

public enum CompassStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case letters, degrees, both
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .letters: return "NO"
        case .degrees: return "315°"
        case .both: return "NO 315°"
        }
    }
}

public extension DashConfig {
    func scale(_ s: CarScale) -> Double { scales[s.rawValue].flatMap { CarScale.choices.contains($0) ? $0 : nil } ?? s.standard }
    mutating func setScale(_ s: CarScale, _ factor: Double) { scales[s.rawValue] = factor == s.standard ? nil : factor }
}

public extension Snapshot {
    var brakes: Wheels? { state.brakes.map { $0.scaled(config.scale(.brakes)) } }
    /// °C, à l'entrée de la batterie, à l'entrée des moteurs, et visée.
    var coolantBattery: Double? { state.coolantBattery.map { $0 * config.scale(.coolant) } }
    var coolantMotor: Double? { state.coolantMotor.map { $0 * config.scale(.coolant) } }
    var coolantTarget: Double? { state.coolantTarget.map { $0 * config.scale(.coolant) } }
    var frontTorque: Double? { state.frontTorque.map { $0 * config.scale(.torque) } }
    var rearTorque: Double? { state.rearTorque.map { $0 * config.scale(.torque) } }

    /// Part de l'essieu avant, de 0 à 1. Un rapport : juste quelle que soit l'échelle.
    var frontShare: Double? {
        guard let front = state.frontTorque.map(abs), let rear = state.rearTorque.map(abs), front + rear > 0 else { return nil }
        return front / (front + rear)
    }

    /// Hors charge, la voiture envoie quand même des nombres : ils ne veulent rien dire.
    private var isCharging: Bool { state.gear == "P" && (state.power ?? 0) < -0.5 }
    var chargerVolts: Double? { isCharging ? state.chargerVolts.map { $0 * config.scale(.chargerVolts) } : nil }
    var chargerAmps: Double? { isCharging ? state.chargerAmps.map { $0 * config.scale(.chargerAmps) } : nil }

    /// Part de l'énergie sortie de la batterie qui y est revenue, en %.
    var tripRegenShare: Double? {
        let used = trip.energy + trip.regen
        return used > 0.05 ? min(100, trip.regen / used * 100) : nil
    }
    var lifetimeRegenShare: Double? {
        guard let regen = state.regenTotal, let used = state.dischargeTotal, used > 0 else { return nil }
        return regen / used * 100
    }

    /// Alerte « mains sur le volant », seulement en roulant : à l'arrêt, la valeur change sans raison.
    var handsOnLevel: Level {
        guard (state.speed ?? 0) > 0, let hands = state.handsOn else { return .normal }
        return hands.level(early: config.handsOnEarly)
    }
    /// Bandeau à afficher tant que la voiture attend les mains.
    var handsOnMessage: String? {
        guard handsOnLevel != .normal, state.handsOn != .struckOut else { return nil }
        return state.handsOn == .slowing ? "L'Autopilot ralentit : reprends le volant" : "Pose les mains sur le volant"
    }

    /// Couleur d'une seule roue, d'après les seuils des alertes « Freins ».
    func brakeLevel(_ temp: Double?) -> Level {
        guard let temp else { return .normal }
        let active = config.alerts.filter { $0.isOn && $0.metric == .brakes && ($0.isBelow ? temp <= $0.threshold : temp >= $0.threshold) }
        return active.contains(where: \.isCritical) ? .critical : active.isEmpty ? .normal : .warning
    }

    var compassText: String? {
        guard let heading = place?.heading, let letters = place?.direction else { return nil }
        let degrees = "\(Int(heading.rounded()) % 360)°"
        switch config.compassStyle {
        case .letters: return letters
        case .degrees: return degrees
        case .both: return "\(letters) \(degrees)"
        }
    }
}

public extension CarState {
    /// Codage de Tesla, supposé : à confirmer dans la voiture.
    var autopilotTitle: String? {
        switch autopilot {
        case nil, 15: return nil
        case 0: return "Désactivé"
        case 1: return "Indisponible"
        case 2: return "Disponible"
        case 3: return "Actif"
        case 4: return "Actif, limité"
        case 5: return "Navigation"
        case 8: return "S'arrête"
        case 9: return "Arrêté"
        case 14: return "Défaut"
        case let code?: return "Code \(code)"
        }
    }
    /// Écart entre la cellule la plus haute et la plus basse, en mV.
    var cellSpread: Double? { cellVoltsMax.flatMap { high in cellVoltsMin.map { max(0, high - $0) * 1000 } } }
    /// °C
    var cellTempSpread: Double? { cellTemp.flatMap { high in cellTempMin.map { max(0, high - $0) } } }
    var isAutopilotOn: Bool { (3...5).contains(autopilot ?? 0) }
}

public extension Complication {
    /// Infos mesurées par le GPS de l'iPhone.
    var usesLocation: Bool { self == .altitude || self == .peakAltitude || self == .climb || self == .compass }
}

public extension Face {
    /// Vrai si une info visible de cette vue a besoin du GPS.
    var usesLocation: Bool {
        style == .city || (style.isFree ? texts : left.items + right.items + arcs + (style == .classic && cornerStyle != .hidden ? corners : [])).contains(where: \.usesLocation)
    }
}

public extension DashConfig {
    var usesLocation: Bool { (enabledFaces + [parked, charging]).contains(where: \.usesLocation) }
}

/// Relevé des valeurs dont l'unité ou le codage reste à confirmer, pour les comparer après un trajet.
/// Ni lieu, ni titre de morceau : le journal peut être partagé.
public struct RawNotes: Sendable {
    static let interval: TimeInterval = 120, effortGap: TimeInterval = 30, changeGap: TimeInterval = 5
    /// Le journal de connexion garde aussi autre chose.
    static let limit = 60
    private var last = Date.distantPast
    private var lastCodes: [Int?] = []
    private var count = 0

    public init() {}

    public mutating func update(_ s: CarState, at date: Date) -> String? {
        let isDriving = (s.speed ?? 0) > 0, isCharging = s.gear == "P" && (s.power ?? 0) < -0.5
        guard isDriving || isCharging, count < Self.limit else { return nil }
        let codes = [s.autopilot, s.followDistance, s.handsOnRaw]
        let gap = date.timeIntervalSince(last), isStrong = isDriving && abs(s.power ?? 0) > 50
        guard gap >= Self.interval || (isStrong && gap >= Self.effortGap) || (isDriving && codes != lastCodes && gap >= Self.changeGap)
        else { return nil }
        last = date; lastCodes = codes; count += 1
        return Self.text(s)
    }

    static func text(_ s: CarState) -> String {
        func n(_ values: Double?...) -> String { values.map { $0.map { Reading.number($0) } ?? "–" }.joined(separator: "/") }
        func i(_ values: Int?...) -> String { values.map { $0.map(String.init) ?? "–" }.joined(separator: "/") }
        return "Relevé : \(n(s.speed)) km/h, \(n(s.power)) kW ; freins \(n(s.brakes?.frontLeft, s.brakes?.frontRight, s.brakes?.rearLeft, s.brakes?.rearRight))"
            + " ; liquide \(n(s.coolantMotor, s.coolantBattery, s.coolantTarget)) ; cellules \(n(s.cellTemp)), dehors \(n(s.outsideTemp))"
            + " ; couple av./arr. \(n(s.frontTorque, s.rearTorque)) ; Autopilot \(i(s.autopilot)), distance \(i(s.followDistance)), mains \(i(s.handsOnRaw))"
            + " ; borne \(n(s.chargerVolts, s.chargerAmps)), batterie \(n(s.packVolts)) V"
            + " ; ventilation \(i(s.fan)), volume \(i(s.volume, s.volumeMax)), morceau \(n(s.songElapsed, s.songDuration))"
    }
}
