import Foundation

public struct TripRecord: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var start: Date
    public var end: Date
    public var distance = 0.0  // km
    public var energy = 0.0    // kWh
    public var duration = 0.0  // s, en mouvement
    public var startSoc: Double?
    public var endSoc: Double?
    public var outside: Double?

    public init(start: Date, end: Date, distance: Double = 0, energy: Double = 0, duration: Double = 0,
                startSoc: Double? = nil, endSoc: Double? = nil, outside: Double? = nil) {
        self.start = start; self.end = end; self.distance = distance; self.energy = energy; self.duration = duration
        self.startSoc = startSoc; self.endSoc = endSoc; self.outside = outside
    }

    public var consumption: Double? { distance >= 0.3 ? energy / distance * 100 : nil }
}

public struct ChargeRecord: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var start: Date
    public var end: Date
    public var energy = 0.0  // kWh
    public var startSoc: Double?
    public var endSoc: Double?
    public var peak = 0.0    // kW
    public var isFast = false
    /// Suivie en partie seulement : l'app était fermée. L'énergie vient alors du compteur de la voiture.
    public var isPartial = false
    /// Prix payé par kWh, s'il diffère du tarif habituel.
    public var price: Double?

    public init(start: Date, end: Date, energy: Double = 0, startSoc: Double? = nil, endSoc: Double? = nil,
                peak: Double = 0, isFast: Bool = false, isPartial: Bool = false) {
        self.start = start; self.end = end; self.energy = energy; self.startSoc = startSoc; self.endSoc = endSoc
        self.peak = peak; self.isFast = isFast; self.isPartial = isPartial
    }

    public func cost(_ config: DashConfig) -> Double? {
        let price = price ?? (isFast ? config.fastPrice : config.homePrice)
        return price > 0 ? energy * (1 + Double(config.lossPercent) / 100) * price : nil
    }
}

/// Historique des trajets et des charges, tenu tant que l'app est ouverte.
public struct Logbook: Codable, Equatable, Sendable {
    public private(set) var trips: [TripRecord] = []
    public private(set) var charges: [ChargeRecord] = []
    /// Gardés avec le reste : un trajet continue après une fermeture de l'app.
    public private(set) var currentTrip: TripRecord?
    public private(set) var currentCharge: ChargeRecord?
    private var totals: Totals?
    private var lastSeen: Date?
    private var lastSoc: Double?

    /// Compteurs d'énergie chargée de la voiture, en kWh.
    struct Totals: Codable, Equatable, Sendable {
        var ac: Double, dc: Double
        var sum: Double { ac + dc }
    }

    private var integrator = Trip()
    private var chargeSession = ChargeSession()

    private enum CodingKeys: String, CodingKey { case trips, charges, currentTrip, currentCharge, totals, lastSeen, lastSoc }

    static let minTrip = 0.5, minCharge = 0.2
    /// Une charge peut marquer une pause.
    static let chargeGrace: TimeInterval = 120

    public init() {}
    public init(trips: [TripRecord], charges: [ChargeRecord]) { self.trips = trips; self.charges = charges }

    public static func == (a: Logbook, b: Logbook) -> Bool {
        a.trips == b.trips && a.charges == b.charges && a.currentTrip == b.currentTrip
            && a.currentCharge == b.currentCharge && a.totals == b.totals
    }

