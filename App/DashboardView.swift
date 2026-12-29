import SwiftUI
import DashCore

/// Porte les fenêtres. Ne lit aucune donnée en direct : à chaque mise à jour de cette vue, SwiftUI redessine
/// la fenêtre ouverte, et iOS 26 ignore alors les choix faits dans ses menus.
struct DashboardView: View {
    let model: DashModel
    @State private var slot: SlotRef?
    @State private var settings: SettingsStart?
    @State private var gallery: GalleryPurpose?

    /// Point fixe du zoom entre l'écran entier et la vignette du milieu.
    private var zoomAnchor: UnitPoint {
        let s = OverviewView.cardScale, h = Look.size.height
        return UnitPoint(x: 0.5, y: (OverviewView.previewY - s * h / 2) / (h - s * h))
    }

    var body: some View {
        ZStack {
            BlindSpots(model: model)
            PageDeck(model: model) { page, isCurrent in
                DashboardCanvas(model: model, page: page, isCurrent: isCurrent, slot: $slot, settings: $settings, gallery: $gallery)
                    .modifier(AssistGlowReader(model: model))
            }
            // La vue rétrécit jusqu'à la taille de sa vignette, et inversement.
            .scaleEffect(model.showsOverview ? OverviewView.cardScale : 1, anchor: zoomAnchor)
            .opacity(model.showsOverview ? 0 : 1)
            .allowsHitTesting(!model.showsOverview)
            .accessibilityHidden(model.showsOverview)
            .accessibilityAction(named: "Toutes les vues") { model.openOverview() }
            WeatherOverlay(model: model)
            ThemeOverlay(model: model)
            AssistOverlay(model: model)
            HandsOverlay(model: model)
            if model.showsOverview {
                OverviewView(model: model) { gallery = .add }
                    .transition(.scale(scale: 1 / OverviewView.cardScale, anchor: zoomAnchor).combined(with: .opacity))
            }
            DashboardNotices(model: model)
        }
            .animation(.spring(duration: 0.35, bounce: 0), value: model.showsOverview)
            .onChange(of: model.showsOverview) { _, shown in if !shown { gallery = nil } }
            .sheet(item: $slot) { PickerView(model: model, slot: $0) }
            .sheet(item: $settings) { SettingsSheet(model: model, start: $0) }
            .sheet(item: $gallery) { FaceGallery(model: model, purpose: $0) }
            .onChange(of: model.isEditing) { _, editing in
                // La voiture a démarré : tout se referme.
                if !editing { slot = nil; settings = nil; gallery = nil }
            }
    }
}

/// Une vue complète. Pendant un glissement, deux sont à l'écran.
private struct DashboardCanvas: View {
    @Environment(\.look) private var look
    let model: DashModel
    let page: Page
    let isCurrent: Bool
    @Binding var slot: SlotRef?
    @Binding var settings: SettingsStart?
    @Binding var gallery: GalleryPurpose?
    @State private var drag: Drag?

    struct Drag: Equatable {
        var slot: SlotRef
        var offset: CGSize
        var target: SlotRef?
    }

