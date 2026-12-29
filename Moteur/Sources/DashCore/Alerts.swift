import Foundation

/// Valeur qu'une alerte peut surveiller.
public enum AlertMetric: String, Codable, CaseIterable, Sendable, Identifiable {
    case battery, arrivalBattery, range, realRange, cells, rearMotor, frontMotor, outside, auxVolts, speed, per100, cellSpread, brakes, coolant, phone

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .battery: return "Batterie"
        case .arrivalBattery: return "Batterie à l'arrivée"
        case .range: return "Autonomie affichée"
        case .realRange: return "Autonomie réelle"
        case .cells: return "Température des cellules"
        case .rearMotor: return "Moteur arrière"
        case .frontMotor: return "Moteur avant"
        case .outside: return "Température extérieure"
        case .auxVolts: return "Batterie auxiliaire"
        case .speed: return "Vitesse"
        case .per100: return "Conso du moment"
        case .cellSpread: return "Écart entre cellules"
        case .brakes: return "Freins"
        case .coolant: return "Liquide de la batterie"
        case .phone: return "Batterie de l'iPhone"
        }
    }

    public var unit: String {
        switch self {
        case .battery, .arrivalBattery, .phone: return "%"
        case .range, .realRange: return "km"
        case .cells, .rearMotor, .frontMotor, .outside, .brakes, .coolant: return "°C"
        case .cellSpread: return "mV"
        case .auxVolts: return "V"
        case .speed: return "km/h"
        case .per100: return "kWh/100"
        }
    }

    public var bounds: ClosedRange<Double> {
        switch self {
        case .battery, .arrivalBattery, .phone: return 0...100
        case .range, .realRange: return 0...500
        case .cells: return -10...70
        case .rearMotor, .frontMotor: return 0...180
        case .outside: return -20...45
        case .auxVolts: return 10...16
        case .speed: return 10...200
        case .per100: return 5...60
        case .cellSpread: return 5...200
        case .brakes: return 50...800
        case .coolant: return 0...90
        }
    }

    public var step: Double {
        switch self {
        case .range, .realRange, .rearMotor, .frontMotor, .speed, .cellSpread: return 5
        case .brakes: return 25
        case .auxVolts: return 0.1
        default: return 1
        }
    }

    public var digits: Int { self == .auxVolts ? 1 : 0 }

    /// Sens qui a du sens par défaut pour une nouvelle alerte.
    public var defaultsToBelow: Bool {
        switch self {
        case .battery, .arrivalBattery, .range, .realRange, .outside, .auxVolts, .phone: return true
        default: return false
        }
    }

    public func value(_ now: Snapshot) -> Double? {
        let s = now.state
        switch self {
        case .battery: return s.soc
        case .arrivalBattery: return s.energyAtArrival
        case .range: return s.range
        case .realRange: return now.realRange
        case .cells: return s.cellTemp
        case .rearMotor: return s.rearMotorTemp
        case .frontMotor: return s.frontMotorTemp
        case .outside: return s.outsideTemp
        case .auxVolts: return s.auxVolts
        case .speed: return s.speed
        case .per100: return now.recent.kWhPer100km
        case .cellSpread: return s.cellSpread
        case .brakes: return now.brakes?.hottest
        case .coolant: return now.coolantBattery
        case .phone: return now.phone?.level
        }
    }

    /// Infos à colorer quand l'alerte est active.
    var complications: [Complication] {
        switch self {
        case .battery: return [.battery, .batteryDetail]
        case .arrivalBattery: return [.arrival, .journey]
        case .range: return [.range]
        case .realRange: return [.realRange]
        case .cells: return [.cells, .batteryPrep]
        case .rearMotor: return [.rearMotor]
        case .frontMotor: return [.frontMotor]
        case .outside: return [.outside]
        case .auxVolts: return [.auxVolts]
        case .speed: return []
        case .per100: return [.per100]
        case .cellSpread: return [.cellBalance]
        case .brakes: return [.brakes]
        case .coolant: return [.coolant]
        case .phone: return [.phone]
        }
    }
}

