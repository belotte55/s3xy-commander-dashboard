import SwiftUI
import DashCore

/// Commandes d'édition, à la place de la vitesse.
///
/// `Equatable` : l'écran autour se redessine dix fois par seconde. Sans cela, les menus ouverts sont
/// reconstruits à ce rythme et iOS 26 ignore le choix.
struct EditPanel: View, Equatable {
    nonisolated static func == (a: EditPanel, b: EditPanel) -> Bool { a.model === b.model }

    @Environment(\.look) private var look
    let model: DashModel
    let openGallery: (GalleryPurpose) -> Void
    let openSettings: (SettingsStart) -> Void
    @State private var renaming = false
    @State private var name = ""

    private var u: CGFloat { look.u }
    private var isFace: Bool { if case .face = model.page { return true } else { return false } }

    var body: some View {
        VStack(spacing: 6 * u) {
            Menu { pageMenu } label: { label(model.face.name, "square.stack", width: 186) }
            HStack(spacing: 6 * u) {
                Menu { layoutMenu } label: { label("Disposition", "rectangle.3.group", width: 134, size: 17) }
                Menu { themeMenu } label: { label("Thème", "wand.and.stars", width: 134, size: 17) }
            }
            HStack(spacing: 6 * u) {
                Button { openGallery(.apply) } label: { label("Modèles", "sparkles.rectangle.stack", width: 134, size: 17) }
                Button { openSettings(.all) } label: { label("Réglages", "gearshape", width: 134, size: 17) }
            }
            simulation
            Button { model.endEditing() } label: {
                Text("Terminé").font(.system(size: 20 * u, weight: .medium))
                    .foregroundStyle(look.background)
                    .frame(width: 186 * u, height: 44 * u)
                    .background(look.text, in: Capsule())
                    .contentShape(Capsule())
            }
        }
        .buttonStyle(.plain)
        .alert("Renommer le cadran", isPresented: $renaming) {
            TextField("Nom", text: $name)
            Button("Annuler", role: .cancel) {}
            Button("OK") {
                let new = name.trimmingCharacters(in: .whitespaces)
                if !new.isEmpty { model.edit { $0.name = String(new.prefix(24)) } }
            }
        }
    }

    private var simulation: some View {
        let isOn = model.isSimulating
        return Button { model.isSimulating.toggle() } label: {
            HStack(spacing: 10 * u) {
                Text("Simulation").font(.system(size: 20 * u)).foregroundStyle(look.text)
                // Un vrai interrupteur ne suit pas l'échelle de l'écran.
                Capsule().fill(isOn ? look.color(.teal) : look.muted.opacity(0.5))
                    .frame(width: 46 * u, height: 26 * u)
                    .overlay(alignment: isOn ? .trailing : .leading) { Circle().fill(look.background).padding(3 * u) }
            }
            .frame(width: 220 * u, height: 44 * u)
            .background(model.face.style != .classic ? look.line.opacity(0.7) : look.tile, in: Capsule())
            .contentShape(Capsule())
        }
        .animation(.easeOut(duration: 0.2), value: isOn)
        .accessibilityRepresentation { Toggle("Mode simulation", isOn: Binding(get: { model.isSimulating }, set: { model.isSimulating = $0 })) }
    }

    @ViewBuilder private var themeMenu: some View {
        Picker("Thème", selection: Binding(get: { model.config.theme.theme }, set: { model.config.theme.theme = $0 })) {
            ForEach(Theme.allCases) { Text($0.title).tag($0) }
        }
        .menuActionDismissBehavior(.disabled)
        let theme = model.config.theme.theme
        if theme == .custom {
            Divider()
            Button("Choisir des images…", systemImage: "photo.badge.plus") { openSettings(.theme) }
            if !model.config.theme.pictures.isEmpty {
                Menu("Images montrées") {
                    ForEach(model.config.theme.pictures) { one in
                        Toggle(one.name, isOn: Binding(get: { model.config.theme.pictures.first { $0.id == one.id }?.isOn ?? false }, set: { new in
                            if let i = model.config.theme.pictures.firstIndex(where: { $0.id == one.id }) { model.config.theme.pictures[i].isOn = new }
                        }))
                    }
                    .menuActionDismissBehavior(.disabled)
                }
            }
        } else if theme != .none {
            Divider()
            Toggle(theme.effectTitle, isOn: Binding(get: { model.config.theme.showsEffects }, set: { model.config.theme.showsEffects = $0 }))
                .menuActionDismissBehavior(.disabled)
            ForEach(theme.cast) { one in
                Toggle(one.title, isOn: Binding(get: { model.config.theme[one] }, set: { model.config.theme[one] = $0 }))
            }
            .menuActionDismissBehavior(.disabled)
        }
        Divider()
        Toggle("Météo réelle", isOn: Binding(get: { model.usesWeather }, set: { model.usesWeather = $0 }))
            .menuActionDismissBehavior(.disabled)
    }