    private var u: CGFloat { look.u }
    private var face: Face { model.config[page] }
    private var state: CarState { model.now.state }
    static let center = FaceLayout.center
    private var isBento: Bool { face.style == .bento }
    private var bento: BentoLayout {
        BentoLayout(face, showsStrip: face.bento.strip != .hidden || stripIsTaken, turnSide: coveredSide)
    }
    private var isFree: Bool { face.style.isFree }
    private var free: StyleLayout {
        StyleLayout(face, focused: model.focused && !model.isEditing, turnRight: model.config.turnPlace == .right)
    }
    /// Milieu de l'écran, ou de la zone de la vitesse.
    private var midX: CGFloat { isFree ? free.center.midX : isBento && !model.focused ? bento.center.midX : Self.center.x }
    /// En style libre, le virage a sa propre place, sauf en bandeau.
    private var freeTurn: NextTurn? { isFree && free.turn != nil && model.config.turnPlace != .banner ? announcedTurn : nil }

    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.6) { model.beginEditing() }
                .accessibilityHidden(true)
            if !model.focused {
                Group { if isFree { freeSurroundings } else if isBento { bentoSurroundings } else { surroundings } }
                    .zIndex(1)
                    .transition(.opacity)
                    .opacity(model.isLive || model.isEditing ? 1 : 0.4)
            }
            if isFree { freeCenter } else if isBento { bentoCenter } else { center }
            header.zIndex(2)
            footer.zIndex(2)
            if !isFree, model.config.lampPlace == .bottom, model.isLive, !model.focused, !model.isEditing {
                LampRow(lit: state.lamps, config: model.config)
                    .position(x: midX * u, y: 449 * u)
            }
        }
        .frame(width: Look.size.width * u, height: Look.size.height * u)
        .coordinateSpace(.named("dash"))
        .offset(model.shift)
        .animation(.easeInOut(duration: 0.25), value: isFree ? free : nil)
        .animation(.easeInOut(duration: 0.25), value: model.focused)
        .animation(.easeInOut(duration: 0.25), value: coveredSide)
        .animation(.easeInOut(duration: 0.25), value: isBento ? bento : nil)
        .animation(.linear(duration: 3), value: model.shift)
        .accessibilityAction(named: "Personnaliser l'écran") { model.beginEditing() }
        .accessibilityAction(named: "Cadran suivant") { model.turnPage(1) }
        .sensoryFeedback(.impact, trigger: model.isEditing) { _, new in new }
        .sensoryFeedback(.selection, trigger: drag?.target)
        .onChange(of: model.isEditing) { _, editing in if !editing { drag = nil } }
    }

    // MARK: - Centre

    private var center: some View {
        let scale: CGFloat = model.focused ? 1.2 : 1
        var big = look
        big.u = u * scale
        return Group {
            if model.isEditing {
                ZStack {
                    Circle().stroke(look.line, lineWidth: 2 * u)
                    EditPanel(model: model, openGallery: { gallery = $0 }) { settings = $0 }.equatable()
                }
                .frame(width: 308 * u, height: 308 * u)
            } else {
                ZStack {
                    CenterView(face: face, now: model.now, config: model.config,
                               item: face.center(model.now), showsContent: model.isLive,
                               // En vitesse seule, le bas de l'écran est pris par les alertes.
                               showsLamps: model.config.lampPlace == .circle || (model.config.lampPlace == .bottom && model.focused))
                    if !model.isLive { LinkView(model: model) }
                }
                    .contentShape(Circle())
                    // Seul l'intérieur du cercle bascule en vitesse seule.
                    .onTapGesture { if model.isLive { model.focused.toggle() } }
                    .onLongPressGesture(minimumDuration: 0.6) { model.beginEditing() }
                    .accessibilityAction(named: model.focused ? "Afficher les infos" : "Masquer les infos") {
                        model.focused.toggle()
                    }
            }
        }
        .environment(\.look, big)
        .position(x: Self.center.x * u, y: Self.center.y * u)
    }

    /// Tout le décor, puis une zone sensible sur la vitesse.
    private var freeCenter: some View {
        let layout = free, zone = layout.center
        return ZStack {
            StyleCanvas(face: face, layout: layout, now: model.now, config: model.config,
                        item: face.center(model.now),
                        showsContent: model.isLive, isEditing: model.isEditing, hidesGauge: freeTurn != nil)
            if model.isEditing {
                EditPanel(model: model, openGallery: { gallery = $0 }) { settings = $0 }.equatable()
                    .position(x: layout.edit.x * u, y: layout.edit.y * u)
            } else {
                Color.clear.contentShape(Rectangle())
                    .frame(width: zone.width * u, height: zone.height * u)
                    .onTapGesture { if model.isLive { model.focused.toggle() } }
                    .onLongPressGesture(minimumDuration: 0.6) { model.beginEditing() }
                    .accessibilityAction(named: model.focused ? "Afficher les infos" : "Masquer les infos") { model.focused.toggle() }
                    .position(x: zone.midX * u, y: zone.midY * u)
                if !model.isLive { LinkView(model: model).position(x: zone.midX * u, y: 231 * u) }
            }
        }
    }

    private var freeSurroundings: some View {
        let layout = free
        return ZStack {
            ForEach(slots) { placed in
                let hidden = freeTurn != nil && layout.covered.contains(placed.id.index)
                slotView(placed).opacity(hidden ? 0 : 1).accessibilityHidden(hidden)
            }
            if let turn = freeTurn, let rect = layout.turn {
                Group {
                    if face.style == .ribbon {
                        TurnView(turn: turn, stacked: true)
                    } else {
                        TurnColumn(turn: turn).environment(\.look, scaled(min(rect.width / FaceLayout.columnWidth, rect.height / FaceLayout.columnHeight)))
                    }
                }
                .frame(width: rect.width * u, height: rect.height * u)
                .position(x: rect.midX * u, y: rect.midY * u)
                .transition(.opacity)
            }
        }
    }

    private func scaled(_ scale: CGFloat) -> Look {
        var big = look
        big.u *= scale
        return big
    }

    /// Même rôle que le cercle : toucher la carte bascule en vitesse seule.
    private var bentoCenter: some View {
        let rect = model.focused ? CGRect(x: 200, y: 40, width: 600, height: 380) : bento.center
        return ZStack {
            if !model.focused { BentoBackground(face: face) }
            if model.isEditing {
                EditPanel(model: model, openGallery: { gallery = $0 }) { settings = $0 }.equatable()
                    // Sous le bouton « Annuler ».
                    .offset(y: (187 - rect.height / 2) * u)
            } else {
                BentoCenter(face: face, now: model.now, config: model.config,
                            item: face.center(model.now), size: rect.size,
                            showsContent: model.isLive,
                            showsLamps: model.config.lampPlace == .circle || (model.config.lampPlace == .bottom && model.focused))
                if !model.isLive { LinkView(model: model) }
            }
        }
        .frame(width: rect.width * u, height: rect.height * u)
        .contentShape(Rectangle())
        .onTapGesture { if model.isLive, !model.isEditing { model.focused.toggle() } }
        .onLongPressGesture(minimumDuration: 0.6) { model.beginEditing() }
        .accessibilityAction(named: model.focused ? "Afficher les infos" : "Masquer les infos") { model.focused.toggle() }
        .position(x: rect.midX * u, y: rect.midY * u)
    }

    private var bentoSurroundings: some View {
        let layout = bento
        return ZStack {
            if let strip = layout.strip {
                ZStack {
                    BentoBackground(face: face)
                    if !model.isEditing, let message = stripMessage {
                        BentoMessage(text: message.0, color: message.1)
                    } else if !model.isEditing, let turn = bannerTurn {
                        TurnView(turn: turn, banner: true)
                    } else if face.bento.strip == .trip {
                        BentoMessage(text: model.now.trip.summary, color: look.text)
                    }
                }
                .frame(width: strip.width * u, height: strip.height * u)
                .position(x: strip.midX * u, y: strip.midY * u)
            }
            ForEach(slots) { placed in
                let hidden = placed.id.place == coveredSide || (placed.id.place == .arc && stripIsTaken)
                slotView(placed).opacity(hidden ? 0 : 1).accessibilityHidden(hidden)
            }
            if let turn = announcedTurn, let rect = coveredSide == .left ? layout.left : coveredSide == .right ? layout.right : nil {
                let paint = BentoPaint(look, family: .trip, vivid: face.bento.color != .neutral, tinted: false)
                var big = paint.look
                let _ = big.u *= min(rect.width / FaceLayout.columnWidth, rect.height / FaceLayout.columnHeight) * 0.95
                ZStack {
                    BentoBackground(face: face, fill: paint.fill, isColored: face.bento.color != .neutral)
                    TurnColumn(turn: turn).environment(\.look, big)
                }
                .frame(width: rect.width * u, height: rect.height * u)
                .position(x: rect.midX * u, y: rect.midY * u)
                .transition(.opacity)
            }
        }
    }

    private var stripIsTaken: Bool { !model.isEditing && (stripMessage != nil || bannerTurn != nil) }

    /// Alerte, qui passe avant tout le reste dans la bande.
    private var stripMessage: (String, Color)? {
        if model.isLive, let alert = state.alert { return (alert, look.warning) }
        return model.banner.map { ($0.text, $0.isCritical ? look.critical : look.warning) }
    }

    // MARK: - Autour du cercle

    private var surroundings: some View {
        ZStack {
            if face.arcStyle == .full { ForEach(0..<4, id: \.self) { gauge($0) } }
            ForEach(slots) { placed in
                slotView(placed)
                    .opacity(placed.id.place == coveredSide ? 0 : 1)
                    .accessibilityHidden(placed.id.place == coveredSide)
            }
            if let turn = announcedTurn, let coveredSide {
                TurnColumn(turn: turn)
                    .position(x: ((coveredSide == .left ? FaceLayout.leftX : FaceLayout.rightX) + FaceLayout.columnWidth / 2) * u,
                              y: (FaceLayout.columnTop + FaceLayout.columnHeight / 2) * u)
                    .transition(.opacity)
            }
        }
    }

    private func gauge(_ i: Int) -> some View {
        let gauge = FaceLayout.gauges[i]
        return GaugeView(index: i, item: face.arcs[i], now: model.now)
            // En édition, toucher l'arc revient à toucher son libellé.
            .contentShape(ArcBand(arc: Arc(start: gauge.start, sweep: gauge.sweep), width: 44 * u))
            .onTapGesture { slot = SlotRef(.arc, i) }
            .allowsHitTesting(model.isEditing)
            .position(x: Self.center.x * u, y: Self.center.y * u)
            .accessibilityHidden(true)
    }

    // MARK: - Emplacements

    private var slots: [Placed] { isFree ? FaceLayout.slots(face, free) : FaceLayout.slots(face, bento) }

    private func slotView(_ placed: Placed) -> some View {
        let slot = placed.id, rect = placed.rect, item = placed.item
        let isDragged = drag?.slot == slot
        return Group {
            if isFree {
                TextCell(placed: placed, now: model.now, face: face, isEditing: model.isEditing)
            } else if isBento {
                BentoCard(placed: placed, now: model.now, face: face, isEditing: model.isEditing)
            } else {
                SlotContent(placed: placed, now: model.now, tiles: face.tiles, corners: face.cornerStyle, isEditing: model.isEditing)
            }
        }
        .modifier(Editable(isEditing: model.isEditing, isDragged: isDragged, isTarget: drag?.target == slot,
                           isRefused: drag != nil && !isDragged && !face.canSwap(drag!.slot, slot),
                           label: item.title, tap: { self.slot = slot }, drag: dragGesture(slot),
                           reset: item.resetsOnTap && slot.place != coveredSide ? { model.resetPeaks(item) } : nil,
                           edit: { model.beginEditing() }))
        .offset(isDragged ? drag!.offset : .zero)
        .position(x: rect.midX * u, y: rect.midY * u)
        .zIndex(isDragged ? 1 : 0)
    }

    private func dragGesture(_ slot: SlotRef) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("dash"))
            .onChanged { value in
                let point = CGPoint(x: value.location.x / u, y: value.location.y / u)
                let target = slots.first { $0.rect.contains(point) && face.canSwap(slot, $0.id) }?.id
                drag = Drag(slot: slot, offset: value.translation, target: target)
            }
            .onEnded { _ in
                if let target = drag?.target { model.edit { $0.swap(slot, target) } }
                withAnimation(.snappy) { drag = nil }
            }
    }

    // MARK: - Haut et bas

    @ViewBuilder private var header: some View {
        Group {
            if model.isEditing {
                if model.canUndo {
                    Button { model.undo() } label: {
                        Label("Annuler", systemImage: "arrow.uturn.backward").font(.system(size: 20 * u))
                            .foregroundStyle(look.text)
                            .padding(.horizontal, 18 * u).frame(height: 46 * u)
                            .background(isBento || isFree ? look.line.opacity(0.7) : look.tile, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else if isCurrent, let flash = model.flash {
                pill(flash, look.text)
            } else if let turn = bannerTurn, !isBento || model.focused {
                TurnView(turn: turn, banner: true)
                    .frame(width: 330 * u, height: (model.focused ? 40 : 64) * u)
                    .transition(.opacity)
            } else if model.source == .simulation {
                pill("Simulation", look.warning)
            }
        }
        .position(x: midX * u, y: (isFree && !(model.focused && bannerTurn != nil) ? (model.isEditing ? 64 : free.headerY) : isBento && !model.focused ? (model.isEditing ? 64 : 16) : model.focused ? 22 : 40) * u)
    }

    /// Virage assez proche pour être annoncé en haut de l'écran.
    private var announcedTurn: NextTurn? {
        // Le style Ville montre toujours le prochain virage.
        // Au centre, il est déjà sous les yeux.
        (face.style != .city || model.focused) && face.center(model.now) != .navigation && model.config.turnPlace != .hidden && model.isLive && !model.isEditing ? model.now.announced : nil
    }

    /// Colonne remplacée par le virage. En vitesse seule, il n'y en a pas : le bandeau prend le relais.
    private var coveredSide: SlotRef.Place? {
        guard announcedTurn != nil, !model.focused, !isFree else { return nil }
        switch model.config.turnPlace {
        case .left: return .left
        case .right: return .right
        case .banner, .hidden: return nil
        }
    }

    private var bannerTurn: NextTurn? { coveredSide == nil && freeTurn == nil ? announcedTurn : nil }

    private func pill(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 18 * u, weight: .medium)).foregroundStyle(color)
            .padding(.horizontal, 14 * u).padding(.vertical, 4 * u)
            .background(look.background, in: Capsule())
            .overlay(Capsule().stroke(color, lineWidth: 1.5 * u))
    }

    private var footer: some View {
        // En Bento, alertes et trajet vont dans la bande.
        let (text, color) = isBento && !model.focused && !model.isEditing ? ("", look.text) : footerText
        return Text(text).font(.system(size: 22 * u)).monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: (isFree ? free.footerWidth : 380) * u)
            // En Duo, la ligne passe sur le panneau quand il prend tout l'écran.
            .padding(.horizontal, onPanel ? 14 * u : 0)
            .background { if onPanel { Capsule().fill(look.background).padding(.vertical, -4 * u) } }
            .position(x: (isFree ? free.footer.x : midX) * u, y: (isFree ? free.footer.y : model.focused ? 443 : isBento ? 447 : 422) * u)
    }

    private var onPanel: Bool { face.style == .duo && free.gauge == nil && free.cells.isEmpty && !footerText.0.isEmpty }

    private var footerText: (String, Color) {
        if model.isEditing { return ("Touche pour changer, glisse pour déplacer", look.text) }
        if model.isLive, let alert = state.alert { return (alert, look.warning) }
        if let alert = model.banner { return (alert.text, alert.isCritical ? look.critical : look.warning) }
        // L'annonce d'un virage prend la place du badge « Simulation » : le rappeler ici.
        if model.source == .simulation, bannerTurn != nil {
            return (model.focused ? "Simulation" : "Simulation · \(model.now.trip.summary)", look.warning)
        }
        return (model.focused || (isFree && !face.options.showsTrip) ? "" : model.now.trip.summary, look.text)
    }
}

