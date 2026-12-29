import Foundation

public struct GeoPoint: Equatable, Sendable {
    public var latitude: Double, longitude: Double

    public init(_ latitude: Double, _ longitude: Double) { self.latitude = latitude; self.longitude = longitude }

    /// `nil` pour 0, 0 : le Commander l'envoie quand la position est inconnue.
    public init?(known latitude: Float?, _ longitude: Float?) {
        guard let latitude, let longitude, abs(latitude) > 0.001 || abs(longitude) > 0.001,
              abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        self.init(Double(latitude), Double(longitude))
    }

    /// Mètres vers l'est et vers le nord. Exact à l'échelle d'une ville, suffisant pour des segments de route.
    func offset(to p: GeoPoint) -> (x: Double, y: Double) {
        let k = 111_195.0
        return ((p.longitude - longitude) * k * cos(latitude * .pi / 180), (p.latitude - latitude) * k)
    }

    public func distance(to p: GeoPoint) -> Double { let d = offset(to: p); return (d.x * d.x + d.y * d.y).squareRoot() }
}

/// Étape telle que Plans la donne : l'instruction s'applique au début du tracé.
public struct RouteStep: Sendable {
    public var instruction: String
    public var points: [GeoPoint]
    public init(_ instruction: String, _ points: [GeoPoint]) { self.instruction = instruction; self.points = points }
}

/// Route à venir, en mètres autour de la voiture : `x` vers la droite, `y` vers l'avant.
public struct RouteAhead: Equatable, Sendable {
    public struct Spot: Equatable, Sendable {
        public var x: Double, y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }
    public var path: [Spot]
    public var travelled: [Spot]
    /// La prochaine manœuvre et les suivantes, distances depuis la voiture.
    public var turns: [NextTurn]
    /// Rue actuelle ; vide si elle est inconnue.
    public var road: String
    /// Place des manœuvres sur le tracé.
    public var spots: [Spot]
}

/// Suit un itinéraire : où en est la voiture, et quelle est la prochaine manœuvre.
public struct RouteGuide: Sendable {
    struct Event: Sendable { var at: Double; var maneuver: Maneuver; var road: String }

    private var points: [GeoPoint] = []
    /// Mètres depuis le départ, pour chaque point.
    private var along: [Double] = []
    private(set) var events: [Event] = []
    public private(set) var progress: Double?
    /// Rue empruntée à partir de chaque étape ; vide si Plans ne la nomme pas.
    private var streets: [(at: Double, name: String)] = []
    /// Écart au tracé lors de la dernière position, en mètres.
    public private(set) var deviation = 0.0

    public init?(_ steps: [RouteStep]) {
        for step in steps {
            let at = along.last ?? 0
            let angle = Self.angle(from: points, to: step.points)
            for p in step.points where points.last.map({ $0.distance(to: p) > 0.1 }) ?? true {
                along.append((along.last ?? 0) + (points.last?.distance(to: p) ?? 0))
                points.append(p)
            }
            if !step.instruction.isEmpty { streets.append((at, Self.street(step.instruction))) }
            if let maneuver = Maneuver(instruction: step.instruction, angle: angle), maneuver != .arrive {
                events.append(Event(at: at, maneuver: maneuver, road: Self.road(step.instruction)))
            }
        }
        guard points.count > 1, let end = along.last else { return nil }
        events.append(Event(at: end, maneuver: .arrive, road: ""))
    }

    /// Prochaine manœuvre depuis cette position.
    public mutating func update(_ p: GeoPoint) -> NextTurn? {
        // D'abord près de la dernière position : un tracé peut se croiser ou revenir sur ses pas.
        var best = nearest(p, in: progress.map { $0 - 200...$0 + 2_000 })
        if best.distance > 60 { best = nearest(p, in: nil) }
        deviation = best.distance
        progress = best.at
        return next(at: best.at)
    }

    public func next(at: Double) -> NextTurn? { coming(at, 1).first }

    /// Les prochaines manœuvres ; au bout, il reste l'arrivée.
    private func coming(_ at: Double, _ count: Int) -> [NextTurn] {
        let next = events.filter { $0.at > at + 5 }.prefix(count)
        return (next.isEmpty ? events.suffix(1) : Array(next)).map { NextTurn($0.maneuver, distance: max(0, $0.at - at), road: $0.road) }
    }

    private func index(_ at: Double) -> Int {
        var low = 1, high = along.count - 1
        while low < high { let mid = (low + high) / 2; if along[mid] < at { low = mid + 1 } else { high = mid } }
        return low
    }

    private func point(_ at: Double) -> GeoPoint {
        let i = index(at), a = points[i - 1], b = points[i], length = along[i] - along[i - 1]
        let t = length > 0 ? min(1, max(0, (at - along[i - 1]) / length)) : 0
        return GeoPoint(a.latitude + t * (b.latitude - a.latitude), a.longitude + t * (b.longitude - a.longitude))
    }

