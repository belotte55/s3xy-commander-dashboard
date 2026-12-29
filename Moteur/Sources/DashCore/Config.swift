import Foundation

public enum ComplicationSize: String, Codable, Sendable { case small, wide, large, text, corner }

public enum Complication: String, Codable, CaseIterable, Sendable, Identifiable {
    case battery, range, pedal, regenMax, cells, rearMotor, frontMotor, outside, auxVolts
    case power, packVolts, consumption, clock, arrival
    case trip, car, batteryDetail, powerCurve
    case charge, chargePower, chargeTo80, tilt, per100, nextTurn
    case journey, trend, chargeAdded, chargeCurve, chargeEnd
    case realRange, batteryPrep, powerAvailable, media, climate, gforce, cost, month, lamps, wipers
    case peakPower, peakSpeed, peakRearMotor, peakFrontMotor, peakCells, peakOutside, peakPackVolts, peakAuxVolts, peaks
    case peakBattery, peakRange, peakRealRange, peakRegenMax, peakPowerAvailable, peakChargePower, peakPer100, peakCellSpread, peakBrakes, peakCoolant, peakAltitude, peakPhone
    case cellBalance, regenTrip, regenLifetime, handsOn, autopilot, brakes, torqueSplit, coolant, fastCharge
    case fan, volume, songProgress, altitude, climb, compass
    case turnDistance, arrivalTime, distanceLeft
    case phone
    /// Emplacement laissé vide.
    case blank

    public var id: String { rawValue }

    /// Tailles possibles ; `.text` pour les infos qui tiennent en une valeur. Un coin accepte les mêmes, et l'inclinaison.
    public var sizes: [ComplicationSize] {
        switch self {
        case .tilt: return drawnSizes + [.corner]
        case .battery, .range, .pedal, .regenMax, .cells, .rearMotor, .frontMotor, .outside, .auxVolts, .power, .packVolts,
             .consumption, .clock, .arrival, .trip, .chargePower, .chargeTo80, .per100, .nextTurn, .trend, .chargeAdded,
             .realRange, .powerAvailable, .gforce, .cost, .month, .cellBalance, .regenTrip, .regenLifetime,
             .handsOn, .autopilot, .brakes, .torqueSplit, .coolant, .fastCharge, .fan, .volume, .songProgress,
             .altitude, .climb, .compass, .turnDistance, .arrivalTime, .distanceLeft, .phone, .blank: return drawnSizes + [.text, .corner]
        default: return drawnSizes
        }
    }

    private var drawnSizes: [ComplicationSize] {
        switch self {
        case .blank: return [.small, .wide, .large]
        case .wipers, .handsOn, .songProgress, .climb: return [.wide]
        case .cellBalance, .brakes, .coolant, .altitude, .compass, .phone: return [.small, .wide, .large]
        case .fan, .volume: return [.small, .wide]
        case .regenTrip, .regenLifetime, .autopilot, .torqueSplit, .fastCharge: return [.wide, .large]
        case .peakPower, .peakSpeed, .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .peakPackVolts, .peakAuxVolts,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakPowerAvailable, .peakChargePower, .peakPer100, .peakCellSpread, .peakBrakes, .peakCoolant, .peakAltitude, .peakPhone:
            return [.wide, .large]
        case .peaks: return [.large]
        case .battery, .range, .pedal, .regenMax, .cells, .rearMotor, .frontMotor, .outside, .auxVolts, .per100, .powerAvailable,
             .turnDistance, .distanceLeft:
            return [.small, .wide]
        case .realRange: return [.small, .wide, .large]
        case .power, .packVolts, .consumption, .clock, .chargePower, .chargeTo80, .chargeEnd, .tilt, .cost, .arrivalTime: return [.wide]
        case .arrival, .nextTurn, .journey, .trend, .chargeAdded, .chargeCurve, .batteryPrep, .media, .climate, .gforce, .lamps: return [.wide, .large]
        case .trip, .car, .batteryDetail, .powerCurve, .charge, .month: return [.large]
        }
    }

    public static func fitting(_ size: ComplicationSize) -> [Complication] {
        allCases.filter { $0 != .blank && $0.sizes.contains(size) }
    }

    /// Choix proposés pour un emplacement, « Vide » en tête.
    public static func choices(_ size: ComplicationSize) -> [Complication] { [.blank] + fitting(size) }
}

public enum SideLayout: String, Codable, CaseIterable, Sendable, Identifiable {
    case largeTwoSmall, twoSmallLarge, wideTwoSmallWide, threeWide, largeWide, sixSmall, oneLarge, twoWide, oneWide, empty

    public var id: String { rawValue }

    public var slots: [ComplicationSize] {
        switch self {
        case .largeTwoSmall: return [.large, .small, .small]
        case .twoSmallLarge: return [.small, .small, .large]
        case .wideTwoSmallWide: return [.wide, .small, .small, .wide]
        case .threeWide: return [.wide, .wide, .wide]
        case .largeWide: return [.large, .wide]
        case .sixSmall: return Array(repeating: .small, count: 6)
        case .oneLarge: return [.large]
        case .twoWide: return [.wide, .wide]
        case .oneWide: return [.wide]
        case .empty: return []
        }
    }

    public var title: String {
        switch self {
        case .largeTwoSmall: return "Grande + 2 rondes"
        case .twoSmallLarge: return "2 rondes + grande"
        case .wideTwoSmallWide: return "Large + 2 rondes + large"
        case .threeWide: return "3 larges"
        case .largeWide: return "Grande + large"
        case .sixSmall: return "6 rondes"
        case .oneLarge: return "1 grande"
        case .twoWide: return "2 larges"
        case .oneWide: return "1 large"
        case .empty: return "Vide"
        }
    }
}

