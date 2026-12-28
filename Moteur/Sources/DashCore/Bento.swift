import CoreGraphics
import Foundation

/// Dessin d'un cadran.
public enum FaceStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case classic, bento, halo, ribbon, poster, duo, city
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .classic: return "Classique"
        case .bento: return "Bento"
        case .halo: return "Halo"
        case .ribbon: return "Ruban"
        case .poster: return "Affiche"
        case .duo: return "Duo"
        case .city: return "Ville"
        }
    }
}

/// Réglages propres au style Bento.
public struct Bento: Codable, Equatable, Sendable {
    /// Bande sous la vitesse.
    public enum Strip: String, Codable, CaseIterable, Sendable, Identifiable {
        case infos, trip, hidden
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .infos: return "4 infos"
            case .trip: return "Résumé du trajet"
            case .hidden: return "Masquée"
            }
        }
    }

    public enum SpeedSize: String, Codable, CaseIterable, Sendable, Identifiable {
        case standard, large, giant
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .standard: return "Normale"
            case .large: return "Grande"
            case .giant: return "Géante"
            }
        }
        public var points: Double { self == .standard ? 124 : self == .large ? 146 : 168 }
    }

    /// Trois crans, du plus discret au plus marqué.
    public enum Step: String, Codable, CaseIterable, Sendable, Identifiable {
        case small, medium, large
        public var id: String { rawValue }
        func pick(_ small: Double, _ medium: Double, _ large: Double) -> Double {
            self == .small ? small : self == .medium ? medium : large
        }
    }

    public enum CardColor: String, Codable, CaseIterable, Sendable, Identifiable {
        case neutral, tinted, topLeft, bottomLeft, topRight, bottomRight, all
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .neutral: return "Neutres"
            case .tinted: return "Teintées"
            case .topLeft: return "Vive en haut à gauche"
            case .bottomLeft: return "Vive en bas à gauche"
            case .topRight: return "Vive en haut à droite"
            case .bottomRight: return "Vive en bas à droite"
            case .all: return "Toutes vives"
            }
        }
    }

    public var strip = Strip.infos
    public var speed = SpeedSize.large
    public var color = CardColor.neutral
    public var gauge = Step.medium
    public var corners = Step.medium
    public var spacing = Step.medium
    public var sides = Step.medium

    public var cornerRadius: Double { corners.pick(8, 24, 40) }
    public var gap: Double { spacing.pick(6, 12, 20) }
    public var sideWidth: Double { sides.pick(172, 200, 228) }
    public var gaugeThickness: Double { gauge.pick(5, 10, 16) }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        strip = read(.strip, strip); speed = read(.speed, speed); color = read(.color, color); gauge = read(.gauge, gauge)
        corners = read(.corners, corners); spacing = read(.spacing, spacing); sides = read(.sides, sides)
    }

    /// Carte pleine de couleur, à texte inversé.
    public func isVivid(_ slot: SlotRef, last: Int) -> Bool {
        switch color {
        case .neutral, .tinted: return false
        case .all: return slot.place != .arc
        case .topLeft: return slot == SlotRef(.left, 0)
        case .bottomLeft: return slot == SlotRef(.left, last)
        case .topRight: return slot == SlotRef(.right, 0)
        case .bottomRight: return slot == SlotRef(.right, last)
        }
    }
}

/// Place des cartes, sur la grille de 1000 × 463. Les cartes remplissent toute la hauteur ; un côté vide revient au centre.
public struct BentoLayout: Equatable, Sendable {
    public static let area = CGRect(x: 68, y: 33, width: 864, height: 397)
    static let stripHeight = 64.0

    public private(set) var left: CGRect?
    public private(set) var right: CGRect?
    public private(set) var center: CGRect
    public private(set) var strip: CGRect?
    private var cards: [SlotRef: CGRect] = [:]

    /// - Parameter turnSide: côté réservé à l'annonce d'un virage, même s'il est vide.
    public init(_ face: Face, showsStrip: Bool, turnSide: SlotRef.Place? = nil) {
        let area = Self.area, gap = face.bento.gap, width = face.bento.sideWidth
        center = area
        if face.left.layout != .empty || turnSide == .left {
            left = CGRect(x: area.minX, y: area.minY, width: width, height: area.height)
            center.origin.x += width + gap; center.size.width -= width + gap
        }
        if face.right.layout != .empty || turnSide == .right {
            right = CGRect(x: area.maxX - width, y: area.minY, width: width, height: area.height)
            center.size.width -= width + gap
        }
        if showsStrip {
            strip = CGRect(x: center.minX, y: area.maxY - Self.stripHeight, width: center.width, height: Self.stripHeight)
            center.size.height -= Self.stripHeight + gap
        }
        if let left { add(face.left.layout, .left, left, gap) }
        if let right { add(face.right.layout, .right, right, gap) }
        if let strip {
            for i in 0..<4 {
                cards[SlotRef(.arc, i)] = CGRect(x: strip.minX + strip.width / 4 * Double(i), y: strip.minY,
                                                 width: strip.width / 4, height: strip.height)
            }
        }
    }

    public func rect(_ slot: SlotRef) -> CGRect? { cards[slot] }

    /// Une grande vaut deux rangées ; les rondes vont par paires.
    private mutating func add(_ layout: SideLayout, _ place: SlotRef.Place, _ column: CGRect, _ gap: Double) {
        let rows = layout.slots.reduce(0.0) { $0 + ($1 == .large ? 2 : $1 == .wide ? 1 : 0.5) }
        guard rows > 0 else { return }
        let row = (column.height - gap * (rows - 1)) / rows, half = (column.width - gap) / 2
        var y = column.minY, second = false
        for (i, size) in layout.slots.enumerated() {
            let height = size == .large ? 2 * row + gap : row
            cards[SlotRef(place, i)] = CGRect(x: column.minX + (size == .small && second ? half + gap : 0), y: y,
                                              width: size == .small ? half : column.width, height: height)
            if size == .small { second.toggle() }
            if size != .small || !second { y += height + gap }
        }
    }
}
