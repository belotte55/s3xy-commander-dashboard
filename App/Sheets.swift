import SwiftUI
import DashCore

/// Choix d'une complication. La recherche ne lit aucune donnée en direct : seule la grille se redessine.
struct PickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let model: DashModel
    let slot: SlotRef
    @State private var query = ""

    private var title: String {
        switch slot.place {
        case .arc: return "Choisir la jauge"
        case .text: return "Choisir l'info"
        case .corner: return "Choisir l'info du coin"
        case .left, .right: return "Choisir la complication"
        }
    }

    var body: some View {
        let look = Look(u: 0.9, dark: scheme == .dark, mode: model.config.colorMode, accent: model.config.accent)
        NavigationStack {
            PickerGrid(model: model, slot: slot, query: query) { dismiss() }
                .background(look.background)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher")
                .autocorrectionDisabled()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
        .environment(\.look, look)
    }
}

/// Aperçus en direct des complications trouvées.
private struct PickerGrid: View {
    @Environment(\.look) private var look
    let model: DashModel
    let slot: SlotRef
    let query: String
    let close: () -> Void

    var body: some View {
        let size = model.face.size(slot) ?? .small, current = model.face.item(slot)
        let all = Complication.choices(size), found = all.filter { $0.matches(query) }
        // Ce qui existe mais ne tient pas ici : le dire évite de croire que ça manque.
        let elsewhere = query.isEmpty ? [] : Complication.allCases.filter { !all.contains($0) && $0.matches(query) }
        ScrollView {
            if found.isEmpty { ContentUnavailableView.search(text: query) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: size == .small ? 100 : 145), spacing: 14)], spacing: 14) {
                ForEach(found) { item in
                    Button { choose(item) } label: {
                        VStack(spacing: 8) {
                            preview(item, size)
                            Text(item.title).font(.footnote).foregroundStyle(look.text)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(item == current ? look.text : look.line, lineWidth: item == current ? 2 : 1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(item == current ? .isSelected : [])
                }
            }
            .padding()
            if !elsewhere.isEmpty {
                Text("Pour un emplacement d'une autre taille : \(elsewhere.map(\.title).formatted(.list(type: .and).locale(Locale(identifier: "fr_FR"))))")
                    .font(.footnote).foregroundStyle(look.muted).padding(.horizontal).padding(.bottom)
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder private func preview(_ item: Complication, _ size: ComplicationSize) -> some View {
        let placed = Placed(id: slot, item: item, size: size, rect: CGRect(x: 0, y: 0, width: 130, height: size == .corner ? 72 : 64))
        switch size {
        case .text: TextCell(placed: placed, now: model.now, face: .ribbon, isEditing: true)
        case .corner: SlotContent(placed: placed, now: model.now, tiles: .plain, corners: model.face.cornerStyle, isEditing: true)
        default: ComplicationView(item: item, size: size, now: model.now, tiles: model.face.tiles)
        }
    }

    private func choose(_ item: Complication) {
        model.edit { $0.set(item, at: slot) }
        model.askLocation(for: item)
        close()
    }
}

/// Ne lit aucune donnée en direct dans son propre corps : ses menus seraient reconstruits dix fois par seconde
/// et iOS 26 ignorerait les choix. Les valeurs qui bougent sont dans `LiveRow`.
/// Page sur laquelle s'ouvrent les réglages.
enum SettingsStart: Identifiable {
    case all, theme
    var id: Self { self }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: DashModel
    let start: SettingsStart

    var body: some View {
        switch start {
        case .all: SettingsView(model: model)
        case .theme:
            NavigationStack {
                ThemeSettings(model: model) { dismiss() }
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Bindable var model: DashModel
    @AppStorage("hintSeen") private var hintSeen = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { HistoryView(model: model) } label: { Label("Historique", systemImage: "list.bullet.rectangle") }
                    NavigationLink { AssistSettings(model: model) { dismiss() } } label: { Label("Régulateur et conduite auto", systemImage: "steeringwheel") }
                    NavigationLink { ThemeSettings(model: model) { dismiss() } } label: { Label("Thème", systemImage: "wand.and.stars") }
                    NavigationLink { WeatherSettings(model: model) { dismiss() } } label: { Label("Météo", systemImage: "cloud.sun.rain") }
                    NavigationLink { AlertsView(model: model) } label: { Label("Alertes", systemImage: "bell") }
                    NavigationLink { BackupView(model: model) } label: { Label("Sauvegarde", systemImage: "icloud") }
                }
                Section("Couleurs") {
                    Picker("Couleurs", selection: $model.config.colorMode) {
                        Text("Noir et blanc").tag(ColorMode.mono)
                        Text("Une couleur").tag(ColorMode.single)
                        Text("Par type d'info").tag(ColorMode.byType)
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    if model.config.colorMode == .single { accents }
                    Picker("Apparence", selection: $model.config.appearance) {
                        Text("Automatique").tag(Appearance.auto)
                        Text("Jour").tag(Appearance.day)
                        Text("Nuit").tag(Appearance.night)
                        Text("Nuit avec les phares").tag(Appearance.lights)
                    }
                }
                Section {
                    choice("Baisser la luminosité", $model.config.dimming, Dimming.allCases, \.title)
                    if model.config.dimming != .never {
                        LabeledContent("Luminosité restante : \(model.config.dimLevel) %") {
                            Slider(value: Binding(get: { Double(model.config.dimLevel) }, set: { model.config.dimLevel = Int($0) }),
                                   in: 20...100, step: 5) { Text("Luminosité restante") }.frame(width: 260)
                        }
                    }
                    if model.config.dimming == .hours {
                        hour("De", $model.config.dimStart)
                        hour("À", $model.config.dimEnd)
                    }
                } header: { Text("Nuit") } footer: {
                    Text("Assombrit l'app seulement, sans changer la luminosité de l'iPhone.")
                }
                Section {
                    choice("Afficher les témoins", $model.config.lampPlace, LampPlace.allCases, \.title)
                    ForEach(Lamp.allCases) { lamp in
                        Toggle(isOn: Binding(get: { model.config.lamps.contains(lamp) }, set: { on in
                            if on { model.config.lamps.insert(lamp) } else { model.config.lamps.remove(lamp) }
                        })) { Label(lamp.title, systemImage: lamp.symbol) }
                    }
                    Toggle("Montrer les feux éteints en gris", isOn: $model.config.showsLampsOff)
                    Toggle("Couleurs habituelles des témoins", isOn: $model.config.colorsLamps)
                } header: { Text("Feux") } footer: {
                    Text("L'info « Feux » se place aussi autour du cercle et suit ces choix. La voiture ne transmet pas son capteur de pluie : le témoin suit les essuie-glaces.")
                }
                Section {
                    Picker("Passage d'une vue à l'autre", selection: $model.config.transition) {
                        ForEach(PageTransition.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    Toggle("Revenir à la première après la dernière", isOn: $model.config.loopsPages)
                    Button("Toutes les vues…") { dismiss(); model.openOverview() }
                } header: { Text("Passage d'une vue à l'autre") } footer: {
                    Text("Glissement : les vues sont côte à côte et suivent le doigt. Balaye vers le haut pour toutes les voir, les déplacer, en ajouter ou en supprimer.")
                }
                Section {
                    screenRow("Stationnement", $model.config.autoParked, .parked)
                    screenRow("Charge", $model.config.autoCharging, .charging)
                } header: { Text("Écrans automatiques") } footer: {
                    Text("Ils remplacent le cadran quand la voiture est en P ou branchée. Balaye pour revenir aux cadrans.")
                }
                Section {
                    Toggle("Vitesse toujours au centre en roulant", isOn: $model.config.keepsSpeed)
                    choice("Autonomie réelle d'après", $model.config.rangeBasis, RangeBasis.allCases, \.title)
                    Toggle("Énergie récupérée en %", isOn: $model.config.regenInPercent)
                    Picker("Conso récente", selection: $model.config.trendMinutes) {
                        ForEach(DashConfig.trendChoices, id: \.self) { Text("\($0) min").tag($0) }
                    }
                } header: { Text("Conduite") } footer: {
                    Text("Hors de P, la vitesse remplace ce que le cadran affiche au centre. ")
                }
                Section {
                    ThresholdRows(title: "Orange", value: $model.config.orangeOver)
                    ThresholdRows(title: "Rouge", value: $model.config.redOver)
                } header: { Text("Couleur de la vitesse") } footer: { Text(speedColors) }
                Section {
                    Picker("Objectif", selection: $model.config.chargeTarget) {
                        ForEach(DashConfig.chargeTargets, id: \.self) { Text("\($0) %").tag($0) }
                    }
                    Picker("Batterie prête à partir de", selection: $model.config.prepTemp) {
                        ForEach(DashConfig.prepTemps, id: \.self) { Text("\($0) °C").tag($0) }
                    }
                } header: { Text("Charge") } footer: {
                    Text("L'objectif sert à l'heure de fin, au temps restant et au repère de l'anneau. Rien ne change dans la voiture.")
                }
                Section {
                    PriceField(title: "Maison ou borne lente", currency: model.config.currency, value: $model.config.homePrice)
                    PriceField(title: "Borne rapide", currency: model.config.currency, value: $model.config.fastPrice)
                    choice("Monnaie", $model.config.currency, Currency.allCases, \.title)
                    Picker("Pertes à la charge", selection: $model.config.lossPercent) {
                        ForEach(DashConfig.losses, id: \.self) { Text("\($0) %").tag($0) }
                    }
                    Picker("Nouveau trajet après un arrêt de", selection: $model.config.tripPause) {
                        ForEach(DashConfig.tripPauses, id: \.self) { Text($0 < 60 ? "\($0) min" : "\($0 / 60) h").tag($0) }
                    }
                } header: { Text("Trajets et coûts") } footer: {
                    Text("La batterie reçoit un peu moins que ce que tu paies : les pertes corrigent cet écart. Le prix d'une charge se change aussi dans l'historique.")
                }
                tilt
                Section {
                    Toggle("Calculer les virages avec Plans", isOn: $model.usesMaps)
                    if model.config.usesMaps { RouteRow(model: model) }
                    choice("Annoncer les virages", $model.config.turnPlace, TurnPlace.allCases, \.title)
                    if model.config.turnPlace != .hidden {
                        choice("Moment", $model.config.turnLead, TurnLead.allCases, \.title)
                    }
                    Picker("Jauge « Distance virage » pleine à", selection: $model.config.turnGauge) {
                        ForEach(DashConfig.turnGauges, id: \.self) { Text($0 < 1000 ? "\($0) m" : "\($0 / 1000) km").tag($0) }
                    }
                } header: { Text("Navigation") } footer: {
                    Text("La voiture donne la destination, pas les virages. L'app calcule donc sa propre route : ta position et ta destination sont envoyées à Apple, et la flèche peut différer de l'écran de la Tesla. « Grand » remplace les infos de ce côté pendant l'approche.")
                }
                Section {
                    NavigationLink("Animations") { HandsSettings(model: model) { dismiss() } }
                    Toggle("Bandeau", isOn: $model.config.handsOnBanner)
                    Toggle("Son", isOn: $model.config.handsOnPlays)
                    Toggle("Vibration", isOn: $model.config.handsOnVibrates)
                    Toggle("Dès que les mains ne sont plus détectées", isOn: $model.config.handsOnEarly)
                } header: { Text("Mains sur le volant") } footer: {
                    Text("Reprend la demande de l'Autopilot, en roulant seulement. Pas encore confirmé sur ta voiture : garde les yeux sur son écran, c'est lui qui compte.")
                }
                Section {
                    PlaceRow(model: model)
                    choice("Boussole", $model.config.compassStyle, CompassStyle.allCases, \.title)
                    Toggle("Remettre le dénivelé à zéro avec le trajet", isOn: $model.config.climbFollowsTrip)
                } header: { Text("Altitude et boussole") } footer: {
                    Text("Mesurées par le GPS de l'iPhone, qui ne sert que si une vue les affiche. Ces mesures restent sur l'iPhone. Le cap se lit en roulant. Touche « Dénivelé » pour le remettre à zéro.")
                }
                Section {
                    Toggle("Limitation de vitesse", isOn: $model.config.showsSpeedLimit)
                    Toggle("Angle mort", isOn: $model.config.showsBlindSpot)
                } header: { Text("Aides à vérifier") } footer: {
                    Text("Ces deux signaux n'ont pas encore été confirmés sur ta voiture. Ne t'y fie pas : regarde toujours tes rétroviseurs et l'angle mort.")
                }
                Section {
                    Picker("Données", selection: $model.source) {
                        Text("Ma voiture").tag(Source?.some(.car))
                        Text("Simulation").tag(Source?.some(.simulation))
                    }
                    Toggle("Remettre les min/max à zéro avec le trajet", isOn: $model.config.peaksFollowTrip)
                    Toggle("Montrer le max sur « Puissance »", isOn: $model.config.showsPowerMax)
                    Button("Remettre les min/max à zéro") { model.resetAllPeaks() }
                    Button("Remettre le trajet à zéro") { model.resetTrip() }
                } header: { Text("Source") } footer: {
                    Text("L'app lit les données du Commander et n'envoie aucune commande à la voiture.")
                }
                Section {
                    ForEach(CarScale.allCases) { scale in
                        Picker(scale.title, selection: Binding(get: { model.config.scale(scale) }, set: { model.config.setScale(scale, $0) })) {
                            ForEach(CarScale.choices, id: \.self) { Text(CarScale.label($0)).tag($0) }
                        }
                        ScaleRow(model: model, scale: scale)
                    }
                    Toggle("Noter ces valeurs dans le journal", isOn: $model.config.notesRawValues)
                } header: { Text("Échelles à confirmer") } footer: {
                    Text("L'unité de ces valeurs n'est pas connue. Choisis le facteur qui donne un nombre juste. Le relevé se fait en roulant et en charge, sans lieu ni titre de morceau.")
                }
                Section {
                    RawRows(model: model)
                } header: { Text("Valeurs brutes à vérifier") } footer: {
                    Text("À comparer avec l'écran de la voiture, à l'arrêt ou par un passager.")
                }
                Section {
                    NavigationRows(model: model)
                } header: { Text("Navigation reçue de la voiture") } footer: {
                    Text("Lance un itinéraire sur l'écran de la Tesla et attends une ou deux minutes. « — » : la voiture n'envoie rien.")
                }
                Section { Button("Revoir la prise en main") { hintSeen = false; dismiss(); model.endEditing() } }
                if !model.link.log.isEmpty {
                    Section("Journal de connexion") {
                        Button("Copier le journal") { UIPasteboard.general.string = model.link.log.joined(separator: "\n") }
                        Text(model.link.log.suffix(30).joined(separator: "\n"))
                            .font(.caption.monospaced()).textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }

    private func choice<T: Hashable & Identifiable>(_ title: String, _ value: Binding<T>, _ all: [T],
                                                    _ name: KeyPath<T, String>) -> some View {
        Picker(title, selection: value) { ForEach(all) { Text($0[keyPath: name]).tag($0) } }
    }

    /// Exemple concret, pour comparer des km/h et des %.
    private var speedColors: String {
        let c = model.config
        func part(_ name: String, _ t: SpeedThreshold, _ limit: Int) -> String? {
            t.isOn ? "\(name) au-delà de \(Reading.number(t.speed(limit: limit).rounded(.down)))" : nil
        }
        let lines = [50, 110].compactMap { limit in
            let parts = [part("orange", c.orangeOver, limit), part("rouge", c.redOver, limit)].compactMap { $0 }
            return parts.isEmpty ? nil : "Limite à \(limit) : \(parts.joined(separator: ", "))."
        }
        return (lines + ["Dépend de la limitation lue par la voiture, pas encore confirmée."]).joined(separator: " ")
    }

    private func hour(_ title: String, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) { ForEach(0..<24, id: \.self) { Text("\($0) h").tag($0) } }
    }

    private func screenRow(_ title: String, _ isOn: Binding<Bool>, _ page: Page) -> some View {
        HStack {
            Toggle(title, isOn: isOn).fixedSize()
            Spacer()
            Button("Personnaliser") { dismiss(); model.beginEditing(page) }.buttonStyle(.borderless)
        }
    }

    private var tilt: some View {
        Section {
            TiltRows(model: model)
            Picker("Échelle de l'accélération", selection: $model.config.gScale) {
                ForEach(DashConfig.gScales, id: \.self) { Text("\(Reading.number($0, 1)) g").tag($0) }
            }
        } header: { Text("Inclinaison et accélération") } footer: {
            Text("La tare sert aux deux. Mesurée par l'iPhone. À refaire si tu bouges le support. Elle s'affiche en haut d'un cadran : appui long, Disposition, Inclinaison.")
        }
    }

    private var accents: some View {
        let look = Look(dark: scheme == .dark)
        return HStack(spacing: 18) {
            ForEach(Accent.allCases, id: \.self) { accent in
                Button { model.config.accent = accent } label: {
                    Circle().fill(look.color(accent)).frame(width: 30, height: 30)
                        .padding(4)
                        .overlay { if model.config.accent == accent { Circle().stroke(look.text, lineWidth: 2) } }
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accent.title)
                .accessibilityAddTraits(model.config.accent == accent ? .isSelected : [])
            }
        }
    }
}

/// Valeurs de l'inclinaison en direct, et tare.
private struct TiltRows: View {
    let model: DashModel
    @State private var confirmsTare = false

    var body: some View {
            if model.tiltReady {
                LiveRow("Avant / arrière") { degrees(model.now.tilt?.pitch) }
                LiveRow("Gauche / droite") { degrees(model.now.tilt?.roll) }
            }
            if model.hasMotion {
                Button(model.tiltReady ? "Refaire la tare" : "Faire la tare") { confirmsTare = true }
                    .disabled(!model.canTare)
                    .confirmationDialog("La voiture est-elle à l'arrêt, sur un sol plat ?", isPresented: $confirmsTare,
                                        titleVisibility: .visible) {
                        Button("Oui, mémoriser cette position") { model.tare() }
                        Button("Annuler", role: .cancel) {}
                    } message: { Text("L'iPhone doit être sur son support, dans sa position habituelle.") }
                if model.tiltReady {
                    Button("Effacer la tare", role: .destructive) { model.clearTare() }
                }
            } else {
                Text("Capteur de mouvement indisponible sur cet appareil.").foregroundStyle(.secondary)
            }
    }

    private func degrees(_ value: Double?) -> String { value.map { "\(Reading.number($0, 1))°" } ?? "iPhone déplacé" }
}

private struct RawRows: View {
    let model: DashModel

    var body: some View {
        LiveRow("Vitesse") { text(model.raw.speedKmh.map(Int.init)) }
        LiveRow("Pédale") { text(model.raw.accelPedalPercent.map(Int.init)) }
        LiveRow("Puissance arrière") { text(model.raw.rearPowerKw.map(Int.init)) }
        LiveRow("Limitation") { text(model.raw.autopilotSpeedLimit.map(Int.init)) }
        LiveRow("Angle mort gauche") { text(model.raw.autopilotBlindSpotRearLeftRaw.map(Int.init)) }
        LiveRow("Angle mort droit") { text(model.raw.autopilotBlindSpotRearRightRaw.map(Int.init)) }
        LiveRow("État de charge") { text(model.raw.chargeStatus.map(Int.init)) }
        LiveRow("Antibrouillard avant") { text(model.raw.lightsFogFront.map(Int.init)) }
        LiveRow("Antibrouillard arrière") { text(model.raw.lightsFogRear.map(Int.init)) }
        LiveRow("Commande des feux") { text(model.raw.autoLights.map(Int.init)) }
        LiveRow("Coffre avant") { text(model.raw.frunkRaw.map(Int.init)) }
        LiveRow("Coffre arrière") { text(model.raw.trunkRaw.map(Int.init)) }
        LiveRow("Essuie-glaces") { text(model.raw.wiperSpeed.map(Int.init)) }
        LiveRow("Autopilot") { text(model.raw.autopilotCurrentState.map(Int.init)) }
        LiveRow("Distance de suivi") { text(model.raw.autopilotFollowDistance.map(Int.init)) }
        LiveRow("Mains sur le volant") { text(model.raw.autopilotHandsOnState.map(Int.init)) }
        LiveRow("Ventilation") { text(model.raw.climateFanSpeed.map(Int.init)) }
        LiveRow("Volume") { "\(text(model.raw.mediaAudioVolume.map(Int.init))) / \(text(model.raw.mediaAudioVolumeMax.map(Int.init)))" }
        LiveRow("Morceau (secondes)") { "\(text(model.raw.mediaNowPlayingElapsedSec.map(Int.init))) / \(text(model.raw.mediaNowPlayingDurationSec.map(Int.init)))" }
        LiveRow("Mode d'accélération") { text(model.raw.accelerationMode.map(Int.init)) }
    }

    private func text(_ value: Int?) -> String { value.map(String.init) ?? Reading.missing }
}

/// Un seuil : actif ou non, écart avec la limitation, unité.
private struct ThresholdRows: View {
    let title: String
    @Binding var value: SpeedThreshold

    var body: some View {
        Toggle(title, isOn: $value.isOn)
        if value.isOn {
            HStack(spacing: 16) {
                Stepper(value.title, value: $value.amount, in: SpeedThreshold.amounts)
                Picker("Unité", selection: $value.unit) {
                    ForEach(SpeedThreshold.Unit.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 130)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Seuil \(title.lowercased())")
        }
    }
}

private struct NavigationRows: View {
    let model: DashModel

    var body: some View {
        LiveRow("Destination") { model.raw.navDestinationLocationName.map { $0.isEmpty ? "(vide)" : $0 } ?? Reading.missing }
        LiveRow("Position de la destination") {
            guard model.raw.navDestinationLatitude != nil else { return Reading.missing }
            return GeoPoint(known: model.raw.navDestinationLatitude, model.raw.navDestinationLongitude) == nil ? "0, 0" : "Reçue"
        }
        LiveRow("Distance") { model.raw.navDistanceInMiles.map { "\(Reading.number(Double($0) * 1.609344, 1)) km" } ?? Reading.missing }
        LiveRow("Temps restant") { model.raw.navMinutesToArrival.map { "\(Reading.number(Double($0))) min" } ?? Reading.missing }
    }
}

/// État du calcul, et de quoi autoriser la position si ce n'est pas fait.
private struct RouteRow: View {
    let model: DashModel

    var body: some View {
        LabeledContent("État", value: model.route.status.detail)
        if model.route.status == .needsPermission { Button("Autoriser la position") { model.route.askPermission() } }
    }
}

/// État du GPS, et de quoi l'autoriser si ce n'est pas fait.
private struct PlaceRow: View {
    let model: DashModel

    var body: some View {
        LabeledContent("Position", value: model.source == .simulation ? "Simulée" : model.places.detail)
        if model.places.status == .needsPermission { Button("Autoriser la position") { model.places.askPermission() } }
    }
}

/// Nombre reçu et valeur obtenue avec le facteur choisi, en direct.
private struct ScaleRow: View {
    let model: DashModel
    let scale: CarScale

    var body: some View {
        Text(raw.map { "Reçu : \(Reading.number($0)), affiché : \(Reading.number($0 * model.config.scale(scale), 1)) \(scale.unit)" } ?? "Rien reçu")
            .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
    }

    private var raw: Double? {
        let s = model.now.state
        switch scale {
        case .brakes: return s.brakes?.hottest
        case .coolant: return s.coolantBattery
        case .torque: return s.rearTorque
        case .chargerVolts: return s.chargerVolts
        case .chargerAmps: return s.chargerAmps
        }
    }
}

/// Une ligne qui se met à jour seule, sans toucher au reste de la liste.
private struct LiveRow: View {
    let title: String
    let value: () -> String

    init(_ title: String, _ value: @escaping () -> String) { self.title = title; self.value = value }

    var body: some View { LabeledContent(title, value: value()) }
}
