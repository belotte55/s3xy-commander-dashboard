import Foundation

/// Aide à la conduite en marche.
public enum Assist: String, CaseIterable, Sendable, Identifiable {
    case cruise, auto
    public var id: String { rawValue }
    public var title: String { self == .cruise ? "Régulateur" : "Conduite auto" }
}

/// Animation posée sur les vues tant qu'une aide est en marche.
public struct AssistEffect: Codable, Equatable, Sendable {
    public enum Shape: String, Codable, CaseIterable, Sendable, Identifiable {
        case contour, road, lane
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .contour: return "Contour d'écran"
            case .road: return "Route"
            case .lane: return "Lignes de voie"
            }
        }
    }

    public enum Hue: String, Codable, CaseIterable, Sendable, Identifiable {
        case rainbow, blue, teal, purple, pink, coral, neutral
        public var id: String { rawValue }
        public var accent: Accent? { Accent(rawValue: rawValue) }
        public var title: String {
            switch self {
            case .rainbow: return "Arc-en-ciel"
            case .blue: return "Bleu"
            case .teal: return "Turquoise"
            case .purple: return "Violet"
            case .pink: return "Rose"
            case .coral: return "Corail"
            case .neutral: return "Noir et blanc"
            }
        }
    }

    public enum Flames: String, Codable, CaseIterable, Sendable, Identifiable {
        case none, small, medium, large
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .none: return "Aucune"
            case .small: return "Petites"
            case .medium: return "Moyennes"
            case .large: return "Grandes"
            }
        }
        /// Part de la taille des chiffres.
        public var height: Double {
            switch self {
            case .none: return 0
            case .small: return 0.16
            case .medium: return 0.28
            case .large: return 0.42
            }
        }
    }

    /// Dessins posés sur l'écran, cumulables.
    public private(set) var shapes: [Shape]
    public var hue: Hue
    /// Chiffres de la vitesse aux couleurs de l'aide.
    public var colorsDigits = false
    public var flames = Flames.none
    public var thickness = Bento.Step.medium
    public var strength = Bento.Step.medium
    public var pace = Bento.Step.medium
    /// Traits séparés plutôt qu'une ligne continue.
    public var isDashed = false
    /// Défile plus vite quand la voiture va plus vite.
    public var followsSpeed = true

    public init(_ shapes: [Shape], _ hue: Hue, digits: Bool = false, flames: Flames = .none) {
        self.shapes = Shape.allCases.filter(shapes.contains); self.hue = hue; colorsDigits = digits; self.flames = flames
    }

    private enum CodingKeys: String, CodingKey { case shapes, hue, colorsDigits, flames, thickness, strength, pace, isDashed, followsSpeed }

    public subscript(_ shape: Shape) -> Bool {
        get { shapes.contains(shape) }
        set { shapes = Shape.allCases.filter { $0 == shape ? newValue : shapes.contains($0) } }
    }

    public var touchesDigits: Bool { colorsDigits || flames != .none }
    public var isEmpty: Bool { shapes.isEmpty && !touchesDigits }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        self.init(read(.shapes, [.contour]), read(.hue, .blue), digits: read(.colorsDigits, false), flames: read(.flames, .none))
        thickness = read(.thickness, thickness); strength = read(.strength, strength); pace = read(.pace, pace)
        isDashed = read(.isDashed, isDashed); followsSpeed = read(.followsSpeed, followsSpeed)
    }

    /// La route passe sous les chiffres : elle reste plus discrète.
    public func opacity(_ shape: Shape) -> Double {
        let base = strength == .small ? 0.5 : strength == .medium ? 0.75 : 1
        return shape == .road ? base * 0.6 : base
    }
    public var flameOpacity: Double { strength == .small ? 0.55 : strength == .medium ? 0.8 : 1 }
    public var width: Double { thickness == .small ? 5 : thickness == .medium ? 9 : 15 }

    /// Tours de couleurs par seconde.
    public func rate(speed: Double?) -> Double {
        let base = pace == .small ? 0.12 : pace == .medium ? 0.25 : 0.5
        guard followsSpeed, let speed else { return base }
        return base * min(1.6, max(0.15, speed / 90))
    }
}

public extension DashConfig {
    /// Codes envoyés par la voiture. Le sens de chacun n'est pas confirmé, donc tous se règlent.
    static let assistCodes = Array(0...15)

    func codes(_ assist: Assist) -> [Int] { assist == .cruise ? cruiseCodes : autoCodes }

    /// Un code ne peut désigner qu'une seule aide.
    mutating func setCode(_ code: Int, _ assist: Assist, _ isOn: Bool) {
        cruiseCodes.removeAll { $0 == code && (isOn || assist == .cruise) }
        autoCodes.removeAll { $0 == code && (isOn || assist == .auto) }
        guard isOn else { return }
        if assist == .cruise { cruiseCodes = (cruiseCodes + [code]).sorted() } else { autoCodes = (autoCodes + [code]).sorted() }
    }

    func assist(_ s: CarState) -> Assist? {
        guard s.gear == "D", let code = s.autopilot else { return nil }
        return autoCodes.contains(code) ? .auto : cruiseCodes.contains(code) ? .cruise : nil
    }

    func effect(_ assist: Assist) -> AssistEffect { assist == .cruise ? cruiseEffect : autoEffect }
}
