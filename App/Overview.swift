import SwiftUI
import DashCore

/// Toutes les vues en vignettes, sur une ligne qui défile. S'ouvre en balayant vers le haut.
///
/// Ne lit aucune donnée en direct : les vignettes montrent des valeurs d'exemple et ne se redessinent pas en continu.
struct OverviewView: View {
    @Environment(\.look) private var look
    let model: DashModel
    let openGallery: () -> Void

    enum Item: Hashable { case page(Page), add }

    @State private var centered: Item?
    /// Vignette soulevée par un appui long.
    @State private var dragged: UUID?
    @State private var dragOffset: CGFloat = 0
    /// Un déplacement au doigt ne compte que pour une annulation.
    @State private var hasMoved = false
    @State private var dropDate = Date.distantPast
    @State private var shifting: Task<Void, Never>?
    /// Pendant l'ouverture, seules les vignettes visibles sont dessinées : le zoom reste fluide.
    @State private var drawsAll = false
    @State private var renaming = false
    @State private var name = ""

    static let cardWidth: CGFloat = 440
    static var cardScale: CGFloat { cardWidth / Look.size.width }
    static let cardY: CGFloat = 208
    private static let rowHeight: CGFloat = 256
    /// Milieu des vignettes, sans leur nom.
    static var previewY: CGFloat { cardY - rowHeight / 2 + cardScale * Look.size.height / 2 }

