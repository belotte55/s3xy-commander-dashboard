import SwiftUI
import DashCore

enum GalleryPurpose: Identifiable {
    case apply, add
    var id: Self { self }
}

/// Choix d'un modèle en images, pour remplacer le cadran affiché ou en créer un.
struct FaceGallery: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let model: DashModel
    let purpose: GalleryPurpose

    var body: some View {
        let look = Look(dark: scheme == .dark, mode: model.config.colorMode, accent: model.config.accent)
        return NavigationStack {
            GeometryReader { geo in
                let width = (geo.size.width - 48) / 2
                ScrollView {
                    LazyVGrid(columns: [GridItem(.fixed(width), spacing: 16), GridItem(.fixed(width))], spacing: 16) {
                        ForEach(Face.models) { face in
                            Button { choose(face) } label: { card(face, width, look) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(face.name)
                                .accessibilityHint(note(face)?.text ?? "")
                                .accessibilityAddTraits(isCurrent(face) ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(look.background)
            .navigationTitle(purpose == .apply ? "Modèle pour « \(model.face.name) »" : "Nouveau cadran")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
        }
        .environment(\.look, look)
    }

    private func isCurrent(_ face: Face) -> Bool { purpose == .apply && model.face.hasSameContent(as: face) }

    private func card(_ face: Face, _ width: CGFloat, _ look: Look) -> some View {
        VStack(spacing: 0) {
            FacePreview(face: face, config: model.config, width: width - 4)
            HStack {
                Text(face.name).font(.subheadline.weight(.medium)).foregroundStyle(look.text)
                Spacer()
                if isCurrent(face) {
                    Label("Actuel", systemImage: "checkmark").foregroundStyle(look.text)
                } else if let note = note(face) {
                    Text(note.text).foregroundStyle(note.warns ? look.warning : look.muted)
                }
            }
            .font(.footnote)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(look.tile)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isCurrent(face) ? look.text : look.line, lineWidth: isCurrent(face) ? 2 : 1)
        }
        .contentShape(Rectangle())
    }

    private func note(_ face: Face) -> (text: String, warns: Bool)? {
        guard face.center != .speed else { return nil }
        if face.center == .navigation { return ("Vitesse seule sans virage à venir", false) }
        return model.config.keepsSpeed ? ("Vitesse au centre en roulant", false) : ("Sans vitesse : à l'arrêt seulement", true)
    }

    private func choose(_ face: Face) {
        switch purpose {
        case .apply: model.edit { $0.apply(face) }
        case .add: model.addFace(face)
        }
        dismiss()
    }
}
