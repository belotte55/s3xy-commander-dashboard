import Foundation

public enum Maneuver: String, Sendable, CaseIterable {
    case straight, left, right, slightLeft, slightRight, uTurn, roundabout, arrive

    public var title: String {
        switch self {
        case .straight: return "Tout droit"
        case .left: return "À gauche"
        case .right: return "À droite"
        case .slightLeft: return "Serrer à gauche"
        case .slightRight: return "Serrer à droite"
        case .uTurn: return "Demi-tour"
        case .roundabout: return "Rond-point"
        case .arrive: return "Arrivée"
        }
    }
}

/// Prochaine manœuvre. La voiture ne la transmet pas : elle vient de `RouteGuide`, ou de la simulation.
public struct NextTurn: Equatable, Sendable {
    public var maneuver: Maneuver
    /// Mètres.
    public var distance: Double
    /// Rue, sortie ou lieu.
    public var road: String

    public init(_ maneuver: Maneuver, distance: Double, road: String) {
        self.maneuver = maneuver; self.distance = distance; self.road = road
    }

    /// Numéro de la sortie à prendre dans un rond-point.
    public var exit: Int? {
        guard maneuver == .roundabout, let r = road.range(of: #"^\d+(?=(re|e) sortie)"#, options: .regularExpression) else { return nil }
        return Int(road[r])
    }

    /// « 2e sortie » dans un rond-point, sinon le nom de la manœuvre.
    public var title: String { exit.map { $0 == 1 ? "1re sortie" : "\($0)e sortie" } ?? maneuver.title }

    /// Assez proche pour être annoncée : 30 s de route par défaut, 300 m au minimum.
    public func isNear(speed: Double?, lead: Double = 30) -> Bool { distance <= max(300, (speed ?? 0) / 3.6 * lead) }

    /// Barres restantes, comme avant une sortie d'autoroute : 3 à 300 m, 2 à 200 m, 1 à 100 m.
    public var bars: Int { distance < 15 ? 0 : min(3, Int((distance / 100).rounded(.up))) }

    /// Arrondie pour se lire d'un coup d'œil ; 0 m une fois au croisement.
    public var figure: (value: String, unit: String) {
        switch distance {
        case ..<15: return ("0", "m")
        case ..<300: return ("\(Int((distance / 10).rounded()) * 10)", "m")
        case ..<975: return ("\(Int((distance / 50).rounded()) * 50)", "m")
        default: return (Reading.number(distance / 1000, 1), "km")
        }
    }

    public var distanceText: String {
        distance < 15 ? "Maintenant" : "\(figure.value) \(figure.unit)"
    }
}

/// Une fois annoncé, un virage le reste jusqu'au suivant, même si la voiture ralentit.
public struct TurnAnnouncer: Sendable {
    private var current: (maneuver: Maneuver, road: String)?
    public init() {}

    public mutating func update(_ turn: NextTurn?, _ s: CarState, lead: Double) -> NextTurn? {
        guard let turn, s.gear != "P" else { current = nil; return nil }
        if let current, current == (turn.maneuver, turn.road) { return turn }
        current = turn.isNear(speed: s.speed, lead: lead) ? (turn.maneuver, turn.road) : nil
        return current == nil ? nil : turn
    }
}