    @ViewBuilder private var pageMenu: some View {
        Picker("Écran", selection: Binding(get: { model.page }, set: { model.beginEditing($0) })) {
            ForEach(model.config.faces) { Text($0.isEnabled ? $0.name : "\($0.name) (désactivée)").tag(Page.face($0.id)) }
        }
        Picker("Écrans automatiques", selection: Binding(get: { model.page }, set: { model.beginEditing($0) })) {
            Label("Stationnement", systemImage: "parkingsign").tag(Page.parked)
            Label("Charge", systemImage: "bolt.car").tag(Page.charging)
        }
        Divider()
        Button("Toutes les vues…", systemImage: "rectangle.on.rectangle") { model.openOverview() }
        Button("Nouveau cadran…", systemImage: "plus") { openGallery(.add) }
        if isFace {
            Button("Dupliquer", systemImage: "plus.square.on.square") { model.duplicate(model.page) }
            Button("Renommer", systemImage: "pencil") { name = model.face.name; renaming = true }
            if !model.face.isEnabled {
                Button("Activer", systemImage: "eye") { model.setEnabled(true, model.page) }
            } else if model.config.canDisable(model.page) {
                Button("Désactiver", systemImage: "eye.slash") { model.setEnabled(false, model.page) }
            }
            if model.config.faces.count > 1 {
                Button("Supprimer", systemImage: "trash", role: .destructive) { model.removeFace() }
            }
        }
    }

    @ViewBuilder private var layoutMenu: some View {
        choice("Style", FaceStyle.allCases, \.title, \.style) { $0.style = $1 }
        Divider()
        switch model.face.style {
        case .classic: classicMenu
        case .bento: bentoMenu
        default: freeMenu(model.face.style)
        }
        if isFace {
            Divider()
            Toggle("Animation d'aide à la conduite", isOn: Binding(get: { model.face.showsAssist }, set: { new in model.edit { $0.showsAssist = new } }))
                .menuActionDismissBehavior(.disabled)
        }
    }

    @ViewBuilder private func freeMenu(_ style: FaceStyle) -> some View {
        option("Nombre d'infos", style.counts, { $0 == 0 ? "Aucune" : "\($0) infos" }, get: { $0.textCount }) { $0.options.count = $1 }
        choice("Contenu du centre", CenterItem.allCases, \.title, \.center) { $0.center = $1 }
        navigationMenu
        choice("Taille de la vitesse", Bento.SpeedSize.allCases, \.title, \.options.speed) { $0.options.speed = $1 }
        if style == .poster || style == .duo || style == .city {
            choice("Place de la vitesse", StyleOptions.Place.allCases, \.title, \.options.place) { $0.options.place = $1 }
        }
        if style == .duo {
            Menu("Panneau") {
                choice("Couleur", StyleOptions.Panel.allCases, \.title, \.options.panel) { $0.options.panel = $1 }
                toggle("Assombri", \.isSoft)
                toggle("Orange ou rouge en excès", \.reacts)
            }
        }
        if style == .city {
            Menu("Navigation") {
                toggle("Tracé de la route", \.showsPath)
                choice("Route visible", StyleOptions.Reach.allCases, \.title, \.options.reach) { $0.options.reach = $1 }
                choice("Fond du tracé", TileStyle.allCases, \.title, \.tiles) { $0.tiles = $1 }
                option("Manœuvres suivantes", StyleOptions.followings, { $0 == 0 ? "Aucune" : "\($0)" }, get: { $0.options.following }) { $0.options.following = $1 }
                toggle("Rue actuelle", \.showsRoad)
            }
        } else if style == .ribbon {
            Menu("Ruban") {
                choice("Étendue", StyleOptions.Span.allCases, \.title, \.options.span) { $0.options.span = $1 }
                toggle("Zones orange et rouge", \.showsZones)
                option("Épaisseur", Bento.Step.allCases, Bento.Step.title(Self.thickness), get: { $0.options.gauge }) { $0.options.gauge = $1 }
            }
        } else {
            choice("Jauge", RingItem.allCases, \.lineTitle, \.ring) { $0.ring = $1 }
            option("Épaisseur de la jauge", Bento.Step.allCases, Bento.Step.title(Self.thickness), get: { $0.options.gauge }) { $0.options.gauge = $1 }
        }
        toggle("Résumé du trajet", \.showsTrip)
        if style == .poster { toggle("Lignes entre les infos", \.showsLines) }
    }

    private static let thickness = ["Fine", "Moyenne", "Épaisse"]

    private func toggle(_ title: String, _ key: WritableKeyPath<StyleOptions, Bool>) -> some View {
        Toggle(title, isOn: Binding(get: { model.face.options[keyPath: key] }, set: { new in model.edit { $0.options[keyPath: key] = new } }))
            .menuActionDismissBehavior(.disabled)
    }

    private func option<T: Hashable>(_ title: String, _ all: [T], _ name: @escaping (T) -> String, get: @escaping (Face) -> T,
                                     _ set: @escaping (inout Face, T) -> Void) -> some View {
        Menu(title) {
            Picker(title, selection: Binding(get: { get(model.face) }, set: { new in model.edit { set(&$0, new) } })) {
                ForEach(all, id: \.self) { Text(name($0)).tag($0) }
            }
            .menuActionDismissBehavior(.disabled)
        }
    }