public struct Side: Codable, Equatable, Sendable {
    public private(set) var layout: SideLayout
    public private(set) var items: [Complication]

    public init(_ layout: SideLayout, _ items: [Complication] = []) {
        self.layout = .empty
        self.items = items
        change(to: layout)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(SideLayout.self, forKey: .layout), try c.decode([Complication].self, forKey: .items))
    }

    /// Change la disposition en gardant les complications qui y trouvent encore leur place.
    public mutating func change(to new: SideLayout) {
        var old = items
        var kept: [Complication?] = new.slots.map { size in
            guard let i = old.firstIndex(where: { $0.sizes.contains(size) }) else { return nil }
            return old.remove(at: i)
        }
        // Un emplacement vide cède sa place plutôt que de perdre une info.
        for (i, size) in new.slots.enumerated() where kept[i] == .blank {
            if let j = old.firstIndex(where: { $0 != .blank && $0.sizes.contains(size) }) { kept[i] = old.remove(at: j) }
        }
        for (i, size) in new.slots.enumerated() where kept[i] == nil {
            let options = Complication.fitting(size)
            kept[i] = options.first { !kept.contains($0) } ?? options[0]
        }
        layout = new
        items = kept.compactMap { $0 }
    }

    /// Remplace une complication ; si elle est déjà à côté, les deux s'échangent.
    public mutating func set(_ item: Complication, at index: Int) {
        guard items.indices.contains(index), item.sizes.contains(layout.slots[index]) else { return }
        if item != .blank, let other = items.firstIndex(of: item), items[index].sizes.contains(layout.slots[other]) {
            items[other] = items[index]
        }
        items[index] = item
    }

    /// Pose sans échange : l'appelant a déjà vérifié la taille.
    mutating func replace(_ item: Complication, at index: Int) { items[index] = item }
}

public enum ColorMode: String, Codable, CaseIterable, Sendable { case mono, single, byType }
public enum Accent: String, Codable, CaseIterable, Sendable { case blue, teal, purple, pink, coral }
public enum Appearance: String, Codable, CaseIterable, Sendable { case auto, day, night, lights }

/// Contenu du cercle central.
public enum CenterItem: String, Codable, CaseIterable, Sendable, Identifiable {
    case speed, navigation, trip, battery, charge, chargeLevel, clock
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .speed: return "Vitesse"
        case .navigation: return "Navigation"
        case .trip: return "Trajet"
        case .battery: return "Batterie"
        case .charge: return "Charge : puissance"
        case .chargeLevel: return "Charge : niveau"
        case .clock: return "Heure"
        }
    }
}

/// Prochain virage au centre de l'écran.
public struct CenterNavigation: Codable, Equatable, Sendable {
    public enum When: String, Codable, CaseIterable, Sendable, Identifiable {
        case always, near
        public var id: String { rawValue }
        public var title: String { self == .always ? "Tout le trajet" : "À l'approche d'un virage" }
    }

    /// Le reste du temps, le centre montre la vitesse.
    public var when = When.always
    public var showsSpeed = true
    public var showsRoad = true
    /// Manœuvre d'après, en petit.
    public var showsFollowing = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        when = read(.when, when); showsSpeed = read(.showsSpeed, showsSpeed)
        showsRoad = read(.showsRoad, showsRoad); showsFollowing = read(.showsFollowing, showsFollowing)
    }
}

/// Dessin des infos dans les coins du haut, en style classique.
public enum CornerStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case text, round, hidden
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .text: return "Valeurs"
        case .round: return "Rondes"
        case .hidden: return "Masqués"
        }
    }
}

/// Fond des infos de chaque côté.
public enum TileStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case filled, outline, plain
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .filled: return "Fond plein"
        case .outline: return "Contour"
        case .plain: return "Sans fond"
        }
    }
}

public enum ArcStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case full, valuesOnly, hidden
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .full: return "Arcs et valeurs"
        case .valuesOnly: return "Valeurs seules"
        case .hidden: return "Masqués"
        }
    }
}

/// Ce que montre l'anneau central.
public enum RingItem: String, Codable, CaseIterable, Sendable, Identifiable {
    case power, battery, none
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .power: return "Puissance"
        case .battery: return "Batterie"
        case .none: return "Simple cercle"
        }
    }
}

public struct SlotRef: Hashable, Sendable, Identifiable {
    public var id: SlotRef { self }
    public enum Place: Hashable, Sendable { case arc, left, right, text, corner }
    public var place: Place
    public var index: Int
    public init(_ place: Place, _ index: Int) { self.place = place; self.index = index }
}

/// Un cadran : tout ce qui se personnalise sur un écran.
public struct Face: Codable, Equatable, Sendable, Identifiable {
    public var id = UUID()
    public var name: String
    /// Désactivée, la vue garde ses réglages mais n'est plus dans le défilement.
    public fileprivate(set) var isEnabled = true
    public var center = CenterItem.speed
    public var left: Side
    public var right: Side
    /// Haut gauche, haut droite, bas gauche, bas droite.
    public private(set) var arcs: [Complication]
    /// Coins du haut en style classique : gauche, droite.
    public private(set) var corners: [Complication] = [.blank, .blank]
    public var cornerStyle = CornerStyle.text
    public var navigation = CenterNavigation()
    public var tiles = TileStyle.filled
    public var arcStyle = ArcStyle.full
    public var ring = RingItem.power
    public var style = FaceStyle.classic
    public var bento = Bento()
    /// Infos des styles à texte.
    public private(set) var texts = Face.defaultTexts
    public var options = StyleOptions()
    /// Animation du régulateur et de la conduite auto sur cette vue.
    public var showsAssist = true
    public static let defaultTexts: [Complication] = [.battery, .range, .nextTurn, .power, .per100, .cells]

