import CoreGraphics
import Foundation

/// Réglages des styles Halo, Ruban, Affiche, Duo et Ville. Chacun n'utilise que ceux qui le concernent.
public struct StyleOptions: Codable, Equatable, Sendable {
    public enum Place: String, Codable, CaseIterable, Sendable, Identifiable {
        case left, right
        public var id: String { rawValue }
        public var title: String { self == .left ? "À gauche" : "À droite" }
    }

    /// Vitesses visibles sur le ruban.
    public enum Span: String, Codable, CaseIterable, Sendable, Identifiable {
        case near, medium, far
        public var id: String { rawValue }
        public var speeds: Double { self == .near ? 60 : self == .medium ? 100 : 140 }
        public var title: String { "\(Int(speeds)) km/h" }
    }

    public enum Panel: String, Codable, CaseIterable, Sendable, Identifiable {
        case neutral, blue, teal, purple, pink, coral
        public var id: String { rawValue }
        public var accent: Accent? { Accent(rawValue: rawValue) }
        public var title: String {
            switch self {
            case .neutral: return "Noir et blanc"
            case .blue: return "Bleu"
            case .teal: return "Turquoise"
            case .purple: return "Violet"
            case .pink: return "Rose"
            case .coral: return "Corail"
            }
        }
    }

    /// Longueur de route visible sur le tracé, en mètres.
    public enum Reach: String, Codable, CaseIterable, Sendable, Identifiable {
        case auto, near, medium, far
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .auto: return "Automatique"
            case .near: return "250 m"
            case .medium: return "500 m"
            case .far: return "1 km"
            }
        }
        /// En automatique, par paliers : le prochain virage reste visible, sans zoom permanent.
        public func meters(next distance: Double?) -> Double {
            switch self {
            case .auto: return [200, 350, 600, 1000].first { $0 >= (distance ?? 350) * 1.2 } ?? 1000
            case .near: return 250
            case .medium: return 500
            case .far: return 1000
            }
        }
    }

    public var count = 5
    public var speed = Bento.SpeedSize.large
    public var gauge = Bento.Step.medium
    public var place = Place.left
    public var showsTrip = true
    public var span = Span.medium
    public var showsZones = true
    public var showsLines = true
    public var panel = Panel.teal
    /// Fond assombri plutôt que plein.
    public var isSoft = false
    /// Le panneau prend la couleur du dépassement.
    public var reacts = true
    public var showsPath = true
    public var reach = Reach.auto
    /// Manœuvres annoncées après la prochaine.
    public var following = 2
    public var showsRoad = true
    public static let followings = [0, 1, 2]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        count = read(.count, count); speed = read(.speed, speed); gauge = read(.gauge, gauge); place = read(.place, place)
        showsTrip = read(.showsTrip, showsTrip); span = read(.span, span); showsZones = read(.showsZones, showsZones)
        showsLines = read(.showsLines, showsLines); panel = read(.panel, panel)
        isSoft = read(.isSoft, isSoft); reacts = read(.reacts, reacts)
        showsPath = read(.showsPath, showsPath); reach = read(.reach, reach); showsRoad = read(.showsRoad, showsRoad)
        let next = read(.following, following)
        following = Self.followings.contains(next) ? next : following
    }

    public var gaugeThickness: Double { gauge == .small ? 5 : gauge == .medium ? 10 : 16 }
}

public extension FaceStyle {
    /// Styles à infos en texte, placées par `StyleLayout`.
    var isFree: Bool { self != .classic && self != .bento }

    /// Nombres d'infos proposés.
    var counts: [Int] {
        switch self {
        case .classic, .bento: return []
        case .halo, .ribbon: return [0, 2, 4]
        case .poster: return [0, 3, 4, 5, 6]
        case .duo: return [0, 2, 4, 6]
        case .city: return [0, 2, 3, 4, 5, 6]
        }
    }
}

public extension Face {
    /// Nombre d'infos du style, au plus proche en dessous de celui choisi.
    var textCount: Int { style.counts.last { $0 <= options.count } ?? 0 }

    var speedPoints: Double {
        switch style {
        case .classic: return 124
        case .bento: return bento.speed.points
        default: return options.speed.points
        }
    }
}

/// Place des éléments d'un style libre, sur la grille de 1000 × 463.
public struct StyleLayout: Equatable, Sendable {
    public private(set) var center: CGRect
    public private(set) var cells: [CGRect] = []
    /// Milieu du panneau d'édition.
    public private(set) var edit: CGPoint
    public private(set) var headerY = 30.0
    /// Milieu et largeur de la ligne du bas.
    public private(set) var footer: CGPoint
    public private(set) var footerWidth = 380.0
    /// Virage annoncé, et infos qu'il recouvre ; `nil` : pas de place, il passe en bandeau.
    public private(set) var turn: CGRect?
    public private(set) var covered: Set<Int> = []
    /// Jauge, pour les styles qui l'ont à part.
    public private(set) var gauge: CGRect?
    /// Panneau de Duo, sans les débords.
    public private(set) var panel: CGRect?
    /// Manœuvres et tracé de Ville.
    public private(set) var guide: CGRect?
    public private(set) var map: CGRect?