public struct AlertRule: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var isOn = true
    public var metric: AlertMetric
    public var isBelow: Bool
    public var threshold: Double
    /// Rouge plutôt qu'orange.
    public var isCritical: Bool
    public var showsBanner: Bool
    public var plays: Bool
    public var vibrates: Bool

    public init(_ metric: AlertMetric, below: Bool? = nil, _ threshold: Double, critical: Bool = false,
                banner: Bool = false, plays: Bool = false, vibrates: Bool = false) {
        self.metric = metric; isBelow = below ?? metric.defaultsToBelow; self.threshold = threshold
        isCritical = critical; showsBanner = banner; self.plays = plays; self.vibrates = vibrates
    }

    public func matches(_ now: Snapshot) -> Bool {
        guard isOn, let v = metric.value(now) else { return false }
        return isBelow ? v <= threshold : v >= threshold
    }

    /// Franchement sortie de la zone d'alerte : une valeur qui oscille autour du seuil ne sonne pas en boucle.
    func isClear(_ now: Snapshot) -> Bool {
        guard let v = metric.value(now) else { return false }
        let margin = metric.step * 2
        return isBelow ? v > threshold + margin : v < threshold - margin
    }

    public var text: String {
        "\(metric.title) \(isBelow ? "≤" : "≥") \(Reading.number(threshold, metric.digits)) \(metric.unit)"
    }

    public func message(_ now: Snapshot) -> String {
        "\(metric.title) : \(metric.value(now).map { Reading.number($0, metric.digits) } ?? Reading.missing) \(metric.unit)"
    }

    /// Mêmes seuils que les premières versions ; le bandeau signale en plus les cas critiques.
    public static let defaults: [AlertRule] = [
        AlertRule(.battery, 20), AlertRule(.battery, 10, critical: true, banner: true),
        AlertRule(.range, 60), AlertRule(.range, 30, critical: true, banner: true),
        AlertRule(.cells, 50), AlertRule(.cells, 58, critical: true, banner: true),
        AlertRule(.rearMotor, 120), AlertRule(.rearMotor, 140, critical: true, banner: true),
        AlertRule(.frontMotor, 120), AlertRule(.frontMotor, 140, critical: true, banner: true),
        AlertRule(.outside, 3, banner: true),
        AlertRule(.auxVolts, 12), AlertRule(.auxVolts, 11.5, critical: true, banner: true),
    ]
}

/// Décide quand prévenir : une fois par franchissement, si la valeur s'y maintient.
public struct AlertEngine: Sendable {
    static let holdTime: TimeInterval = 2
    private var since: [UUID: Date] = [:]
    private var fired: Set<UUID> = []

    public init() {}

    /// Alertes qui viennent de se déclencher.
    public mutating func update(_ now: Snapshot, at date: Date) -> [AlertRule] {
        var new: [AlertRule] = []
        for rule in now.config.alerts {
            if rule.matches(now) {
                guard !fired.contains(rule.id) else { continue }
                let start = since[rule.id] ?? date
                since[rule.id] = start
                if date.timeIntervalSince(start) >= Self.holdTime { fired.insert(rule.id); new.append(rule) }
            } else {
                since[rule.id] = nil
                if !rule.isOn || rule.isClear(now) { fired.remove(rule.id) }
            }
        }
        // Une seule annonce par valeur : la plus grave l'emporte.
        return new.filter { a in a.isCritical || !new.contains { $0.metric == a.metric && $0.isCritical } }
    }
}

public extension Snapshot {
    func level(metric: AlertMetric) -> Level {
        let active = config.alerts.filter { $0.metric == metric && $0.matches(self) }
        return active.contains(where: \.isCritical) ? .critical : active.isEmpty ? .normal : .warning
    }

    /// Niveau d'alerte d'une info, selon les seuils choisis.
    func level(_ item: Complication) -> Level {
        if item == .handsOn { return handsOnLevel }
        let active = config.alerts.filter { $0.metric.complications.contains(item) && $0.matches(self) }
        return active.contains(where: \.isCritical) ? .critical : active.isEmpty ? .normal : .warning
    }
}
