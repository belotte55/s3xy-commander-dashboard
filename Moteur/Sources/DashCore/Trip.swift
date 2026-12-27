import Foundation

/// Trajet calculé par l'app : la voiture n'envoie pas de compteur de trajet.
public struct Trip: Equatable, Sendable {
    public private(set) var distance = 0.0   // km
    public private(set) var energy = 0.0     // kWh, récupération déduite
    public private(set) var duration = 0.0   // s, en mouvement
    public private(set) var regen = 0.0      // kWh récupérés
    private var last: (date: Date, speed: Double, power: Double)?

    /// Au-delà, on ne suppose rien de ce qui s'est passé entre deux mesures.
    static let maxGap: TimeInterval = 3

    public init() {}

    public mutating func add(speed: Double?, power: Double?, at date: Date) {
        guard let speed else { last = nil; return }
        // À l'arrêt, un courant entrant vient d'une borne : il ne compte pas dans le trajet.
        let power = speed > 0 ? power ?? 0 : max(0, power ?? 0)
        if let last {
            let dt = date.timeIntervalSince(last.date)
            if dt > 0, dt <= Self.maxGap {
                distance += (speed + last.speed) / 2 * dt / 3600
                let part = (power + last.power) / 2 * dt / 3600
                energy += part
                regen += max(0, -part)
                if speed > 0 || last.speed > 0 { duration += dt }
            }
        }
        last = (date, speed, power)
    }

    /// Reprend un trajet interrompu par la fermeture de l'app.
    public init(distance: Double, energy: Double, duration: Double, regen: Double = 0) {
        self.distance = distance; self.energy = energy; self.duration = duration; self.regen = regen
    }

    /// « 12,4 km · 18 min · 2,1 kWh »
    public var summary: String {
        "\(Reading.number(distance, 1)) km · \(Reading.minutes(duration)) · \(Reading.number(energy, 1)) kWh"
    }

    /// kWh/100 km, une fois la distance suffisante pour que la moyenne ait un sens.
    public var consumption: Double? { distance >= 0.3 ? energy / distance * 100 : nil }
    public var averageSpeed: Double? { duration >= 10 ? distance / duration * 3600 : nil }

    public static func == (a: Trip, b: Trip) -> Bool {
        a.distance == b.distance && a.energy == b.energy && a.duration == b.duration && a.regen == b.regen
    }
}

/// Consommation du moment, en kWh/100 km : énergie ÷ distance sur les 10 dernières secondes.
/// Diviser la puissance par la vitesse à chaque instant donnerait des valeurs folles à basse vitesse.
public struct RecentConsumption: Sendable {
    static let window: TimeInterval = 10
    /// En dessous (environ 7 km/h de moyenne), la valeur n'a pas de sens.
    static let minDistance = 0.02

    private var samples: [(duration: Double, distance: Double, energy: Double)] = []
    private var last: (date: Date, speed: Double, power: Double)?

    public init() {}

    public mutating func add(speed: Double?, power: Double?, at date: Date) {
        guard let speed, let power else { self = Self(); return }
        if let last {
            let dt = date.timeIntervalSince(last.date)
            if dt > Trip.maxGap {
                samples = []
            } else if dt > 0 {
                samples.append((dt, (speed + last.speed) / 2 * dt / 3600, (power + last.power) / 2 * dt / 3600))
                var total = samples.reduce(0) { $0 + $1.duration }
                while let first = samples.first, total > Self.window + 1e-6 {
                    total -= first.duration
                    samples.removeFirst()
                }
            }
        }
        last = (date, speed, power)
    }

    /// Négative quand la voiture récupère plus qu'elle ne consomme.
    public var kWhPer100km: Double? {
        let distance = samples.reduce(0) { $0 + $1.distance }
        guard distance >= Self.minDistance else { return nil }
        return samples.reduce(0) { $0 + $1.energy } / distance * 100
    }
}

/// Part du trajet déjà faite, depuis la première distance reçue pour cette destination.
public struct Journey: Equatable, Sendable {
    private var destination: String?
    private var start: Double?
    private var remaining: Double?

    public init() {}
    public init(destination: String, start: Double) { self.destination = destination; self.start = start }

    public mutating func update(_ s: CarState) {
        guard let distance = s.distanceToArrival else { self = Self(); return }
        if s.destination != destination { start = nil; destination = s.destination }
        // Un détour allonge le trajet : l'avancement ne devient jamais négatif.
        start = max(start ?? 0, distance)
        remaining = distance
    }

    public var fraction: Double? {
        guard let start, let remaining, start > 0 else { return nil }
        return 1 - remaining / start
    }
}

/// Consommation des dernières minutes, par tranches de 10 s.
public struct ConsumptionTrend: Equatable, Sendable {
    struct Slice: Equatable, Sendable { var duration = 0.0, distance = 0.0, energy = 0.0 }
    static let slice = 10.0
    static let maxSlices = 90

    private var slices: [Slice] = []
    private var current = Slice()
    private var last: Date?

    public init() {}

    public mutating func add(speed: Double?, power: Double?, at date: Date) {
        // À l'arrêt, rien à mesurer : la pause ne vide pas la courbe.
        guard let speed, let power, speed > 0 else { last = nil; return }
        defer { last = date }
        guard let last else { return }
        let dt = date.timeIntervalSince(last)
        guard dt > 0, dt <= Trip.maxGap else { return }
        current.duration += dt
        current.distance += speed * dt / 3600
        current.energy += power * dt / 3600
        if current.duration >= Self.slice - 1e-6 {
            slices.append(current)
            if slices.count > Self.maxSlices { slices.removeFirst() }
            current = Slice()
        }
    }

    private func recent(_ minutes: Int) -> ArraySlice<Slice> { slices.suffix(minutes * 6) }

    /// kWh/100 km sur les dernières minutes roulées.
    public func average(minutes: Int, atLeast minimum: Double = 0.1) -> Double? {
        let all = recent(minutes) + [current]
        let distance = all.reduce(0) { $0 + $1.distance }
        return distance >= minimum ? all.reduce(0) { $0 + $1.energy } / distance * 100 : nil
    }

    /// Une valeur par tranche, bornée pour que la courbe reste lisible.
    public func points(minutes: Int) -> [Double] {
        recent(minutes).filter { $0.distance >= 0.01 }.map { min(60, max(-30, $0.energy / $0.distance * 100)) }
    }
}