    private var u: CGFloat { look.u }
    private var faces: [Face] { model.config.faces }
    private var canEdit: Bool { !model.isMoving }
    private var page: Page? { if case .page(let page) = centered { return page } else { return nil } }
    private var index: Int? { faces.firstIndex { .page(.face($0.id)) == centered } }

    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle())
                .onTapGesture { model.closeOverview() }
                .accessibilityHidden(true)
            cards.position(x: 500 * u, y: Self.cardY * u)
            header
            actions.position(x: 500 * u, y: 402 * u)
        }
        .frame(width: Look.size.width * u, height: Look.size.height * u)
        .buttonStyle(.plain)
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { value in
            let t = value.translation
            if !justDropped, t.height > 60, t.height > 1.5 * abs(t.width) { model.closeOverview() }
        })
        .onChange(of: model.page) { _, new in
            // Vue ajoutée, ou supprimée : la ligne suit.
            withAnimation(.snappy) { centered = .page(new) }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            drawsAll = true
        }
        .accessibilityAction(.escape) { model.closeOverview() }
        .alert("Renommer la vue", isPresented: $renaming) {
            TextField("Nom", text: $name)
            Button("Annuler", role: .cancel) {}
            Button("OK") { if let page { model.rename(page, name) } }
        }
    }

    // MARK: - Haut

    private var header: some View {
        HStack(spacing: 10 * u) {
            Button { model.config.loopsPages.toggle() } label: {
                pill("Boucle", model.config.loopsPages ? "repeat" : "arrow.right.to.line", isOn: model.config.loopsPages)
            }
            .accessibilityAddTraits(model.config.loopsPages ? .isSelected : [])
            if model.canUndo, canEdit {
                Button(action: undo) { pill("Annuler", "arrow.uturn.backward") }
            }
            Spacer()
            if !canEdit { LiveSpeed(model: model) }
            Button { model.closeOverview() } label: { pill("OK", nil, isOn: true) }
        }
        .padding(.horizontal, 68 * u)
        .position(x: 500 * u, y: 40 * u)
    }

    private func pill(_ title: String, _ symbol: String?, isOn: Bool = false) -> some View {
        HStack(spacing: 8 * u) {
            if let symbol { Image(systemName: symbol) }
            Text(title)
        }
        .font(.system(size: 19 * u, weight: .medium))
        .foregroundStyle(isOn ? look.background : look.text)
        .padding(.horizontal, 18 * u).frame(height: 44 * u)
        .background(isOn ? look.text : look.tile, in: Capsule())
        .contentShape(Capsule())
    }

    // MARK: - Vignettes

    private var cards: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 26 * u) {
                ForEach(faces) { face in
                    faceCard(face).id(Item.page(.face(face.id))).zIndex(dragged == face.id ? 1 : 0)
                }
                if canEdit { addCard.id(Item.add).zIndex(-1) }
                automatic(.parked, "Stationnement", "parkingsign", model.config.autoParked)
                automatic(.charging, "Charge", "bolt.car", model.config.autoCharging)
            }
            .scrollTargetLayout()
            .frame(height: Self.rowHeight * u, alignment: .top)
        }
        .contentMargins(.horizontal, (Look.size.width - Self.cardWidth) / 2 * u, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centered, anchor: .center)
        .scrollIndicators(.hidden)
        .frame(width: Look.size.width * u, height: Self.rowHeight * u)
        .scrollDisabled(dragged != nil)
        // Une valeur donnée dès le départ ne ferait pas défiler la ligne : seul un changement compte.
        .onAppear { withTransaction(\.disablesAnimations, true) { centered = .page(model.page) } }
        .sensoryFeedback(.impact, trigger: dragged) { _, new in new != nil }
        .sensoryFeedback(.selection, trigger: faces.map(\.id))
    }

    private func faceCard(_ face: Face) -> some View {
        let page = Page.face(face.id)
        let isDragged = dragged == face.id
        return Button {
            if !justDropped { if face.isEnabled { model.open(page) } else { centre(page) } }
        } label: { card(page, face, face.isEnabled ? nil : "Désactivée", isOff: !face.isEnabled) }
            .accessibilityLabel(face.name)
            .accessibilityAddTraits(page == model.page ? .isSelected : [])
            .accessibilityValue(face.isEnabled ? "" : "désactivée")
            .accessibilityHint(face.isEnabled ? "Afficher cette vue" : "")
            .scaleEffect(isDragged ? 0.8 : 1)
            .shadow(color: .black.opacity(isDragged ? 0.6 : 0), radius: 20 * u)
            .offset(x: isDragged ? dragOffset : 0)
            .modifier(HoldAndDrag(isEnabled: canEdit && faces.count > 1, moved: { drag(face.id, by: $0) }, ended: drop))
    }

    /// Un appui long soulève la vignette, qui suit le doigt. La ligne avance d'une place à la fois sous elle,
    /// tant que le doigt reste d'un côté.
    private func drag(_ id: UUID, by offset: CGFloat) {
        if dragged == nil {
            hasMoved = false
            withAnimation(.snappy) { dragged = id; centered = .page(.face(id)) }
        }
        dragOffset = offset
        if shifting == nil, side != 0 { startShifting() }
    }

    /// Côté vers lequel la vignette est tirée : −1, 0 ou 1.
    private var side: Int { abs(dragOffset) < 150 * u ? 0 : dragOffset < 0 ? -1 : 1 }

    private func startShifting() {
        shifting = Task {
            while !Task.isCancelled, side != 0, let id = dragged, let from = faces.firstIndex(where: { $0.id == id }) {
                if faces.indices.contains(from + side) {
                    withAnimation(.snappy) {
                        model.moveFace(id, to: from + side, joinsLast: hasMoved)
                        centered = .page(.face(id))
                    }
                    hasMoved = true
                }
                try? await Task.sleep(for: .milliseconds(650))
            }
            if !Task.isCancelled { shifting = nil }
        }
    }

    private func drop() {
        shifting?.cancel(); shifting = nil
        guard dragged != nil else { return }
        dropDate = Date()
        withAnimation(.snappy) { dragged = nil; dragOffset = 0 }
    }

    /// Lever le doigt après un déplacement n'est pas un toucher.
    private var justDropped: Bool { dragged != nil || Date().timeIntervalSince(dropDate) < 0.3 }

    /// Écrans choisis par l'app : on les règle ici, mais ils n'ont pas de place à eux dans la ligne.
    private func automatic(_ page: Page, _ title: String, _ symbol: String, _ isOn: Bool) -> some View {
        Button { if model.pages.contains(page) { model.open(page) } else { centre(page) } } label: {
            card(page, model.config[page], isOn ? "Automatique" : "Désactivé", symbol, isOff: !isOn)
        }
        .accessibilityLabel("\(title), écran automatique")
        .accessibilityValue(isOn ? "activé" : "désactivé")
        .id(Item.page(page))
    }

    private func centre(_ page: Page) { withAnimation(.snappy) { centered = .page(page) } }

    private func card(_ page: Page, _ face: Face, _ note: String?, _ symbol: String? = nil, isOff: Bool = false) -> some View {
        let isCentered = centered == .page(page), shape = RoundedRectangle(cornerRadius: 26 * u, style: .continuous)
        return VStack(spacing: 10 * u) {
            Group {
                if drawsAll || isNear(page) {
                    FacePreview(face: face, config: model.config, width: Self.cardWidth * u)
                } else {
                    look.background.frame(width: Self.cardWidth * u, height: Look.size.height * Self.cardScale * u)
                }
            }
                .saturation(isOff ? 0 : 1).opacity(isOff ? 0.35 : 1)
                .clipShape(shape)
                .overlay { shape.strokeBorder(isCentered ? look.text : look.line, lineWidth: (isCentered ? 3 : 1.5) * u) }
            HStack(spacing: 7 * u) {
                if let symbol { Image(systemName: symbol) }
                Text(face.name).foregroundStyle(look.text)
                if let note { Text(note) }
            }
            .font(.system(size: 19 * u, weight: .medium)).foregroundStyle(look.muted).lineLimit(1)
        }
        .modifier(Side(isCentered: isCentered))
        .contentShape(Rectangle())
    }

    /// La vue affichée ou l'une de ses voisines.
    private func isNear(_ page: Page) -> Bool {
        let all = faces.map { Page.face($0.id) } + [.parked, .charging]
        guard let a = all.firstIndex(of: page), let b = all.firstIndex(of: model.page) else { return true }
        return abs(a - b) <= 1
    }

    private var addCard: some View {
        let shape = RoundedRectangle(cornerRadius: 26 * u, style: .continuous)
        return Button(action: openGallery) {
            VStack(spacing: 10 * u) {
                Image(systemName: "plus").font(.system(size: 54 * u, weight: .light)).foregroundStyle(look.text)
                    .frame(width: Self.cardWidth * u, height: Look.size.height * Self.cardScale * u)
                    .background(look.tile, in: shape)
                Text("Nouvelle vue").font(.system(size: 19 * u, weight: .medium)).foregroundStyle(look.text)
            }
            .modifier(Side(isCentered: centered == .add))
            .contentShape(Rectangle())
        }
    }

    private struct Side: ViewModifier {
        let isCentered: Bool
        func body(content: Content) -> some View {
            content.scaleEffect(isCentered ? 1 : 0.9).opacity(isCentered ? 1 : 0.6)
                .animation(.easeOut(duration: 0.2), value: isCentered)
        }
    }

    // MARK: - Actions sur la vue du milieu

    @ViewBuilder private var actions: some View {
        if !canEdit {
            Text("Modifications possibles à l'arrêt").font(.system(size: 19 * u)).foregroundStyle(look.muted)
        } else if let i = index, let page {
            HStack(spacing: 8 * u) {
                action("Déplacer à gauche", "arrow.left", isEnabled: i > 0) { shift(i, -1) }
                action("Modifier", "slider.horizontal.3", title: "Modifier") { model.editFromOverview(page) }
                let isOn = faces[i].isEnabled
                action(isOn ? "Désactiver" : "Activer", isOn ? "eye.slash" : "eye", title: isOn ? "Désactiver" : "Activer",
                       isEnabled: !isOn || model.config.canDisable(page)) {
                    withAnimation(.snappy) { model.setEnabled(!isOn, page) }
                }
                action("Renommer", "pencil") { name = faces[i].name; renaming = true }
                action("Dupliquer", "plus.square.on.square") { withAnimation(.snappy) { model.duplicate(page) } }
                action("Supprimer", "trash", isEnabled: faces.count > 1) { delete(i) }
                action("Déplacer à droite", "arrow.right", isEnabled: i < faces.count - 1) { shift(i, 1) }
            }
        } else if let page {
            let isOn = page == .parked ? model.config.autoParked : model.config.autoCharging
            HStack(spacing: 8 * u) {
                action("Modifier", "slider.horizontal.3", title: "Modifier") { model.editFromOverview(page) }
                action(isOn ? "Désactiver" : "Activer", isOn ? "eye.slash" : "eye", title: isOn ? "Désactiver" : "Activer") {
                    if page == .parked { model.config.autoParked.toggle() } else { model.config.autoCharging.toggle() }
                }
            }
        }
    }

    private func action(_ label: String, _ symbol: String, title: String? = nil, isEnabled: Bool = true, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 8 * u) {
                Image(systemName: symbol)
                if let title { Text(title) }
            }
            .font(.system(size: 20 * u, weight: .medium)).foregroundStyle(look.text)
            .padding(.horizontal, title == nil ? 0 : 20 * u)
            .frame(minWidth: 64 * u, minHeight: 50 * u)
            .background(look.tile, in: Capsule())
            .contentShape(Capsule())
        }
        .opacity(isEnabled ? 1 : 0.35)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private func shift(_ i: Int, _ step: Int) {
        let id = faces[i].id
        withAnimation(.snappy) { model.moveFace(id, to: i + step); centered = .page(.face(id)) }
    }

    private func undo() {
        withAnimation(.snappy) { model.undo() }
        let target = page.flatMap { model.config.contains($0) ? $0 : nil } ?? model.page
        // Repasser par `nil` : la même valeur ne ferait pas défiler la ligne.
        centered = nil
        Task { withAnimation(.snappy) { centered = .page(target) } }
    }

    private func delete(_ i: Int) {
        // La voisine prend sa place au milieu.
        let next = faces[i + 1 < faces.count ? i + 1 : i - 1].id
        withAnimation(.snappy) { model.delete(.face(faces[i].id), next: .face(next)); centered = .page(.face(next)) }
    }
}

