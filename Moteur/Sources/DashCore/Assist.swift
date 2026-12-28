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

    /// Remplissage des chiffres de la vitesse : un seul à la fois.
    public enum Fill: String, Codable, CaseIterable, Sendable, Identifiable {
        case none, colors, shine, liquid, neon
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .none: return "Normaux"
            case .colors: return "Colorés"
            case .shine: return "Reflet"
            case .liquid: return "Liquide"
            case .neon: return "Néon"
            }
        }
    }

    /// Décors autour des chiffres, cumulables.
    public enum Decor: String, Codable, CaseIterable, Sendable, Identifiable {
        case trail, sparks, outline, waves, aurora
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .trail: return "Traînée de vitesse"
            case .sparks: return "Étincelles"
            case .outline: return "Contour qui court"
            case .waves: return "Ondes"
            case .aurora: return "Aurore"
            }
        }
    }

    /// Dessins posés sur l'écran, cumulables.
    public private(set) var shapes: [Shape]
    public var hue: Hue
    public var fill = Fill.none
    public private(set) var decors: [Decor] = []
    public var flames = Flames.none
    public var thickness = Bento.Step.medium
    public var strength = Bento.Step.medium
    public var pace = Bento.Step.medium
    /// Traits séparés plutôt qu'une ligne continue.
    public var isDashed = false
    /// Défile plus vite quand la voiture va plus vite.
    public var followsSpeed = true

    public init(_ shapes: [Shape], _ hue: Hue, fill: Fill = .none, decors: [Decor] = [], flames: Flames = .none) {
        self.shapes = Shape.allCases.filter(shapes.contains); self.hue = hue; self.fill = fill; self.flames = flames
        self.decors = Decor.allCases.filter(decors.contains)
    }

    private enum CodingKeys: String, CodingKey { case shapes, hue, fill, decors, flames, thickness, strength, pace, isDashed, followsSpeed }

    public subscript(_ shape: Shape) -> Bool {
        get { shapes.contains(shape) }
        set { shapes = Shape.allCases.filter { $0 == shape ? newValue : shapes.contains($0) } }
    }

    public subscript(_ decor: Decor) -> Bool {
        get { decors.contains(decor) }
        set { decors = Decor.allCases.filter { $0 == decor ? newValue : decors.contains($0) } }
    }

    public var touchesDigits: Bool { fill != .none || !decors.isEmpty || flames != .none }
    public var isEmpty: Bool { shapes.isEmpty && !touchesDigits }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        // Avant le choix du remplissage : colorés ou non.
        enum Old: String, CodingKey { case colorsDigits }
        let colored = (try? decoder.container(keyedBy: Old.self).decode(Bool.self, forKey: .colorsDigits)) ?? false
        self.init(read(.shapes, [.contour]), read(.hue, .blue), fill: read(.fill, colored ? .colors : .none),
                  decors: read(.decors, []), flames: read(.flames, .none))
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

    func hands(_ level: Level) -> HandsEffect? {
        let effect = level == .critical ? handsUrgent : handsFirst
        return level == .normal || effect.shapes.isEmpty ? nil : effect
    }

    func effect(_ assist: Assist) -> AssistEffect { assist == .cruise ? cruiseEffect : autoEffect }
}

/// Animation quand la voiture demande les mains sur le volant.
public struct HandsEffect: Codable, Equatable, Sendable {
    public enum Shape: String, Codable, CaseIterable, Sendable, Identifiable {
        case hands, edges, contour, wave, digits, full
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .hands: return "Les mains se posent"
            case .edges: return "Bords qui battent"
            case .contour: return "Contour qui se vide"
            case .wave: return "Vague montante"
            case .digits: return "Chiffres en alerte"
            case .full: return "Volant plein écran"
            }
        }
    }

    /// Cumulables ; le plein écran remplace les autres.
    public private(set) var shapes: [Shape]
    public var strength = Bento.Step.medium
    public var pace = Bento.Step.medium

    public init(_ shapes: [Shape], pace: Bento.Step = .medium) {
        self.shapes = Shape.allCases.filter(shapes.contains); self.pace = pace
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        self.init(read(.shapes, []), pace: read(.pace, .medium))
        strength = read(.strength, strength)
    }

    public subscript(_ shape: Shape) -> Bool {
        get { shapes.contains(shape) }
        set { shapes = Shape.allCases.filter { $0 == shape ? newValue : shapes.contains($0) } }
    }

    /// Dessinée en ce moment ? Tient compte du plein écran.
    public func draws(_ shape: Shape) -> Bool { self[shape] && (shape == .full || !self[.full]) }

    /// Battements par seconde : jamais plus de 2, bien en dessous de ce qui gêne les personnes photosensibles.
    public var beats: Double { pace == .small ? 0.6 : pace == .medium ? 1 : 1.6 }
    public var opacity: Double { strength == .small ? 0.55 : strength == .medium ? 0.8 : 1 }
}
