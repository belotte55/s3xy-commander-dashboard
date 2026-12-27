import SwiftUI
import DashCore

/// Vues alignées côte à côte, comme les cadrans de l'Apple Watch : celle qui arrive pousse l'autre.
///
/// La vue suit le doigt. Au lâcher, le modèle change de page tout de suite et le décalage est corrigé d'autant :
/// rien ne saute, et l'animation ne fait que ramener la nouvelle page au centre.
struct PageDeck<Content: View>: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let model: DashModel
    @ViewBuilder let content: (Page, _ isCurrent: Bool) -> Content

    /// L'autre page visible, et de quel côté : 1 à droite, −1 à gauche.
    @State private var neighbour: (page: Page, side: CGFloat)?
    @State private var offset: CGFloat = 0
    /// Page choisie par balayage : son déplacement est déjà en cours.
    @State private var swiped: Page?
    @State private var isHorizontal: Bool?
    @State private var slide = 0
    @GestureState private var isDragging = false

    /// Espace noir entre deux pages, sur la grille de 1000.
    private static var gap: CGFloat { 40 }
    private var step: CGFloat { (Look.size.width + Self.gap) * look.u }
    private var slides: Bool { model.config.transition == .slide && !reducesMotion }

    private var visible: [Page] {
        guard let other = neighbour?.page, other != model.page else { return [model.page] }
        return [model.page, other]
    }

    var body: some View {
        ZStack {
            ForEach(visible, id: \.self) { page in
                let isCurrent = page == model.page
                content(page, isCurrent)
                    .clipShape(PageBounds(margin: Self.gap / 2 * look.u))
                    .offset(x: isCurrent ? offset : offset + (neighbour?.side ?? 0) * step)
                    .allowsHitTesting(isCurrent)
                    .accessibilityHidden(!isCurrent)
                    .transition(slides ? .identity : .opacity)
            }
        }
        .animation(slides || model.config.transition == .none || model.showsOverview ? nil : .easeInOut(duration: 0.25), value: model.page)
        .simultaneousGesture(swipe, including: model.isEditing ? .subviews : .all)
        .onChange(of: model.page) { old, new in
            if swiped == new { swiped = nil } else { push(from: old, to: new) }
        }
        .onChange(of: isDragging) { _, dragging in
            // Geste interrompu par le système : la page revient à sa place.
            if !dragging { isHorizontal = nil; if swiped == nil, offset != 0 { settle() } }
        }
    }

    // MARK: - Geste

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($isDragging) { _, state, _ in state = true }
            .onChanged { value in
                if isHorizontal == nil { isHorizontal = abs(value.translation.width) > abs(value.translation.height) }
                guard isHorizontal == true, slides, !model.focused, !model.isEditing else { return }
                let x = value.translation.width, side: CGFloat = x < 0 ? 1 : -1
                slide += 1
                if let page = model.neighbour(Int(side)) {
                    neighbour = (page, side)
                    offset = min(step, max(-step, x))
                } else {
                    // Une seule vue, ou le bout de la liste : elle résiste.
                    neighbour = nil
                    offset = x / 5
                }
            }
            .onEnded { value in
                let up = -value.translation.height
                if isHorizontal == false, !model.isEditing, up > 50, up > 1.5 * abs(value.translation.width) {
                    model.openOverview()
                    return
                }
                guard isHorizontal == true, !model.focused, !model.isEditing else { return }
                let x = value.translation.width, end = value.predictedEndTranslation.width
                let side: CGFloat = x < 0 ? 1 : -1
                // Un tiers de l'écran, ou un geste vif dans le même sens.
                let goes = abs(x) > step / 3 || (abs(end) > step / 2 && end * x > 0)
                guard goes, let target = model.neighbour(Int(side)) else { settle(); return }
                guard slides else { model.turnPage(Int(side)); return }
                let old = model.page
                swiped = target
                model.turnPage(Int(side))
                neighbour = (old, -side)
                offset = min(step, max(-step, x)) + side * step
                settle()
            }
    }

    /// Changement venu d'ailleurs : écran automatique, menu d'édition, accessibilité.
    private func push(from old: Page, to new: Page) {
        let skips = model.skipsSlide || model.showsOverview
        model.skipsSlide = false
        guard slides, !skips, model.config.contains(old) else { neighbour = nil; offset = 0; return }
        let side: CGFloat = rank(new) > rank(old) ? 1 : -1
        neighbour = (old, -side)
        offset = side * step
        settle()
    }

    /// Les écrans automatiques sont à gauche des cadrans.
    private func rank(_ page: Page) -> Int {
        switch page {
        case .parked: return -2
        case .charging: return -1
        case .face(let id): return model.config.faces.firstIndex { $0.id == id } ?? 0
        }
    }

    private func settle() {
        slide += 1
        let current = slide
        withAnimation(.spring(duration: 0.38, bounce: 0)) { offset = 0 } completion: {
            if current == slide { neighbour = nil }
        }
    }
}

/// Limite chaque page à sa place, pour que ses débords ne passent pas sur la voisine.
private struct PageBounds: Shape {
    let margin: CGFloat
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -margin, dy: -200)) }
}
