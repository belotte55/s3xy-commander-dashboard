import Foundation

/// Feux que la voiture signale comme allumés, et essuie-glaces en marche.
public enum Lamp: String, Codable, CaseIterable, Sendable, Identifiable {
    case daytime, parking, low, high, fogFront, fogRear, rain

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .daytime: return "Feux de jour"
        case .parking: return "Veilleuses"
        case .low: return "Croisement"
        case .high: return "Route"
        case .fogFront: return "Antibrouillard avant"
        case .fogRear: return "Antibrouillard arrière"
        case .rain: return "Pluie (essuie-glaces en marche)"
        }
    }

    public var short: String {
        switch self {
        case .daytime: return "De jour"
        case .fogFront: return "Brouil. av."
        case .fogRear: return "Brouil. arr."
        case .rain: return "Pluie"
        default: return title
        }
    }
}

public enum LampPlace: String, Codable, CaseIterable, Sendable, Identifiable {
    case circle, bottom, hidden
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .circle: return "Dans le cercle"
        case .bottom: return "En bas de l'écran"
        case .hidden: return "Jamais"
        }
    }
}

/// Position de la commande des feux dans la voiture.
public enum LampSwitch: Equatable, Sendable {
    case auto, on, off
    public var title: String {
        switch self {
        case .auto: return "Auto"
        case .on: return "Allumés"
        case .off: return "Éteints"
        }
    }
}