    public init(_ name: String, center: CenterItem = .speed, left: Side, right: Side,
                arcs: [Complication] = [.battery, .range, .regenMax, .pedal], corners: [Complication] = [.blank, .blank],
                tiles: TileStyle = .filled, arcStyle: ArcStyle = .full, ring: RingItem = .power) {
        self.name = name; self.center = center; self.left = left; self.right = right
        self.arcs = arcs.count == 4 ? arcs : [.battery, .range, .regenMax, .pedal]
        if corners.count == 2 { self.corners = corners }
        self.tiles = tiles; self.arcStyle = arcStyle; self.ring = ring
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(String.self, forKey: .name),
                  center: (try? c.decode(CenterItem.self, forKey: .center)) ?? .speed,
                  left: try c.decode(Side.self, forKey: .left), right: try c.decode(Side.self, forKey: .right),
                  arcs: (try? c.decode([Complication].self, forKey: .arcs)) ?? [],
                  corners: try Self.corners(from: decoder),
                  tiles: (try? c.decode(TileStyle.self, forKey: .tiles)) ?? .filled,
                  arcStyle: (try? c.decode(ArcStyle.self, forKey: .arcStyle)) ?? .full,
                  ring: (try? c.decode(RingItem.self, forKey: .ring)) ?? .power)
        id = try c.decode(UUID.self, forKey: .id)
        isEnabled = (try? c.decode(Bool.self, forKey: .isEnabled)) ?? true
        style = (try? c.decode(FaceStyle.self, forKey: .style)) ?? .classic
        bento = (try? c.decode(Bento.self, forKey: .bento)) ?? Bento()
        options = (try? c.decode(StyleOptions.self, forKey: .options)) ?? StyleOptions()
        showsAssist = (try? c.decode(Bool.self, forKey: .showsAssist)) ?? true
        cornerStyle = (try? c.decode(CornerStyle.self, forKey: .cornerStyle)) ?? .text
        navigation = (try? c.decode(CenterNavigation.self, forKey: .navigation)) ?? CenterNavigation()
        let saved = (try? c.decode([Complication].self, forKey: .texts)) ?? []
        if saved.count == Face.defaultTexts.count { texts = saved }
    }

    /// Avant les coins au choix, seule l'inclinaison pouvait s'y mettre.
    private static func corners(from decoder: Decoder) throws -> [Complication] {
        enum Old: String, CodingKey { case tilt }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let saved = try? c.decode([Complication].self, forKey: .corners), saved.allSatisfy({ $0.sizes.contains(.corner) }) { return saved }
        let tilt = try? decoder.container(keyedBy: Old.self).decode(String.self, forKey: .tilt)
        return [tilt == "left" ? .tilt : .blank, tilt == "right" ? .tilt : .blank]
    }

    // MARK: Emplacements

    public func size(_ slot: SlotRef) -> ComplicationSize? {
        switch slot.place {
        case .arc: return arcs.indices.contains(slot.index) ? .small : nil
        case .text: return texts.indices.contains(slot.index) ? .text : nil
        case .corner: return corners.indices.contains(slot.index) ? .corner : nil
        case .left: return left.layout.slots.indices.contains(slot.index) ? left.layout.slots[slot.index] : nil
        case .right: return right.layout.slots.indices.contains(slot.index) ? right.layout.slots[slot.index] : nil
        }
    }

    public func item(_ slot: SlotRef) -> Complication? {
        guard size(slot) != nil else { return nil }
        switch slot.place {
        case .arc: return arcs[slot.index]
        case .text: return texts[slot.index]
        case .corner: return corners[slot.index]
        case .left: return left.items[slot.index]
        case .right: return right.items[slot.index]
        }
    }

    /// Remplace une info ; déjà présente dans la même zone, elle échange sa place.
    public mutating func set(_ item: Complication, at slot: SlotRef) {
        switch slot.place {
        case .arc:
            guard arcs.indices.contains(slot.index), item.sizes.contains(.small) else { return }
            if item != .blank, let other = arcs.firstIndex(of: item) { arcs[other] = arcs[slot.index] }
            arcs[slot.index] = item
        case .text:
            guard texts.indices.contains(slot.index), item.sizes.contains(.text) else { return }
            if item != .blank, let other = texts.firstIndex(of: item) { texts[other] = texts[slot.index] }
            texts[slot.index] = item
        case .corner:
            guard corners.indices.contains(slot.index), item.sizes.contains(.corner) else { return }
            if item != .blank, let other = corners.firstIndex(of: item) { corners[other] = corners[slot.index] }
            corners[slot.index] = item
        case .left: left.set(item, at: slot.index)
        case .right: right.set(item, at: slot.index)
        }
    }

    public func canSwap(_ a: SlotRef, _ b: SlotRef) -> Bool {
        guard a != b, let itemA = item(a), let itemB = item(b), let sizeA = size(a), let sizeB = size(b) else { return false }
        return itemA.sizes.contains(sizeB) && itemB.sizes.contains(sizeA)
    }

    @discardableResult
    public mutating func swap(_ a: SlotRef, _ b: SlotRef) -> Bool {
        guard canSwap(a, b), let itemA = item(a), let itemB = item(b) else { return false }
        put(itemB, a); put(itemA, b)
        return true
    }

    private mutating func put(_ item: Complication, _ slot: SlotRef) {
        switch slot.place {
        case .arc: arcs[slot.index] = item
        case .text: texts[slot.index] = item
        case .corner: corners[slot.index] = item
        case .left: left.replace(item, at: slot.index)
        case .right: right.replace(item, at: slot.index)
        }
    }

    /// Reprend la composition d'un modèle, sans changer de nom ni d'identité.
    public mutating func apply(_ model: Face) {
        center = model.center; left = model.left; right = model.right; arcs = model.arcs; corners = model.corners
        cornerStyle = model.cornerStyle; navigation = model.navigation
        tiles = model.tiles; arcStyle = model.arcStyle; ring = model.ring
        style = model.style; bento = model.bento; texts = model.texts; options = model.options
    }

    public func hasSameContent(as other: Face) -> Bool {
        var copy = self
        copy.apply(other)
        return copy == self
    }

    /// Contenu du centre à afficher. Hors de P, la vitesse passe devant si `keepsSpeed` est actif.
    /// La navigation est faite pour rouler : elle reste, et montre elle-même la vitesse.
    public func center(_ s: CarState, keepsSpeed: Bool) -> CenterItem {
        let driving = (s.speed ?? 0) > 0 || (s.gear.map { $0 != "P" } ?? false)
        return keepsSpeed && driving && center != .navigation ? .speed : center
    }

    /// De même, avec la vitesse à la place de la navigation tant qu'il n'y a pas de virage à montrer.
    public func center(_ now: Snapshot) -> CenterItem {
        let item = center(now.state, keepsSpeed: now.config.keepsSpeed)
        guard item == .navigation else { return item }
        return (navigation.when == .always ? now.turn : now.announced) == nil ? .speed : item
    }

    // MARK: Modèles

    public static let daily = Face("Quotidien",
        left: Side(.wideTwoSmallWide, [.power, .cells, .rearMotor, .arrival]),
        right: Side(.largeTwoSmall, [.trip, .outside, .auxVolts]))
    public static let highway = Face("Autoroute",
        left: Side(.threeWide, [.arrival, .consumption, .range]),
        right: Side(.largeWide, [.powerCurve, .clock]), arcs: [.battery, .range, .outside, .pedal])
    public static let travel = Face("Voyage",
        left: Side(.largeWide, [.realRange, .journey]), right: Side(.largeWide, [.media, .trend]),
        arcs: [.battery, .range, .cells, .outside], corners: [.turnDistance, .arrivalTime])
    public static let sport = Face("Sport",
        left: Side(.largeWide, [.gforce, .power]), right: Side(.largeTwoSmall, [.powerCurve, .rearMotor, .frontMotor]),
        arcs: [.battery, .powerAvailable, .regenMax, .pedal])
    public static let batteryFace = Face("Batterie",
        left: Side(.largeTwoSmall, [.batteryDetail, .cells, .auxVolts]),
        right: Side(.largeWide, [.powerCurve, .packVolts]), arcs: [.battery, .range, .regenMax, .cells])
    public static let calm = Face("Calme",
        left: Side(.oneLarge, [.journey]), right: Side(.oneLarge, [.trend]),
        arcs: [.battery, .range, .cells, .outside], tiles: .plain)
    public static let minimal = Face("Minimal", left: Side(.empty), right: Side(.empty))
    public static let mountain = Face("Montagne",
        left: Side(.threeWide, [.tilt, .power, .outside]),
        right: Side(.largeTwoSmall, [.powerCurve, .cells, .rearMotor]), corners: [.altitude, .tilt])
    public static let parkedDefault = Face("Stationnement", center: .trip,
        left: Side(.largeTwoSmall, [.car, .outside, .auxVolts]),
        right: Side(.largeWide, [.batteryDetail, .clock]), arcs: [.battery, .range, .cells, .rearMotor])
    public static let chargingDefault = Face("Charge", center: .chargeLevel,
        left: Side(.largeWide, [.chargeAdded, .chargeEnd]),
        right: Side(.largeWide, [.chargeCurve, .clock]), arcs: [.auxVolts, .range, .cells, .outside], ring: .battery)
    /// Écran de charge des premières versions.
    public static let chargeDetails = Face("Charge détaillée", center: .charge,
        left: Side(.largeWide, [.charge, .chargeTo80]),
        right: Side(.largeWide, [.batteryDetail, .clock]), arcs: [.battery, .range, .cells, .outside])

    /// Même contenu, en style Bento.
    private func bento(_ name: String, _ change: (inout Bento) -> Void = { _ in }) -> Face {
        var face = self
        face.id = UUID(); face.name = name; face.style = .bento
        change(&face.bento)
        return face
    }
    public static let bentoDaily = Face("", left: Side(.largeWide, [.realRange, .power]),
        right: Side(.threeWide, [.nextTurn, .per100, .cells]), arcs: [.battery, .outside, .regenMax, .pedal])
        .bento("Bento") { $0.color = .topRight }
    public static let bentoTravel = Face("", left: Side(.twoWide, [.arrival, .per100]), right: Side(.largeWide, [.media, .clock]),
        arcs: [.battery, .range, .cells, .outside]).bento("Bento voyage") { $0.color = .tinted }
    public static let bentoFocus = Face("", left: Side(.empty), right: Side(.twoWide, [.battery, .power]))
        .bento("Bento épuré") { $0.speed = .giant; $0.strip = .hidden }

    /// Styles à texte, avec les côtés du modèle quotidien si on revient au classique.
    private static func free(_ style: FaceStyle, _ texts: [Complication] = defaultTexts, _ change: (inout StyleOptions) -> Void = { _ in }) -> Face {
        var face = daily
        face.id = UUID(); face.name = style.title; face.style = style; face.texts = texts
        change(&face.options)
        return face
    }
    public static let halo = free(.halo, [.battery, .nextTurn, .range, .power, .per100, .cells])
    public static let ribbon = free(.ribbon, [.battery, .range, .power, .nextTurn, .per100, .cells])
    public static let poster = free(.poster, [.nextTurn, .battery, .range, .power, .cells, .per100])
    public static let duo = free(.duo, [.nextTurn, .battery, .range, .per100, .power, .cells])

    /// Pour un endroit qu'on ne connaît pas : la route d'abord, la vitesse à côté.
    public static let city = free(.city, [.arrivalTime, .arrival, .distanceLeft, .battery, .compass, .per100]) { $0.count = 4; $0.place = .right }

    public static let models = [daily, city, halo, ribbon, poster, duo, bentoDaily, bentoTravel, bentoFocus, calm, travel, highway, sport, batteryFace, minimal, mountain, parkedDefault, chargingDefault, chargeDetails]
}

