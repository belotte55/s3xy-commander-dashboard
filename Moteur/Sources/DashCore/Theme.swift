import Foundation

/// Décor posé sur les vues : personnages et effets.
public enum Theme: String, Codable, CaseIterable, Sendable, Identifiable {
    case none, storm, elements, guardians, ink, custom
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Aucun"
        case .storm: return "Orage"
        case .elements: return "Petits éléments"
        case .guardians: return "Grands gardiens"
        case .ink: return "Encre et or"
        case .custom: return "Perso"
        }
    }

    public var cast: [ThemeCharacter] {
        switch self {
        case .none, .custom: return []
        case .storm: return [.firefly]
        case .elements: return [.ember, .drop, .moss]
        case .guardians: return [.golem, .whale, .tree]
        case .ink: return [.crane, .brush]
        }
    }

    public var effectTitle: String {
        switch self {
        case .none, .custom: return "Aucun"
        case .storm: return "Éclairs et pluie fine"
        case .elements: return "Braises, bulles et feuilles"
        case .guardians: return "Lave, vagues et herbes"
        case .ink: return "Traits d'encre et feuilles d'or"
        }
    }
}

public enum ThemeCharacter: String, Codable, CaseIterable, Sendable, Identifiable {
    case firefly, ember, drop, moss, golem, whale, tree, crane, brush
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .firefly: return "Zébulon, la luciole d'orage"
        case .ember: return "Tison, la braise"
        case .drop: return "Plouf, la goutte"
        case .moss: return "Mousse, la plante"
        case .golem: return "Basalte, le golem"
        case .whale: return "Houle, la baleine"
        case .tree: return "Racine, l'arbre qui marche"
        case .crane: return "Origane, la grue en papier"
        case .brush: return "Lavis, le pinceau"
        }
    }
}

/// Image choisie par l'utilisateur. Le fichier est rangé par l'app sous le même identifiant.
public struct ThemePicture: Codable, Equatable, Sendable, Identifiable {
    public enum Gesture: String, Codable, CaseIterable, Sendable, Identifiable {
        case none, hop, sway, spin, pulse
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .none: return "Aucune"
            case .hop: return "Sautille"
            case .sway: return "Se balance"
            case .spin: return "Tourne sur elle-même"
            case .pulse: return "Gonfle"
            }
        }
    }

    public let id: UUID
    public var name: String
    public var isOn = true
    public var size = Bento.Step.large
    public var gesture = Gesture.hop
    public var isMirrored = false

    public init(id: UUID, name: String) { self.id = id; self.name = name }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        id = try c.decode(UUID.self, forKey: .id); name = read(.name, "Image")
        isOn = read(.isOn, isOn); size = read(.size, size); gesture = read(.gesture, gesture); isMirrored = read(.isMirrored, isMirrored)
    }

    /// Part de la place disponible.
    public var scale: Double { size == .small ? 0.62 : size == .medium ? 0.8 : 1 }
}

public struct ThemeOptions: Codable, Equatable, Sendable {
    /// Ce qui bouge quand la voiture roule.
    public enum Driving: String, Codable, CaseIterable, Sendable, Identifiable {
        case full, calm, hidden
        public var id: String { rawValue }
        public var title: String { self == .full ? "Tout animer" : self == .calm ? "Calme" : "Masquer" }
    }

    public enum Entrance: String, Codable, CaseIterable, Sendable, Identifiable {
        case pop, stay
        public var id: String { rawValue }
        public var title: String { self == .pop ? "Surgissent au hasard" : "Toujours visibles" }
    }

    public var theme = Theme.none
    public var entrance = Entrance.pop
    public var showsEffects = true
    public static let maxPictures = 20
    /// Images du thème Perso.
    public var pictures: [ThemePicture] = []
    /// Effets du thème Perso, empruntés à un autre thème.
    public var borrowed = Theme.none
    /// Personnages masqués, tous thèmes confondus.
    public private(set) var hidden: [ThemeCharacter] = []
    public var size = Bento.Step.medium
    public var strength = Bento.Step.medium
    /// Fréquence des petites animations.
    public var pace = Bento.Step.medium
    public var driving = Driving.calm

    public init(_ theme: Theme = .none) { self.theme = theme }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        theme = read(.theme, theme); showsEffects = read(.showsEffects, showsEffects); hidden = read(.hidden, hidden)
        pictures = read(.pictures, pictures); borrowed = read(.borrowed, borrowed)
        entrance = read(.entrance, entrance); size = read(.size, size); strength = read(.strength, strength); pace = read(.pace, pace); driving = read(.driving, driving)
    }

    /// Ce personnage est-il montré ?
    public subscript(_ character: ThemeCharacter) -> Bool {
        get { !hidden.contains(character) }
        set { hidden = ThemeCharacter.allCases.filter { $0 == character ? !newValue : hidden.contains($0) } }
    }

    public var cast: [ThemeCharacter] { theme.cast.filter { self[$0] } }
    /// Thème dont on dessine les effets.
    public var effects: Theme {
        if theme == .custom { return borrowed == .custom ? .none : borrowed }
        return showsEffects ? theme : .none
    }
    public var scale: Double { size == .small ? 0.75 : size == .medium ? 1 : 1.18 }
    public var opacity: Double { strength == .small ? 0.35 : strength == .medium ? 0.6 : 0.9 }
    /// Une apparition par tranche de tant de secondes, à un moment tiré au hasard.
    public var popEvery: Double { pace == .small ? 14 : pace == .medium ? 8 : 4.5 }
    /// Secondes entre deux petites animations d'un même personnage.
    public var period: Double { pace == .small ? 20 : pace == .medium ? 11 : 6 }
}