    /// La route vue de la voiture, `at` mètres après le départ.
    public func ahead(at: Double, reach: Double = 1100, behind: Double = 200) -> RouteAhead {
        let end = along.last ?? 0, at = min(end, max(0, at)), car = point(at)
        // Sens moyen sur quelques mètres : le dessin pivote sans à-coups dans un virage.
        let way = point(max(0, at - 8)).offset(to: point(min(end, at + 12)))
        let length = max(0.001, (way.x * way.x + way.y * way.y).squareRoot()), fx = way.x / length, fy = way.y / length
        func local(_ p: GeoPoint) -> RouteAhead.Spot {
            let d = car.offset(to: p)
            return .init(x: d.x * fy - d.y * fx, y: d.x * fx + d.y * fy)
        }
        func trace(_ from: Double, _ to: Double) -> [RouteAhead.Spot] {
            guard to > from else { return [] }
            let inside = (index(from)..<max(index(from), index(to))).filter { along[$0] > from && along[$0] < to }.map { points[$0] }
            return ([point(from)] + inside + [point(to)]).map(local)
        }
        return RouteAhead(path: trace(at, min(end, at + reach)), travelled: trace(max(0, at - behind), at),
                          turns: coming(at, 4), road: streets.last { $0.at <= at + 5 }?.name ?? "",
                          spots: events.filter { $0.at > at + 5 && $0.at <= at + reach }.map { local(point($0.at)) })
    }

    private func nearest(_ p: GeoPoint, in range: ClosedRange<Double>?) -> (at: Double, distance: Double) {
        var best = (at: 0.0, distance: Double.infinity)
        for i in 1..<points.count {
            if let range, along[i] < range.lowerBound || along[i - 1] > range.upperBound { continue }
            let b = points[i - 1].offset(to: points[i]), q = points[i - 1].offset(to: p)
            let length = b.x * b.x + b.y * b.y
            let t = length > 0 ? min(1, max(0, (q.x * b.x + q.y * b.y) / length)) : 0
            let dx = q.x - t * b.x, dy = q.y - t * b.y, d = (dx * dx + dy * dy).squareRoot()
            if d < best.distance { best = (along[i - 1] + t * (along[i] - along[i - 1]), d) }
        }
        return best
    }

    /// Changement de cap entre la fin d'un tracé et le début du suivant ; positif vers la droite.
    private static func angle(from a: [GeoPoint], to b: [GeoPoint]) -> Double {
        func heading(_ p: GeoPoint, _ q: GeoPoint) -> Double { let d = p.offset(to: q); return atan2(d.x, d.y) * 180 / .pi }
        // À une vingtaine de mètres du croisement, l'arrondi du virage ne compte plus.
        guard let corner = b.first, let before = a.last(where: { $0.distance(to: corner) > 20 }) ?? a.first,
              let after = b.first(where: { $0.distance(to: corner) > 20 }) ?? b.last, before != corner, after != corner else { return 0 }
        var d = heading(corner, after) - heading(before, corner)
        while d > 180 { d -= 360 }
        while d < -180 { d += 360 }
        return d
    }

    /// Nom de la rue où mène l'instruction, sans les numéros de sortie ni les directions.
    static func street(_ text: String) -> String {
        for mark in [" sur ", " rejoindre ", "Rejoignez ", " onto "] {
            guard let r = text.range(of: mark) else { continue }
            let name = String(text[r.upperBound...]).components(separatedBy: " vers ")[0]
            return name.range(of: #"^\d+([.,]\d+)? ?k?m\b"#, options: .regularExpression) == nil ? name : ""
        }
        return ""
    }

    private static let ordinals = ["premi", "deuxi", "troisi", "quatri", "cinqui", "sixi", "septi", "huiti"]

    /// La partie utile de la phrase : rue, direction ou numéro de sortie.
    static func road(_ text: String) -> String {
        var parts: [String] = []
        let low = text.lowercased()
        if low.contains("rond-point"), let i = ordinals.firstIndex(where: { low.contains($0) }) {
            parts.append(i == 0 ? "1re sortie" : "\(i + 1)e sortie")
        } else if low.contains("rond-point"), let r = low.range(of: #"\d+(?= ?(re|ère|er|e|è|ème|eme|nde?) sortie)"#, options: .regularExpression), let n = Int(low[r]) {
            parts.append(n == 1 ? "1re sortie" : "\(n)e sortie")
        } else if let r = text.range(of: #"sortie \d+\w?"#, options: [.regularExpression, .caseInsensitive]) {
            parts.append("Sortie " + text[r].dropFirst(7))
        }
        for mark in [" sur ", " rejoindre ", "Rejoignez ", " vers ", " direction de ", " onto ", " toward "] {
            guard let r = text.range(of: mark) else { continue }
            parts.append(String(text[r.upperBound...]))
            break
        }
        return parts.joined(separator: " · ")
    }
}

public extension Maneuver {
    /// D'après la phrase de Plans, sinon d'après l'angle. `nil` : rien à annoncer.
    init?(instruction: String, angle: Double) {
        let t = instruction.lowercased()
        func has(_ words: String...) -> Bool { words.contains(where: t.contains) }
        guard !t.isEmpty else { return nil }
        if has("rond-point", "roundabout") { self = .roundabout; return }
        if has("demi-tour", "u-turn") { self = .uTurn; return }
        if has("vous garer", "arriverez", "êtes arrivé", "la destination se trouve", "prepare to park", "arrive at", "destination is on") { self = .arrive; return }
        if has("légèrement à droite", "restez à droite", "serrez à droite", "slight right", "keep right") { self = .slightRight; return }
        if has("légèrement à gauche", "restez à gauche", "serrez à gauche", "slight left", "keep left") { self = .slightLeft; return }
        if has("sortie", "exit") { self = angle < -10 || has("à gauche", "left") ? .slightLeft : .slightRight; return }
        if has("tournez à droite", "turn right") { self = .right; return }
        if has("tournez à gauche", "turn left") { self = .left; return }
        switch angle {
        case ..<(-150), 150...: self = .uTurn
        case ..<(-45): self = .left
        case 45...: self = .right
        case ..<(-20): self = .slightLeft
        case 20...: self = .slightRight
        default: return nil
        }
    }
}