/// Écran visible : un cadran de conduite, ou l'un des deux écrans automatiques.
public enum Page: Hashable, Sendable {
    case face(UUID), parked, charging
}

/// Passage d'une vue à l'autre.
public enum PageTransition: String, Codable, CaseIterable, Sendable, Identifiable {
    case slide, fade, none
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .slide: return "Glissement"
        case .fade: return "Fondu"
        case .none: return "Immédiat"
        }
    }
}

/// Dépassement de la limitation à partir duquel la vitesse change de couleur.
public struct SpeedThreshold: Codable, Equatable, Sendable {
    public enum Unit: String, Codable, CaseIterable, Sendable, Identifiable {
        case kmh, percent
        public var id: String { rawValue }
        public var title: String { self == .kmh ? "km/h" : "%" }
    }

    public static let amounts = 0...100

    public var isOn: Bool
    /// Ajouté à la limitation.
    public var amount: Int
    public var unit: Unit

    public init(_ amount: Int, _ unit: Unit = .kmh, isOn: Bool = true) {
        self.isOn = isOn; self.unit = unit
        self.amount = min(Self.amounts.upperBound, max(Self.amounts.lowerBound, amount))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(Int.self, forKey: .amount), (try? c.decode(Unit.self, forKey: .unit)) ?? .kmh,
                  isOn: (try? c.decode(Bool.self, forKey: .isOn)) ?? true)
    }

    /// Vitesse à ne pas dépasser, pour une limitation donnée.
    public func speed(limit: Int) -> Double {
        unit == .kmh ? Double(limit + amount) : Double(limit * (100 + amount)) / 100
    }

    public var title: String { amount == 0 ? "Dès la limite" : "Limite + \(amount) \(unit.title)" }

    func isOver(_ s: CarState) -> Bool {
        guard isOn, let speed = s.speed, let limit = s.speedLimit else { return false }
        return speed > self.speed(limit: limit)
    }

    /// Valeurs du réglage d'avant, qui n'avait que l'orange.
    static func old(_ value: String) -> SpeedThreshold? {
        switch value {
        case "off": return SpeedThreshold(0, isOn: false)
        case "exact": return SpeedThreshold(0)
        case "plus5": return SpeedThreshold(5)
        case "plus10": return SpeedThreshold(10)
        default: return nil
        }
    }
}