    @ViewBuilder private var bentoMenu: some View {
        choice("Côté gauche", SideLayout.allCases, \.title, { $0.left.layout }) { $0.left.change(to: $1) }
        choice("Côté droit", SideLayout.allCases, \.title, { $0.right.layout }) { $0.right.change(to: $1) }
        choice("Bande du bas", Bento.Strip.allCases, \.title, \.bento.strip) { $0.bento.strip = $1 }
        Menu("Centre") {
            choice("Contenu", CenterItem.allCases, \.title, \.center) { $0.center = $1 }
            navigationMenu
            choice("Taille de la vitesse", Bento.SpeedSize.allCases, \.title, \.bento.speed) { $0.bento.speed = $1 }
            choice("Jauge", RingItem.allCases, \.lineTitle, \.ring) { $0.ring = $1 }
            step("Épaisseur de la jauge", Self.thickness, \.gauge)
        }
        Menu("Cartes") {
            choice("Couleur", Bento.CardColor.allCases, \.title, \.bento.color) { $0.bento.color = $1 }
            choice("Fond", TileStyle.allCases, \.title, \.tiles) { $0.tiles = $1 }
            step("Coins", ["Peu arrondis", "Arrondis", "Très arrondis"], \.corners)
            step("Espacement", ["Serré", "Moyen", "Aéré"], \.spacing)
            step("Largeur des côtés", ["Étroits", "Moyens", "Larges"], \.sides)
        }
    }

    private func step(_ title: String, _ names: [String], _ key: WritableKeyPath<Bento, Bento.Step>) -> some View {
        Menu(title) {
            Picker(title, selection: Binding(get: { model.face.bento[keyPath: key] },
                                             set: { new in model.edit { $0.bento[keyPath: key] = new } })) {
                ForEach(Bento.Step.allCases) { Text(Bento.Step.title(names)($0)).tag($0) }
            }
            .menuActionDismissBehavior(.disabled)
        }
    }

    @ViewBuilder private var classicMenu: some View {
        choice("Côté gauche", SideLayout.allCases, \.title, { $0.left.layout }) { $0.left.change(to: $1) }
        choice("Côté droit", SideLayout.allCases, \.title, { $0.right.layout }) { $0.right.change(to: $1) }
        Divider()
        choice("Centre", CenterItem.allCases, \.title, \.center) { $0.center = $1 }
        navigationMenu
        choice("Anneau", RingItem.allCases, \.title, \.ring) { $0.ring = $1 }
        choice("Arcs", ArcStyle.allCases, \.title, \.arcStyle) { $0.arcStyle = $1 }
        choice("Fond des infos", TileStyle.allCases, \.title, \.tiles) { $0.tiles = $1 }
        choice("Coins du haut", CornerStyle.allCases, \.title, \.cornerStyle) { $0.cornerStyle = $1 }
    }

    @ViewBuilder private var navigationMenu: some View {
        if model.face.center == .navigation {
            Menu("Navigation au centre") {
                choice("Afficher", CenterNavigation.When.allCases, \.title, \.navigation.when) { $0.navigation.when = $1 }
                navigationToggle("Vitesse", \.showsSpeed)
                navigationToggle("Rue ou sortie", \.showsRoad)
                navigationToggle("Manœuvre suivante", \.showsFollowing)
                Divider()
                Toggle("Calculer les virages avec Plans", isOn: Binding(get: { model.usesMaps }, set: { model.usesMaps = $0 }))
                    .menuActionDismissBehavior(.disabled)
            }
        }
    }

    private func navigationToggle(_ title: String, _ key: WritableKeyPath<CenterNavigation, Bool>) -> some View {
        Toggle(title, isOn: Binding(get: { model.face.navigation[keyPath: key] }, set: { new in model.edit { $0.navigation[keyPath: key] = new } }))
            .menuActionDismissBehavior(.disabled)
    }

    private func choice<T: Hashable & Identifiable>(_ title: String, _ all: [T], _ name: KeyPath<T, String>,
                                                    _ get: @escaping (Face) -> T,
                                                    _ set: @escaping (inout Face, T) -> Void) -> some View {
        Menu(title) {
            Picker(title, selection: Binding(get: { get(model.face) }, set: { new in model.edit { set(&$0, new) } })) {
                ForEach(all) { Text($0[keyPath: name]).tag($0) }
            }
            // On compare souvent plusieurs dispositions : le menu ne se ferme qu'en touchant à côté.
            .menuActionDismissBehavior(.disabled)
        }
    }

    private func label(_ title: String, _ icon: String, width: CGFloat = 220, size: CGFloat = 20) -> some View {
        Label(title, systemImage: icon).font(.system(size: size * u))
            .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 6 * u)
            .frame(width: width * u, height: 44 * u)
            // En Bento, le panneau est déjà sur une carte de cette couleur.
            .background(model.face.style != .classic ? look.line.opacity(0.7) : look.tile, in: Capsule())
            .contentShape(Capsule())
    }
}

private extension RingItem {
    /// Hors du style classique, l'anneau devient une ligne.
    var lineTitle: String { self == .none ? "Masquée" : title }
}
