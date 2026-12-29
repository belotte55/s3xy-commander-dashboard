import Foundation

public enum Screen: String, Codable, Sendable { case drive, parked, charging }

/// Choisit l'écran selon le rapport et le sens du courant.
public struct ScreenPicker: Sendable {
    public private(set) var screen = Screen.drive
    private var candidate: (screen: Screen, since: Date)?

    /// Délai avant de quitter la conduite, pour ignorer un passage bref en P.
    static let delay: TimeInterval = 3

    public init() {}

    @discardableResult
    public mutating func update(_ s: CarState, at date: Date) -> Screen {
        guard let wanted = wanted(s) else { candidate = nil; return screen }
        if wanted == screen { candidate = nil; return screen }
        // Reprendre la route est immédiat.
        if wanted == .drive { screen = .drive; candidate = nil; return screen }
        if candidate?.screen != wanted { candidate = (wanted, date) }
        if let candidate, date.timeIntervalSince(candidate.since) >= Self.delay {
            screen = wanted
            self.candidate = nil
        }
        return screen
    }

    /// `nil` : pas assez d'informations, on garde l'écran actuel.
    private func wanted(_ s: CarState) -> Screen? {
        if (s.speed ?? 0) > 0 { return .drive }
        guard let gear = s.gear else { return nil }
        guard gear == "P" else { return .drive }
        // En P, un courant entrant dans la batterie ne peut venir que d'une borne.
        let threshold = screen == .charging ? -0.1 : -0.5
        return (s.power ?? 0) < threshold ? .charging : .parked
    }
}

/// Charge en cours, calculée par l'app.
public struct ChargeSession: Equatable, Sendable {
    public private(set) var energy = 0.0    // kWh
    public private(set) var duration = 0.0  // s
    public private(set) var startSoc: Double?
    /// Puissance au fil de la charge, du début à maintenant.
    public private(set) var curve: [Double] = []
    private var last: (date: Date, power: Double)?
    private var step = 1.0, nextSample = 0.0
    static let maxPoints = 120

    public init() {}

    public mutating func add(_ s: CarState, at date: Date) {
        guard let power = s.power.map({ -$0 }) else { last = nil; return }
        if startSoc == nil { startSoc = s.soc }
        if let last {
            let dt = date.timeIntervalSince(last.date)
            if dt > 0, dt <= Trip.maxGap {
                energy += max(0, (power + last.power) / 2) * dt / 3600
                duration += dt
            }
        }
        last = (date, power)
        guard duration >= nextSample else { return }
        curve.append(max(0, power))
        // Longue charge : un point sur deux suffit, et la courbe couvre toujours toute la charge.
        if curve.count > Self.maxPoints {
            curve = curve.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
            step *= 2
        }
        nextSample = duration + step
    }

    /// Heure à laquelle `target` % serait atteint, à la puissance actuelle.
    public static func end(at target: Double, _ s: CarState, from date: Date) -> Date? {
        minutes(to: target, s).map { date.addingTimeInterval($0 * 60) }
    }

    /// Minutes pour atteindre `target` %, à la puissance actuelle.
    public static func minutes(to target: Double, _ s: CarState) -> Double? {
        guard let soc = s.soc, let capacity = s.capacity, let power = s.power, power < -0.5 else { return nil }
        return soc >= target ? 0 : (target - soc) / 100 * capacity / -power * 60
    }

    public static func == (a: ChargeSession, b: ChargeSession) -> Bool {
        a.energy == b.energy && a.duration == b.duration && a.startSoc == b.startSoc && a.curve == b.curve
    }
}

/// Tout ce qu'une complication peut afficher à un instant donné.
public struct Snapshot: Sendable {
    public var state = CarState()
    public var trip = Trip()
    public var recent = RecentConsumption()
    public var charge = ChargeSession()
    public var tilt: Tilt?
    public var turn: NextTurn?
    /// Tracé et manœuvres à venir, pour le style Ville.
    public var ahead: RouteAhead?
    /// Virage assez proche pour être annoncé.
    public var announced: NextTurn?
    public var journey = Journey()
    public var trend = ConsumptionTrend()
    public var g: GForce?
    public var gPeaks = GPeaks()
    public var peaks = Peaks()
    public var place: Place?
    public var phone: PhoneBattery?
    /// Ce qu'affichent l'altitude et la boussole sans position.
    public var placeStatus = "Position…"
    public var climb = Climb()
    /// Ce qu'affiche « Prochain virage » quand il n'y en a pas.
    public var turnStatus = "Pas de virage"
    /// Résumé des 30 derniers jours, conso habituelle et prix moyen du kWh, tirés de l'historique.
    public var month = Logbook.Summary()
    public var usualConsumption: Double?
    public var price: Double?
    public var config = DashConfig()

    public var chargeTarget: Int { get { config.chargeTarget } set { config.chargeTarget = newValue } }
    public var trendMinutes: Int { get { config.trendMinutes } set { config.trendMinutes = newValue } }

    /// Conso retenue pour l'autonomie réelle ; à défaut, la suivante qui existe.
    public var rangeConsumption: Double? {
        // Une seule accélération ne dit rien de l'autonomie : il faut quelques kilomètres.
        let recent = trend.average(minutes: trendMinutes, atLeast: 2)
        let trip = trip.distance >= 5 ? trip.consumption : nil
        switch config.rangeBasis {
        case .recent: return recent ?? trip ?? usualConsumption
        case .trip: return trip ?? recent ?? usualConsumption
        case .usual: return usualConsumption ?? trip ?? recent
        }
    }

    /// Distance possible avec l'énergie restante. Une longue descente ne doit pas annoncer l'infini.
    public var realRange: Double? {
        guard let energy = state.usableEnergy, let consumption = rangeConsumption else { return nil }
        return energy / max(8, consumption) * 100
    }

    public var tripCost: Double? { price.map { max(0, trip.energy) * $0 } }
    /// Faux tant que la position à plat n'a pas été mémorisée.
    public var tiltReady = false
    public var history: [Double] = []
    public init() {}
}
