import Foundation

/// Valeur dont l'app retient le minimum et le maximum.
public enum PeakMetric: String, Codable, CaseIterable, Sendable, Identifiable {
    case power, speed, rearMotor, frontMotor, cells, outside, packVolts, auxVolts
    case battery, range, realRange, regenMax, powerAvailable, chargePower, per100, cellSpread, brakes, coolant, altitude, phone

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .power: return "Puissance"
        case .speed: return "Vitesse"
        case .rearMotor: return "Moteur arr."
        case .frontMotor: return "Moteur av."
        case .cells: return "Cellules"
        case .outside: return "Extérieur"
        case .packVolts: return "Tension"
        case .auxVolts: return "Batterie aux."
        case .battery: return "Batterie"
        case .range: return "Autonomie"
        case .realRange: return "Auton. réelle"
        case .regenMax: return "Régén. max"
        case .powerAvailable: return "Puiss. dispo"
        case .chargePower: return "Charge"
        case .per100: return "Conso"
        case .cellSpread: return "Écart cell."
        case .brakes: return "Freins"
        case .coolant: return "Liquide batt."
        case .altitude: return "Altitude"
        case .phone: return "iPhone"
        }
    }

    public var unit: String {
        switch self {
        case .power, .regenMax, .powerAvailable, .chargePower: return "kW"
        case .battery, .phone: return "%"
        case .range, .realRange: return "km"
        case .per100: return "kWh/100"
        case .cellSpread: return "mV"
        case .altitude: return "m"
        case .speed: return "km/h"
        case .rearMotor, .frontMotor, .cells, .outside, .brakes, .coolant: return "°C"
        case .packVolts, .auxVolts: return "V"
        }
    }

    public var digits: Int { self == .auxVolts || self == .per100 ? 1 : 0 }
    /// Le minimum d'une vitesse ou d'une charge est toujours proche de 0 : il n'apprend rien.
    public var hasLow: Bool { self != .speed && self != .chargePower }
    public var lowTitle: String { self == .power ? "Récup." : "Min" }

    public func value(_ now: Snapshot) -> Double? {
        let s = now.state
        switch self {
        // En P, le courant qui entre vient d'une borne : ce n'est pas de la récupération.
        case .power: return s.gear == "P" && (s.power ?? 0) < 0 ? nil : s.power
        case .speed: return s.speed
        case .rearMotor: return s.rearMotorTemp
        case .frontMotor: return s.frontMotorTemp
        case .cells: return s.cellTemp
        case .outside: return s.outsideTemp
        case .packVolts: return s.packVolts
        case .auxVolts: return s.auxVolts
        case .battery: return s.soc
        case .range: return s.range
        case .realRange: return now.realRange
        case .regenMax: return s.regenMax
        case .powerAvailable: return s.maxDischarge
        case .chargePower: return s.gear == "P" && (s.power ?? 0) < 0 ? s.power.map { -$0 } : nil
        case .per100: return now.recent.kWhPer100km
        case .cellSpread: return s.cellSpread
        case .brakes: return now.brakes?.hottest
        case .coolant: return now.coolantBattery
        case .altitude: return now.place?.altitude
        case .phone: return now.phone?.level
        }
    }
}

/// Minimum et maximum atteints depuis la dernière remise à zéro.
public struct Peaks: Codable, Equatable, Sendable {
    public struct Span: Codable, Equatable, Sendable { public var low: Double, high: Double }
    private var spans: [String: Span] = [:]

    public init() {}

    public subscript(_ metric: PeakMetric) -> Span? { spans[metric.rawValue] }

    public mutating func add(_ s: CarState) {
        var now = Snapshot()
        now.state = s
        add(now)
    }

    public mutating func add(_ now: Snapshot) {
        for metric in PeakMetric.allCases {
            guard let v = metric.value(now), v.isFinite else { continue }
            // Puissance et vitesse partent de 0 ; une température ou une tension, de sa première mesure.
            let old = spans[metric.rawValue] ?? (metric == .power || metric == .speed ? Span(low: 0, high: 0) : Span(low: v, high: v))
            spans[metric.rawValue] = Span(low: min(old.low, v), high: max(old.high, v))
        }
    }

    public mutating func reset(_ metrics: [PeakMetric] = PeakMetric.allCases) {
        for metric in metrics { spans[metric.rawValue] = nil }
    }
}

public extension Snapshot {
    /// À appeler une fois les autres valeurs à jour.
    mutating func updatePeaks() {
        let now = self
        peaks.add(now)
    }

    /// Plus forte puissance depuis la remise à zéro, si elle doit s'afficher.
    var powerMax: Double? { config.showsPowerMax ? peaks[.power]?.high : nil }
}

public extension Complication {
    /// Valeur suivie par une complication « min / max ».
    var peak: PeakMetric? {
        switch self {
        case .peakPower: return .power
        case .peakSpeed: return .speed
        case .peakRearMotor: return .rearMotor
        case .peakFrontMotor: return .frontMotor
        case .peakCells: return .cells
        case .peakOutside: return .outside
        case .peakPackVolts: return .packVolts
        case .peakAuxVolts: return .auxVolts
        case .peakBattery: return .battery
        case .peakRange: return .range
        case .peakRealRange: return .realRange
        case .peakRegenMax: return .regenMax
        case .peakPowerAvailable: return .powerAvailable
        case .peakChargePower: return .chargePower
        case .peakPer100: return .per100
        case .peakCellSpread: return .cellSpread
        case .peakBrakes: return .brakes
        case .peakCoolant: return .coolant
        case .peakAltitude: return .altitude
        case .peakPhone: return .phone
        default: return nil
        }
    }

    /// Un toucher remet ses extrêmes à zéro.
    var resetsOnTap: Bool { peak != nil || self == .peaks || self == .gforce || self == .climb }
}