public enum TurnPlace: String, Codable, CaseIterable, Sendable, Identifiable {
    case left, right, banner, hidden
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .left: return "Grand, à gauche"
        case .right: return "Grand, à droite"
        case .banner: return "Bandeau en haut"
        case .hidden: return "Jamais"
        }
    }
}

public enum TurnLead: String, Codable, CaseIterable, Sendable, Identifiable {
    case early, normal, late
    public var id: String { rawValue }
    public var seconds: Double { self == .early ? 45 : self == .normal ? 30 : 15 }
    public var title: String {
        switch self {
        case .early: return "Tôt (45 s)"
        case .normal: return "Normal (30 s)"
        case .late: return "Tard (15 s)"
        }
    }
}

/// Conso utilisée pour l'autonomie réelle.
public enum RangeBasis: String, Codable, CaseIterable, Sendable, Identifiable {
    case recent, trip, usual
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .recent: return "Conso récente"
        case .trip: return "Moyenne du trajet"
        case .usual: return "Habituelle (200 km)"
        }
    }
}

public enum Dimming: String, Codable, CaseIterable, Sendable, Identifiable {
    case never, lights, hours
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .never: return "Jamais"
        case .lights: return "Avec les phares"
        case .hours: return "Selon l'heure"
        }
    }
}

public enum Currency: String, Codable, CaseIterable, Sendable, Identifiable {
    case euro = "€", franc = "CHF", pound = "£", dollar = "$"
    public var id: String { rawValue }
    public var title: String { rawValue }
}

public enum AlertSound: String, Codable, CaseIterable, Sendable, Identifiable {
    case soft, sharp, low
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .soft: return "Doux"
        case .sharp: return "Net"
        case .low: return "Grave"
        }
    }
}

public struct DashConfig: Codable, Equatable, Sendable {
    public private(set) var faces: [Face] = [.daily, .highway, .batteryFace]
    public var parked = Face.parkedDefault
    public var charging = Face.chargingDefault
    public var autoParked = true
    public var autoCharging = true