/// Fixe et derrière les vues : l'alerte ne part pas avec celle qui glisse.
private struct BlindSpots: View {
    @Environment(\.look) private var look
    let model: DashModel
    private var u: CGFloat { look.u }

    var body: some View {
        ZStack {
            if model.config.showsBlindSpot {
                blindSpot(model.now.state.blindLeft, .leading)
                blindSpot(model.now.state.blindRight, .trailing)
            }
        }
        .frame(width: Look.size.width * u, height: Look.size.height * u)
    }

    private func blindSpot(_ on: Bool, _ edge: UnitPoint) -> some View {
        LinearGradient(colors: [look.warning.opacity(0.9), look.warning.opacity(0)],
                       startPoint: edge, endPoint: edge == .leading ? .trailing : .leading)
            .frame(width: 90 * u)
            .frame(maxWidth: .infinity, alignment: edge == .leading ? .leading : .trailing)
            .opacity(on ? 1 : 0)
            .padding(-6 * u)
            .animation(.easeOut(duration: 0.2), value: on)
            .allowsHitTesting(false)
            .accessibilityHidden(!on)
            .accessibilityLabel(edge == .leading ? "Véhicule dans l'angle mort gauche" : "Véhicule dans l'angle mort droit")
    }
}

/// Messages posés par-dessus les vues.
private struct DashboardNotices: View {
    @Environment(\.look) private var look
    let model: DashModel
    @AppStorage("hintSeen") private var hintSeen = false