    /// Renvoie vrai quand une ligne vient d'être ajoutée.
    @discardableResult
    public mutating func add(_ s: CarState, charging: Bool, at date: Date, pause: TimeInterval) -> Bool {
        let before = trips.count + charges.count
        let driving = (s.speed ?? 0) > 0 || (s.speed != nil && s.gear != nil && s.gear != "P")

        if let trip = currentTrip, charging || date.timeIntervalSince(trip.end) > pause { closeTrip() }
        if driving {
            if currentCharge != nil { closeCharge(s) }
            var trip = currentTrip ?? TripRecord(start: date, end: date, startSoc: s.soc)
            if currentTrip == nil { integrator = Trip() }
            let old = integrator
            integrator.add(speed: s.speed, power: s.power, at: date)
            trip.distance += integrator.distance - old.distance
            trip.energy += integrator.energy - old.energy
            trip.duration += integrator.duration - old.duration
            trip.end = date
            trip.startSoc = trip.startSoc ?? s.soc
            trip.endSoc = s.soc ?? trip.endSoc
            trip.outside = s.outsideTemp ?? trip.outside
            currentTrip = trip
        }

        if charging {
            var charge = currentCharge ?? ChargeRecord(start: date, end: date, startSoc: s.soc)
            if currentCharge == nil { chargeSession = ChargeSession() }
            let old = chargeSession.energy
            chargeSession.add(s, at: date)
            charge.energy += chargeSession.energy - old
            charge.peak = max(charge.peak, -(s.power ?? 0))
            charge.end = date
            charge.endSoc = s.soc ?? charge.endSoc
            currentCharge = charge
        } else if let charge = currentCharge, s.gear != nil, date.timeIntervalSince(charge.end) > Self.chargeGrace {
            closeCharge(s)
        }

        if currentCharge == nil, let now = Self.totals(s) { noticeMissedCharge(now, s, at: date) }
        if s.soc != nil { lastSeen = date; lastSoc = s.soc }
        return trips.count + charges.count != before
    }

    private static func totals(_ s: CarState) -> Totals? {
        guard let ac = s.acTotal, let dc = s.dcTotal else { return nil }
        return Totals(ac: ac, dc: dc)
    }

    private mutating func closeTrip() {
        if let trip = currentTrip, trip.distance >= Self.minTrip { trips.append(trip) }
        currentTrip = nil
    }

    private mutating func closeCharge(_ s: CarState) {
        guard var charge = currentCharge else { return }
        currentCharge = nil
        charge.isFast = charge.peak > 25
        if let now = Self.totals(s) {
            if let old = totals, now.sum - old.sum > 0.05 {
                let counted = now.sum - old.sum
                charge.isPartial = counted > charge.energy * 1.3 + 0.3
                charge.isFast = now.dc - old.dc > now.ac - old.ac
                // Le compteur couvre aussi ce que l'app n'a pas vu.
                if charge.isPartial { charge.energy = counted; charge.endSoc = s.soc ?? charge.endSoc }
            }
            totals = now
        }
        if charge.energy >= Self.minCharge { charges.append(charge) }
    }

    /// Le compteur a avancé sans qu'on ait vu de charge : elle a eu lieu app fermée.
    private mutating func noticeMissedCharge(_ now: Totals, _ s: CarState, at date: Date) {
        defer { totals = now }
        guard let old = totals, now.ac >= old.ac, now.dc >= old.dc else { return }
        let energy = now.sum - old.sum
        guard energy >= Self.minCharge else {
            // Compteur mis à jour avec un peu de retard : garder l'écart pour la prochaine fois serait trompeur.
            return
        }
        charges.append(ChargeRecord(start: lastSeen ?? date, end: date, energy: energy, startSoc: lastSoc, endSoc: s.soc,
                                    isFast: now.dc - old.dc > now.ac - old.ac, isPartial: true))
    }

    // MARK: Consultation

    public mutating func removeTrip(_ id: UUID) { trips.removeAll { $0.id == id } }
    public mutating func removeCharge(_ id: UUID) { charges.removeAll { $0.id == id } }
    public mutating func setPrice(_ price: Double?, for id: UUID) {
        if let i = charges.firstIndex(where: { $0.id == id }) { charges[i].price = price }
    }

    /// Ajoute les lignes absentes d'une sauvegarde, sans doublon et sans rien effacer.
    public mutating func merge(_ other: Logbook) {
        let tripIDs = Set(trips.map(\.id)), chargeIDs = Set(charges.map(\.id))
        trips = (trips + other.trips.filter { !tripIDs.contains($0.id) }).sorted { $0.start < $1.start }
        charges = (charges + other.charges.filter { !chargeIDs.contains($0.id) }).sorted { $0.start < $1.start }
    }