    /// - Parameter focused: vitesse seule, sans les infos.
    public init(_ face: Face, focused: Bool = false, turnRight: Bool = false) {
        let count = focused ? 0 : face.textCount, mirrored = face.options.place == .right
        func place(_ r: CGRect) -> CGRect { mirrored ? CGRect(x: 1000 - r.maxX, y: r.minY, width: r.width, height: r.height) : r }
        switch face.style {
        case .classic, .bento, .halo:
            center = CGRect(x: 270, y: 50, width: 460, height: 350)
            edit = CGPoint(x: 500, y: 240)
            footer = CGPoint(x: 500, y: 428)
            let all = [CGRect(x: 84, y: 56, width: 170, height: 64), CGRect(x: 746, y: 56, width: 170, height: 64),
                       CGRect(x: 84, y: 344, width: 170, height: 64), CGRect(x: 746, y: 344, width: 170, height: 64)]
            cells = Array(all.prefix(count))
            if !focused {
                turn = CGRect(x: turnRight ? 746 : 84, y: 76, width: 170, height: 312)
                covered = turnRight ? [1, 3] : [0, 2]
            }
        case .ribbon:
            center = CGRect(x: 270, y: 30, width: 460, height: 300)
            edit = CGPoint(x: 500, y: 220)
            headerY = 18
            footer = CGPoint(x: 500, y: 441)
            let w = 142.0, y = 352.0
            let xs = count == 2 ? [68, 932 - w] : [68, 80 + w, 920 - 2 * w, 932 - w]
            cells = xs.prefix(count).map { CGRect(x: $0, y: y, width: w, height: 64) }
            if !focused { turn = CGRect(x: turnRight ? 742 : 68, y: 24, width: 190, height: 170) }
        case .poster:
            headerY = 17
            footer = CGPoint(x: 500, y: 441)
            if count == 0 {
                center = CGRect(x: 230, y: 34, width: 540, height: 390)
                edit = CGPoint(x: 500, y: 236)
            } else {
                center = place(CGRect(x: 68, y: 34, width: 520, height: 390))
                edit = CGPoint(x: center.midX, y: 236)
                let list = place(CGRect(x: 664, y: 36, width: 268, height: 384))
                let row = list.height / Double(count)
                cells = (0..<count).map { CGRect(x: list.minX, y: list.minY + row * Double($0), width: list.width, height: row) }
                gauge = place(CGRect(x: 610, y: 120, width: 24, height: 290))
                turn = list; covered = Set(0..<count)
            }
        case .duo:
            headerY = 24
            if count == 0 {
                panel = CGRect(x: 0, y: 0, width: 1000, height: 463)
                center = CGRect(x: 230, y: 46, width: 540, height: 350)
                edit = CGPoint(x: 500, y: 240)
                footer = CGPoint(x: 500, y: 430)
            } else {
                panel = place(CGRect(x: 0, y: 0, width: 548, height: 463))
                center = place(CGRect(x: 68, y: 46, width: 460, height: 370))
                edit = CGPoint(x: center.midX, y: 240)
                let area = place(CGRect(x: 590, y: 30, width: 342, height: face.ring == .none ? 370 : 320))
                let rows = Double(count / 2), height = area.height / rows
                cells = (0..<count).map { CGRect(x: area.minX + Double($0 % 2) * 171, y: area.minY + height * Double($0 / 2), width: 171, height: height) }
                if face.ring != .none { gauge = CGRect(x: area.minX, y: 366, width: 342, height: 24) }
                footer = CGPoint(x: area.midX, y: 428); footerWidth = 342
                turn = area; covered = Set(0..<count)
            }
        case .city:
            headerY = 18
            footer = CGPoint(x: 500, y: 441)
            guard !focused else {
                center = CGRect(x: 270, y: 40, width: 460, height: 370)
                edit = CGPoint(x: 500, y: 240)
                return
            }
            let height = count == 0 ? 384.0 : 306
            center = place(CGRect(x: 68, y: 34, width: 242, height: height))
            edit = CGPoint(x: center.midX, y: 218)
            if face.options.showsPath {
                map = place(CGRect(x: 326, y: 34, width: 226, height: height))
                guide = place(CGRect(x: 576, y: 34, width: 356, height: height))
            } else {
                guide = place(CGRect(x: 350, y: 34, width: 582, height: height))
            }
            let w = 864 / Double(max(1, count))
            cells = (0..<count).map { CGRect(x: 68 + w * Double($0), y: 352, width: w, height: 64) }
        }
    }
}