/// En roulant, la vitesse reste visible au-dessus des vignettes.
private struct LiveSpeed: View {
    @Environment(\.look) private var look
    let model: DashModel

    var body: some View {
        Text("\(model.now.state.speed.map { Reading.number($0) } ?? Reading.missing) km/h")
            .font(.system(size: 34 * look.u, weight: .medium)).monospacedDigit()
            .foregroundStyle(look.color(model.now.speedLevel(model.config)) ?? look.text)
            .padding(.trailing, 14 * look.u)
    }
}

/// Appui long puis déplacement. Le geste vient d'UIKit : celui de SwiftUI bloque le défilement de la ligne.
/// Sous iOS 17, qui ne permet pas de l'employer ici, il reste les flèches.
private struct HoldAndDrag: ViewModifier {
    let isEnabled: Bool
    let moved: (CGFloat) -> Void
    let ended: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.gesture(HoldGesture(isEnabled: isEnabled, moved: moved, ended: ended))
        } else {
            content
        }
    }
}

@available(iOS 18, *)
private struct HoldGesture: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let moved: (CGFloat) -> Void
    let ended: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start: CGFloat = 0
        /// Sans cela, le toucher de la vignette empêche l'appui long.
        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.4
        hold.isEnabled = isEnabled
        hold.delegate = context.coordinator
        return hold
    }

    func updateUIGestureRecognizer(_ hold: UILongPressGestureRecognizer, context: Context) {
        if hold.isEnabled != isEnabled { hold.isEnabled = isEnabled }
    }

    func handleUIGestureRecognizerAction(_ hold: UILongPressGestureRecognizer, context: Context) {
        // Dans la fenêtre : la vignette bouge, pas le repère.
        let x = context.converter.location(in: .global).x
        switch hold.state {
        case .began: context.coordinator.start = x; moved(0)
        case .changed: moved(x - context.coordinator.start)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}