    public var colorMode = ColorMode.mono
    public var accent = Accent.blue
    public var appearance = Appearance.auto
    public var showsBlindSpot = true
    public var showsSpeedLimit = true
    /// Hors de P, la vitesse reste au centre quel que soit le cadran.
    public var keepsSpeed = true
    public var orangeOver = SpeedThreshold(0)
    public var redOver = SpeedThreshold(10)
    public var turnPlace = TurnPlace.left
    public var turnLead = TurnLead.normal
    /// Mètres à partir desquels la jauge « Avant virage » commence à se vider.
    public var turnGauge = 1000
    public var cruiseEffect = AssistEffect([.contour], .blue)
    public var autoEffect = AssistEffect([.contour], .rainbow, fill: .colors, flames: .medium)
    /// Codes de `CarState.autopilot`. Régulateur : inconnu tant qu'il n'a pas été relevé en voiture.
    public var cruiseCodes: [Int] = []
    public var autoCodes = [3, 4, 5]
    public var assistWarns = true
    /// Calcul des virages par Plans : la position et la destination partent chez Apple, donc sur demande.
    public var usesMaps = false
    /// Les min et max repartent aussi avec le trajet, pas seulement au toucher.
    public var peaksFollowTrip = false
    /// Maximum atteint, sur les infos « Puissance ».
    public var showsPowerMax = true
    public var transition = PageTransition.slide
    /// Après la dernière vue, revenir à la première.
    public var loopsPages = true
    public var chargeTarget = 80
    public var trendMinutes = 5

    public var rangeBasis = RangeBasis.recent
    /// °C à partir desquels la batterie est jugée prête pour une charge rapide.
    public var prepTemp = 35
    public var alerts = AlertRule.defaults
    public var alertSound = AlertSound.soft
    public var dimming = Dimming.never
    /// Luminosité restante la nuit, en %.
    public var dimLevel = 50
    public var dimStart = 21
    public var dimEnd = 7
    /// Par kWh ; 0 : pas réglé.
    public var homePrice = 0.0
    public var fastPrice = 0.0
    public var currency = Currency.euro
    /// Énergie perdue entre la prise et la batterie.
    public var lossPercent = 0
    /// Un arrêt plus long, en minutes, termine le trajet.
    public var tripPause = 30
    /// Bord du cercle, en g.
    public var gScale = 0.5
    public var lampPlace = LampPlace.circle
    /// Feux à signaler.
    public var lamps: Set<Lamp> = [.parking, .low, .high, .fogFront, .fogRear]
    /// Montre aussi, en gris, les feux éteints.
    public var showsLampsOff = false
    /// Vert, bleu et orange comme sur un tableau de bord classique.
    public var colorsLamps = true

    /// Facteurs choisis à la place de ceux de `CarScale`.
    public var scales: [String: Double] = [:]
    /// Énergie récupérée : le % en grand, les kWh en petit.
    public var regenInPercent = false
    public var handsOnBanner = true
    public var handsOnPlays = false
    public var handsOnVibrates = false
    public var handsOnEarly = false
    /// Première demande, puis demande urgente.
    public var handsFirst = HandsEffect([.hands, .edges])
    public var handsUrgent = HandsEffect([.full], pace: .large)
    public var theme = ThemeOptions()
    public var weather = WeatherOptions()
    public var climbFollowsTrip = true
    public var compassStyle = CompassStyle.letters
    /// Note dans le journal les valeurs à confirmer.
    public var notesRawValues = true

    public static let prepTemps = Array(stride(from: 15, through: 50, by: 5))
    public static let turnGauges = [300, 500, 1000, 2000]
    public static let tripPauses = [5, 15, 30, 60, 120]
    public static let gScales = [0.3, 0.5, 1.0]
    public static let losses = [0, 5, 10, 15, 20]
    public static let chargeTargets = Array(stride(from: 50, through: 100, by: 5))
    public static let trendChoices = [2, 5, 15]

    public init() {}