    var body: some View {
        ZStack {
            if model.link.status == .pairing { PairingView(link: model.link) }
            if !hintSeen, !model.isEditing { hint }
        }
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Prise en main").font(.headline).foregroundStyle(look.text)
            Label("Appui long : personnaliser l'écran", systemImage: "hand.tap")
            Label("Toucher la vitesse : la garder seule", systemImage: "circle.circle")
            Label("Toucher un min/max : remise à zéro", systemImage: "arrow.counterclockwise")
            Label("Balayer : changer de vue", systemImage: "hand.draw")
            Label("Balayer vers le haut : toutes les vues", systemImage: "rectangle.on.rectangle")
            Button { hintSeen = true } label: { Text("Compris").foregroundStyle(.white).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
        }
        .foregroundStyle(look.muted)
        .frame(width: 330)
        .padding(22)
        .background(look.tile, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(look.line))
    }
}

/// Zone de toucher autour d'un arc.
private struct ArcBand: Shape {
    let arc: Arc
    let width: CGFloat
    func path(in rect: CGRect) -> Path { arc.path(in: rect).strokedPath(StrokeStyle(lineWidth: width)) }
}

/// En édition : contour, toucher pour choisir, glisser pour échanger.
private struct Editable<G: Gesture>: ViewModifier {
    @Environment(\.look) private var look
    let isEditing: Bool
    let isDragged: Bool
    let isTarget: Bool
    let isRefused: Bool
    let label: String
    let tap: () -> Void
    let drag: G
    /// Hors édition, remet les extrêmes à zéro ; `nil` : l'info ne réagit pas.
    let reset: (() -> Void)?
    let edit: () -> Void

