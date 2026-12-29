import SwiftUI
import DashCore

/// Personnages et effets du thème choisi, dans les zones libres de chaque vue.
struct ThemeOverlay: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var isStill
    let model: DashModel
    @State private var start = Date()

    /// Une demande de la voiture passe avant le décor.
    private var isShown: Bool {
        let options = model.config.theme
        guard options.theme != .none, !model.showsOverview, model.hands == .normal else { return false }
        return !model.isMoving || model.isEditing || model.isPreviewingTheme || options.driving != .hidden
    }
    private var isCalm: Bool {
        model.isMoving && !model.isEditing && !model.isPreviewingTheme && model.config.theme.driving != .full
    }

    var body: some View {
        let options = model.config.theme
        ZStack {
            if isShown {
                scene(options).id(options.theme).transition(.opacity)
            }
        }
        .frame(width: Look.size.width * look.u, height: Look.size.height * look.u)
        .animation(.easeInOut(duration: 0.5), value: isShown)
        .animation(.easeInOut(duration: 0.5), value: options.theme)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func scene(_ options: ThemeOptions) -> some View {
        let u = look.u, calm = isCalm, focused = model.focused && !model.isEditing
        let right = model.config.turnPlace == .right, cast = model.figures
        let pops = options.entrance == .pop
        let spots = pops ? [] : ThemeSpots.spots(model.face, focused: focused, turnRight: right)
        let edges = pops ? HidingPlaces.find(model.face, focused: focused, turnRight: right, isEditing: model.isEditing, isTurning: model.now.announced != nil,
                                             largest: options.size == .small ? 66 : options.size == .medium ? 90 : 116) : []
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { date in
            let time = isStill ? 1.6 : date.date.timeIntervalSince(start)
            ZStack {
                if options.effects != .none {
                    Blended(model: model) { ThemeEffects(options: options, time: time, isCalm: calm) }
                }
                Canvas { context, _ in
                    context.scaleBy(x: u, y: u)
                    if pops { pop(context, cast, edges, options, time, calm) } else { stay(context, cast, spots, options, time, calm) }
                }
            }
        }
    }

    private static let popLength = 3.4

    /// Un personnage sort de derrière un bord, fait son numéro, puis se recache.
    private func pop(_ context: GraphicsContext, _ cast: [Figure], _ edges: [[HidingPlace]], _ options: ThemeOptions, _ time: Double, _ calm: Bool) {
        guard !cast.isEmpty, !edges.isEmpty else { return }
        #if DEBUG
        // Pour les vérifications : « -showsHidingPlaces YES » montre toutes les cachettes à la fois.
        if UserDefaults.standard.bool(forKey: "showsHidingPlaces") {
            for (i, edge) in edges.enumerated() {
                let place = edge[edge.count / 2]
                var part = context
                part.clip(to: place.mask, options: place.hidesInside ? .inverse : [])
                draw(cast[i % cast.count], at: place, out: 1, time: time, act: nil, in: part)
            }
            return
        }
        #endif
        let every = options.popEvery * (calm ? 2 : 1), turn = floor(time / every)
        // Le hasard ne dépend que du numéro de la tranche : rien à retenir d'une image à l'autre.
        let from = turn == 0 ? 0.3 : (every - Self.popLength) * themeSeed(turn * 3 + 1), t = time - turn * every - from
        guard t > 0, t < Self.popLength else { return }
        func pick(_ n: Double, _ count: Int) -> Int { min(count - 1, Int(themeSeed(n) * Double(count))) }
        var edge = pick(turn * 7 + 2, edges.count)
        // Jamais deux fois de suite au même endroit.
        if edges.count > 1, turn > 0, edge == pick((turn - 1) * 7 + 2, edges.count) { edge = (edge + 1) % edges.count }
        let place = edges[edge][pick(turn * 5 + 3, edges[edge].count)]
        let one = cast[(Int(turn) + pick(floor(turn / Double(cast.count)) + 60, cast.count)) % cast.count]
        let rise = min(1, t / 0.4), back = min(1, (Self.popLength - t) / 0.3)
        // Dépasse un peu avant de se poser.
        let out = isStill ? 1 : back < 1 ? back * back : 1 + 2.2 * pow(rise - 1, 3) + 1.2 * pow(rise - 1, 2)
        let act = calm || isStill || t < 0.7 || t > 3.1 ? nil : (t - 0.7) / 2.4
        var part = context
        part.clip(to: place.mask, options: place.hidesInside ? .inverse : [])
        draw(one, at: place, out: out, time: t, act: act, in: part)
    }

    private func draw(_ one: Figure, at place: HidingPlace, out: Double, time: Double, act: Double?, in context: GraphicsContext) {
        var part = context
        // Une image plus petite que sa place se rapproche du bord : ses pieds restent cachés.
        let half = one.half, reach = abs(place.out.dx) * half.width + abs(place.out.dy) * half.height
        let depth = place.size * (-0.62 + 0.9 * out - max(0, 40 - reach) / 100)
        part.translateBy(x: place.edge.x + place.out.dx * depth, y: place.edge.y + place.out.dy * depth)
        part.rotate(by: .radians(place.out.dy > 0.9 ? .pi : 0.24 * place.out.dx))
        part.scaleBy(x: place.size / 100, y: place.size / 100)
        one.draw(in: part, time: time, act: act)
    }

    private func stay(_ context: GraphicsContext, _ cast: [Figure], _ spots: [ThemeSpots.Spot], _ options: ThemeOptions, _ time: Double, _ calm: Bool) {
        // Plus d'images que de places : elles se relaient.
        let shown = spots.isEmpty || cast.count <= spots.count ? cast
            : (0..<spots.count).map { cast[(Int(time / 12) * spots.count + $0) % cast.count] }
        for (i, one) in shown.enumerated() {
            guard let place = Self.place(i, shown.count, spots, time: calm ? 0 : time, period: options.period) else { continue }
            var part = context
            part.translateBy(x: place.spot.x, y: place.spot.y)
            let scale = place.spot.radius / 50 * options.scale * place.scale
            guard scale > 0.01 else { continue }
            part.scaleBy(x: scale, y: scale)
            let local = (time + Double(i) * options.period / 3).truncatingRemainder(dividingBy: options.period)
            let act = calm || isStill || local > 2.4 ? nil : local / 2.4
            one.draw(in: part, time: time * (calm ? 0.6 : 1) + Double(i) * 1.7, act: act)
        }
    }

    /// Un personnage seul change de coin de temps en temps ; plusieurs gardent chacun le leur.
    private static func place(_ i: Int, _ count: Int, _ spots: [ThemeSpots.Spot], time: Double, period: Double) -> (spot: ThemeSpots.Spot, scale: Double)? {
        guard !spots.isEmpty else { return nil }
        guard count == 1 else { return i < spots.count ? (spots[i], 1) : nil }
        let stay = period * 3, turn = time / stay, part = turn.truncatingRemainder(dividingBy: 1) * stay
        let grow = min(1, part / 0.5, (stay - part) / 0.5)
        return (spots[Int(turn) % spots.count], time < 0.5 ? 1 : grow)
    }
}