    public struct Summary: Equatable, Sendable {
        public var trips = 0, charges = 0
        public var distance = 0.0, energy = 0.0, charged = 0.0
        /// `nil` si aucun tarif n'est réglé.
        public var cost: Double?
        public init() {}
        public var consumption: Double? { distance >= 1 ? energy / distance * 100 : nil }
        public var costPer100: Double? { cost.flatMap { distance >= 1 ? $0 / distance * 100 : nil } }
    }

    /// Le coût est celui de l'énergie consommée, au prix moyen des charges de la période.
    public func summary(since date: Date?, _ config: DashConfig) -> Summary {
        func recent(_ d: Date) -> Bool { date.map { d >= $0 } ?? true }
        var s = Summary()
        for t in trips + [currentTrip].compactMap({ $0 }) where recent(t.end) {
            s.trips += 1; s.distance += t.distance; s.energy += t.energy
        }
        for c in charges where recent(c.end) { s.charges += 1; s.charged += c.energy }
        s.cost = price(since: date, config).map { max(0, s.energy) * $0 }
        return s
    }

    /// Prix moyen du kWh dans la batterie, pertes comprises. Sans charge chiffrée, le tarif habituel.
    public func price(since date: Date?, _ config: DashConfig) -> Double? {
        let paid = charges.filter { c in date.map { c.end >= $0 } ?? true }
            .compactMap { c in c.cost(config).map { (cost: $0, energy: c.energy) } }
        let energy = paid.reduce(0) { $0 + $1.energy }
        if energy > 0 { return paid.reduce(0) { $0 + $1.cost } / energy }
        return config.homePrice > 0 ? config.homePrice * (1 + Double(config.lossPercent) / 100) : nil
    }

    /// Consommation habituelle, sur les 200 derniers kilomètres.
    public var usualConsumption: Double? {
        var distance = 0.0, energy = 0.0
        for t in trips.reversed() where distance < 200 { distance += t.distance; energy += t.energy }
        return distance >= 5 ? energy / distance * 100 : nil
    }

    public func csv(_ config: DashConfig) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withSpaceBetweenDateAndTime]
        func n(_ v: Double?, _ digits: Int = 1) -> String { v.map { Reading.number($0, digits) } ?? "" }
        var rows = ["Type;Début;Fin;Distance (km);Durée en mouvement (min);Énergie (kWh);kWh/100 km;Batterie début (%);Batterie fin (%);Puissance max (kW);Coût (\(config.currency.rawValue))"]
        for t in trips {
            rows.append(["Trajet", f.string(from: t.start), f.string(from: t.end), n(t.distance), n(t.duration / 60, 0),
                         n(t.energy, 2), n(t.consumption), n(t.startSoc, 0), n(t.endSoc, 0), "", ""].joined(separator: ";"))
        }
        for c in charges {
            rows.append([c.isFast ? "Charge rapide" : "Charge", f.string(from: c.start), f.string(from: c.end), "", "",
                         n(c.energy, 2), "", n(c.startSoc, 0), n(c.endSoc, 0), c.peak > 0 ? n(c.peak, 0) : "", n(c.cost(config), 2)]
                .joined(separator: ";"))
        }
        return rows.joined(separator: "\n") + "\n"
    }
}

/// Contenu d'un fichier de sauvegarde.
public struct Backup: Codable, Sendable {
    public var version = 1
    public var date: Date
    public var config: DashConfig
    public var log: Logbook?

    public init(date: Date, config: DashConfig, log: Logbook?) { self.date = date; self.config = config; self.log = log }

    public func data() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .secondsSince1970
        return try e.encode(self)
    }

    public init(data: Data) throws {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        self = try d.decode(Backup.self, from: data)
    }
}