    func body(content: Content) -> some View {
        if isEditing {
            content
                .overlay {
                    RoundedRectangle(cornerRadius: 14 * look.u)
                        .strokeBorder(isTarget ? look.text : look.muted,
                                      style: StrokeStyle(lineWidth: (isTarget ? 3 : 1.5) * look.u,
                                                         dash: isTarget ? [] : [5 * look.u]))
                        .padding(-4 * look.u)
                }
                .opacity(isRefused ? 0.35 : isDragged ? 0.85 : 1)
                .contentShape(Rectangle())
                .onTapGesture(perform: tap)
                .gesture(drag)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Changer \(label)")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, tap)
        } else if let reset {
            content
                .contentShape(Rectangle())
                .onTapGesture(perform: reset)
                // Cette case couvre l'appui long de l'écran : le reprendre ici.
                .onLongPressGesture(minimumDuration: 0.6, perform: edit)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Remet les valeurs à zéro")
                .accessibilityAction(.default, reset)
        } else {
            content.allowsHitTesting(false)
        }
    }
}

struct PairingView: View {
    @Environment(\.look) private var look
    let link: CommanderLink

    var body: some View {
        VStack(spacing: 12) {
            Text("Autorise cet iPhone").font(.title3.weight(.medium)).foregroundStyle(look.text)
            Text("À l'arrêt, appuie deux fois sur la molette droite du volant, puis confirme.")
                .multilineTextAlignment(.center).foregroundStyle(look.muted)
            Button("C'est fait") { link.answerPairing(true) }
                .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding(24)
        .frame(maxWidth: 380)
        .background(look.tile, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(look.line))
    }
}
