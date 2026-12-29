import Foundation

/// Valeur dont l'app retient le minimum et le maximum.
public enum PeakMetric: String, Codable, CaseIterable, Sendable, Identifiable {
    case power, speed, rearMotor, frontMotor, cells, outside, packVolts, auxVolts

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
        }
    }

    public var unit: String {
        switch self {
        case .power: return "kW"
        case .speed: return "km/h"
        case .rearMotor, .frontMotor, .cells, .outside: return "°C"
        case .packVolts, .auxVolts: return "V"
        }
    }

    public var digits: Int { self == .auxVolts ? 1 : 0 }
    /// Le minimum d'une vitesse est toujours 0 : il n'apprend rien.
    public var hasLow: Bool { self != .speed }
    public var lowTitle: String { self == .power ? "Récup." : "Min" }

    public func value(_ s: CarState) -> Double? {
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
        for metric in PeakMetric.allCases {
            guard let v = metric.value(s), v.isFinite else { continue }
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
        default: return nil
        }
    }

    /// Un toucher remet ses extrêmes à zéro.
    var resetsOnTap: Bool { peak != nil || self == .peaks || self == .gforce || self == .climb }
}