/// Zones libres de chaque style, sur la grille de 1000 × 463.
enum ThemeSpots {
    struct Spot: Equatable { var x: CGFloat, y: CGFloat, radius: CGFloat }

    static func spots(_ face: Face, focused: Bool, turnRight: Bool) -> [Spot] {
        func row(_ points: [(CGFloat, CGFloat)], _ radius: CGFloat) -> [Spot] { points.map { Spot(x: $0.0, y: $0.1, radius: radius) } }
        if focused {
            guard face.style.isFree, face.style != .halo else { return row([(165, 235), (835, 235)], 85) + row([(285, 80), (715, 80)], 42) }
            return row([(130, 385), (870, 385), (130, 85), (870, 85)], 48)
        }
        let mid = face.style.isFree ? StyleLayout(face, focused: false, turnRight: turnRight).center.midX : 500
        switch face.style {
        case .classic: return row([(318, 92), (682, 92), (318, 366), (682, 366)], 42)
        case .bento: return row([(322, 165), (678, 165), (335, 262), (665, 262)], 34)
        case .halo: return row([(262, 235), (738, 235), (290, 365), (710, 365)], 48)
        case .ribbon: return row([(118, 100), (882, 100), (222, 100), (778, 100)], 46)
        case .poster: return row([(mid - 170, 345), (mid + 170, 345), (mid, 345)], 34)
        case .duo: return row([(mid - 165, 420), (mid + 165, 420), (mid, 420)], 32)
        case .city: return row([(mid - 78, 306), (mid + 78, 306)], 32) + row([(mid + 96, 58), (mid - 96, 58)], 27)
        }
    }
}

struct ThemeSettings: View {
    @Bindable var model: DashModel
    let close: () -> Void

    var body: some View {
        let theme = model.config.theme.theme
        Form {
            Section {
                Picker("Thème", selection: $model.config.theme.theme) { ForEach(Theme.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.inline).labelsHidden()
            }
            if theme == .custom {
                PictureSection(model: model)
                Section {
                    Picker("Effets autour", selection: $model.config.theme.borrowed) {
                        ForEach(Theme.allCases.filter { $0 != .custom }) { Text($0.effectTitle).tag($0) }
                    }
                }
            } else if theme != .none {
                Section("À l'écran") {
                    Toggle(theme.effectTitle, isOn: $model.config.theme.showsEffects)
                    ForEach(theme.cast) { Toggle($0.title, isOn: $model.config.theme[$0]) }
                }
            }
            if theme != .none {
                Section {
                    Picker(theme == .custom ? "Images" : "Personnages", selection: $model.config.theme.entrance) {
                        ForEach(ThemeOptions.Entrance.allCases) { Text($0.title).tag($0) }
                    }
                    step(theme == .custom ? "Taille des images" : "Taille des personnages", theme == .custom ? ["Petites", "Moyennes", "Grandes"] : ["Petits", "Moyens", "Grands"], $model.config.theme.size)
                    step("Apparitions", ["Rares", "Régulières", "Fréquentes"], $model.config.theme.pace)
                    step("Intensité des effets", ["Légère", "Moyenne", "Forte"], $model.config.theme.strength)
                    Picker("En roulant", selection: $model.config.theme.driving) {
                        ForEach(ThemeOptions.Driving.allCases) { Text($0.title).tag($0) }
                    }
                    Button("Voir pendant 8 secondes") { close(); model.previewTheme() }
                } header: { Text("Animation") } footer: {
                    Text("Les personnages se cachent derrière les blocs, le cercle ou le bord de l'écran, et ne sortent que là où il n'y a rien à lire. « Calme » : en roulant, ils sortent deux fois moins souvent, sans gesticuler, et les effets sont plus discrets. En simulation, tout s'anime toujours. Le thème s'efface quand la voiture demande les mains sur le volant.")
                }
            }
        }
        .navigationTitle("Thème")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ title: String, _ names: [String], _ value: Binding<Bento.Step>) -> some View {
        Picker(title, selection: value) { ForEach(Bento.Step.allCases) { Text(Bento.Step.title(names)($0)).tag($0) } }
    }
}