    private enum Keys: String, CodingKey {
        case faces, parked, charging, autoParked, autoCharging, colorMode, accent, appearance, showsBlindSpot, showsSpeedLimit
        case version, keepsSpeed, overspeed, turnPlace, turnLead, chargeTarget, trendMinutes
        case rangeBasis, prepTemp, alerts, alertSound, dimming, dimLevel, dimStart, dimEnd
        case homePrice, fastPrice, currency, lossPercent, tripPause, gScale
        case usesMaps, peaksFollowTrip, showsPowerMax, orangeOver, redOver, transition, loopsPages
        case lampPlace, lamps, showsLampsOff, colorsLamps
        case scales, regenInPercent, handsOnBanner, handsOnPlays, handsOnVibrates, handsOnEarly, handsFirst, handsUrgent, theme, weather
        case climbFollowsTrip, compassStyle, notesRawValues, turnGauge
        case cruiseEffect, autoEffect, cruiseCodes, autoCodes, assistWarns
        case showsTurns // avant le choix de la place
        case left, right, arcs // première version : un seul cadran
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        func read<T: Decodable>(_ key: Keys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        faces = read(.faces, faces)
        if !c.contains(.faces), let left = try? c.decode(Side.self, forKey: .left),
           let right = try? c.decode(Side.self, forKey: .right) {
            faces[0] = Face("Quotidien", left: left, right: right, arcs: read(.arcs, []))
        }
        if faces.isEmpty { faces = [.daily] }
        if enabledFaces.isEmpty { faces[0].isEnabled = true }
        parked = read(.parked, parked); charging = read(.charging, charging)
        autoParked = read(.autoParked, true); autoCharging = read(.autoCharging, true)
        colorMode = read(.colorMode, .mono); accent = read(.accent, .blue); appearance = read(.appearance, .auto)
        showsBlindSpot = read(.showsBlindSpot, true); showsSpeedLimit = read(.showsSpeedLimit, true)
        keepsSpeed = read(.keepsSpeed, true)
        orangeOver = read(.orangeOver, SpeedThreshold.old(read(.overspeed, "")) ?? orangeOver)
        // Le rouge vient toujours après l'orange déjà choisi.
        redOver = read(.redOver, SpeedThreshold(max(redOver.amount, orangeOver.amount + 5)))
        turnPlace = read(.turnPlace, read(.showsTurns, true) ? .left : .hidden)
        turnLead = read(.turnLead, .normal)
        usesMaps = read(.usesMaps, false); peaksFollowTrip = read(.peaksFollowTrip, false); showsPowerMax = read(.showsPowerMax, true)
        transition = read(.transition, .slide); loopsPages = read(.loopsPages, true)
        let target = read(.chargeTarget, 80), minutes = read(.trendMinutes, 5)
        chargeTarget = Self.chargeTargets.contains(target) ? target : 80
        trendMinutes = Self.trendChoices.contains(minutes) ? minutes : 5
        rangeBasis = read(.rangeBasis, .recent)
        func pick<T: Decodable & Equatable>(_ key: Keys, _ all: [T], _ fallback: T) -> T {
            let v = read(key, fallback)
            return all.contains(v) ? v : fallback
        }
        prepTemp = pick(.prepTemp, Self.prepTemps, 35); tripPause = pick(.tripPause, Self.tripPauses, 30)
        turnGauge = pick(.turnGauge, Self.turnGauges, 1000)
        cruiseEffect = read(.cruiseEffect, cruiseEffect); autoEffect = read(.autoEffect, autoEffect)
        cruiseCodes = read(.cruiseCodes, cruiseCodes); autoCodes = read(.autoCodes, autoCodes); assistWarns = read(.assistWarns, true)
        gScale = pick(.gScale, Self.gScales, 0.5); lossPercent = pick(.lossPercent, Self.losses, 0)
        alerts = read(.alerts, AlertRule.defaults); alertSound = read(.alertSound, .soft)
        dimming = read(.dimming, .never); dimLevel = min(100, max(20, read(.dimLevel, 50)))
        dimStart = pick(.dimStart, Array(0...23), 21); dimEnd = pick(.dimEnd, Array(0...23), 7)
        homePrice = max(0, read(.homePrice, 0)); fastPrice = max(0, read(.fastPrice, 0))
        currency = read(.currency, .euro)
        let defaults = DashConfig()
        lampPlace = read(.lampPlace, defaults.lampPlace); lamps = read(.lamps, defaults.lamps)
        showsLampsOff = read(.showsLampsOff, false); colorsLamps = read(.colorsLamps, true)
        scales = read(.scales, [:]); regenInPercent = read(.regenInPercent, false)
        handsOnBanner = read(.handsOnBanner, true); handsOnPlays = read(.handsOnPlays, false)
        handsOnVibrates = read(.handsOnVibrates, false); handsOnEarly = read(.handsOnEarly, false)
        handsFirst = read(.handsFirst, handsFirst); handsUrgent = read(.handsUrgent, handsUrgent)
        theme = read(.theme, theme); weather = read(.weather, weather)
        climbFollowsTrip = read(.climbFollowsTrip, true); compassStyle = read(.compassStyle, .letters)
        notesRawValues = read(.notesRawValues, true)
        // Une seule fois : l'ancien écran de charge, s'il n'a jamais été personnalisé, laisse place au nouveau.
        if !c.contains(.version), charging.hasSameContent(as: .chargeDetails) { charging.apply(.chargingDefault) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(faces, forKey: .faces)
        try c.encode(parked, forKey: .parked); try c.encode(charging, forKey: .charging)
        try c.encode(autoParked, forKey: .autoParked); try c.encode(autoCharging, forKey: .autoCharging)
        try c.encode(colorMode, forKey: .colorMode); try c.encode(accent, forKey: .accent)
        try c.encode(appearance, forKey: .appearance)
        try c.encode(showsBlindSpot, forKey: .showsBlindSpot); try c.encode(showsSpeedLimit, forKey: .showsSpeedLimit)
        try c.encode(3, forKey: .version)
        try c.encode(keepsSpeed, forKey: .keepsSpeed)
        try c.encode(orangeOver, forKey: .orangeOver); try c.encode(redOver, forKey: .redOver)
        try c.encode(turnPlace, forKey: .turnPlace); try c.encode(turnLead, forKey: .turnLead)
        try c.encode(usesMaps, forKey: .usesMaps); try c.encode(peaksFollowTrip, forKey: .peaksFollowTrip); try c.encode(showsPowerMax, forKey: .showsPowerMax)
        try c.encode(transition, forKey: .transition); try c.encode(loopsPages, forKey: .loopsPages)
        try c.encode(lampPlace, forKey: .lampPlace)
        try c.encode(scales, forKey: .scales); try c.encode(regenInPercent, forKey: .regenInPercent)
        try c.encode(handsOnBanner, forKey: .handsOnBanner); try c.encode(handsOnPlays, forKey: .handsOnPlays)
        try c.encode(handsOnVibrates, forKey: .handsOnVibrates); try c.encode(handsOnEarly, forKey: .handsOnEarly)
        try c.encode(handsFirst, forKey: .handsFirst); try c.encode(handsUrgent, forKey: .handsUrgent)
        try c.encode(theme, forKey: .theme); try c.encode(weather, forKey: .weather)
        try c.encode(climbFollowsTrip, forKey: .climbFollowsTrip); try c.encode(compassStyle, forKey: .compassStyle)
        try c.encode(notesRawValues, forKey: .notesRawValues); try c.encode(turnGauge, forKey: .turnGauge)
        try c.encode(cruiseEffect, forKey: .cruiseEffect); try c.encode(autoEffect, forKey: .autoEffect)
        try c.encode(cruiseCodes, forKey: .cruiseCodes); try c.encode(autoCodes, forKey: .autoCodes)
        try c.encode(assistWarns, forKey: .assistWarns)
        // Ordre fixe : deux sauvegardes identiques donnent le même fichier.
        try c.encode(Lamp.allCases.filter(lamps.contains), forKey: .lamps)
        try c.encode(showsLampsOff, forKey: .showsLampsOff); try c.encode(colorsLamps, forKey: .colorsLamps)
        try c.encode(rangeBasis, forKey: .rangeBasis); try c.encode(prepTemp, forKey: .prepTemp)
        try c.encode(alerts, forKey: .alerts); try c.encode(alertSound, forKey: .alertSound)
        try c.encode(dimming, forKey: .dimming); try c.encode(dimLevel, forKey: .dimLevel)
        try c.encode(dimStart, forKey: .dimStart); try c.encode(dimEnd, forKey: .dimEnd)
        try c.encode(homePrice, forKey: .homePrice); try c.encode(fastPrice, forKey: .fastPrice)
        try c.encode(currency, forKey: .currency); try c.encode(lossPercent, forKey: .lossPercent)
        try c.encode(tripPause, forKey: .tripPause); try c.encode(gScale, forKey: .gScale)
        try c.encode(chargeTarget, forKey: .chargeTarget); try c.encode(trendMinutes, forKey: .trendMinutes)
    }

    public static func decode(_ data: Data?) -> DashConfig {
        data.flatMap { try? JSONDecoder().decode(DashConfig.self, from: $0) } ?? DashConfig()
    }

    // MARK: Cadrans

    public subscript(page: Page) -> Face {
        get {
            switch page {
            case .parked: return parked
            case .charging: return charging
            case .face(let id): return faces.first { $0.id == id } ?? faces[0]
            }
        }
        set {
            switch page {
            case .parked: parked = newValue
            case .charging: charging = newValue
            case .face(let id): if let i = faces.firstIndex(where: { $0.id == id }) { faces[i] = newValue }
            }
        }
    }

    /// Ajoute une copie du cadran donné, à la fin ou juste après `page`, et renvoie sa page.
    public mutating func add(copyOf face: Face, after page: Page? = nil) -> Page {
        var new = face
        new.id = UUID()
        var name = face.name, n = 2
        while faces.contains(where: { $0.name == name }) { name = "\(face.name) \(n)"; n += 1 }
        new.name = name
        new.isEnabled = true
        let i = faces.firstIndex { .face($0.id) == page }
        faces.insert(new, at: i.map { $0 + 1 } ?? faces.count)
        return .face(new.id)
    }

    /// Change l'ordre des vues : `index` est la place une fois déplacée.
    public mutating func move(_ id: UUID, to index: Int) {
        guard let from = faces.firstIndex(where: { $0.id == id }), faces.indices.contains(index) else { return }
        faces.insert(faces.remove(at: from), at: index)
    }

    /// Vue d'à côté dans la liste ; `nil` s'il n'y en a pas, ou au bout sans la boucle.
    public func neighbour(of page: Page, in pages: [Page], step: Int) -> Page? {
        guard pages.count > 1, let i = pages.firstIndex(of: page) else { return nil }
        let next = i + step
        if pages.indices.contains(next) { return pages[next] }
        return loopsPages ? pages[(next % pages.count + pages.count) % pages.count] : nil
    }

    /// Le dernier cadran ne peut pas être supprimé.
    public mutating func remove(_ page: Page) {
        guard case .face(let id) = page, faces.count > 1 else { return }
        let i = faces.firstIndex { $0.id == id } ?? 0
        faces.removeAll { $0.id == id }
        if enabledFaces.isEmpty { faces[min(i, faces.count - 1)].isEnabled = true }
    }

    public var enabledFaces: [Face] { faces.filter(\.isEnabled) }

    /// Au moins une vue reste activée.
    public func canDisable(_ page: Page) -> Bool { self[page].isEnabled && enabledFaces.count > 1 }

    public mutating func setEnabled(_ isOn: Bool, _ page: Page) {
        guard case .face(let id) = page, let i = faces.firstIndex(where: { $0.id == id }), isOn || canDisable(page) else { return }
        faces[i].isEnabled = isOn
    }

    /// La vue donnée si elle est activée, sinon la plus proche qui l'est.
    public func enabledPage(near page: Page) -> Page {
        let i = faces.firstIndex { .face($0.id) == page } ?? 0
        let near = faces.indices.filter { faces[$0].isEnabled }.min { abs($0 - i) < abs($1 - i) }
        return .face(faces[near ?? 0].id)
    }
}

public extension DashConfig {
    /// Annulation : reprend les cadrans, sans toucher aux couleurs ni aux autres réglages.
    mutating func restoreScreens(from old: DashConfig) {
        faces = old.faces; parked = old.parked; charging = old.charging
    }

    /// Couleur de la vitesse d'après la limitation lue par la voiture.
    func overspeed(_ s: CarState) -> Level {
        redOver.isOver(s) ? .critical : orangeOver.isOver(s) ? .warning : .normal
    }

    func contains(_ page: Page) -> Bool {
        guard case .face(let id) = page else { return true }
        return faces.contains { $0.id == id }
    }
}
