import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import DashCore

/// Images du thème Perso, dans la page Thème.
struct PictureSection: View {
    @Bindable var model: DashModel
    @State private var picked: [PhotosPickerItem] = []
    @State private var picksFiles = false
    @State private var isAdding = false
    @State private var problem: String?

    private var pictures: [ThemePicture] { model.config.theme.pictures }
    private var room: Int { max(0, ThemeOptions.maxPictures - pictures.count) }

    var body: some View {
        Section {
            ForEach(pictures) { picture in
                NavigationLink { PictureDetail(model: model, id: picture.id) } label: {
                    HStack(spacing: 14) {
                        PictureThumb(image: model.pictures.images[picture.id])
                        Text(picture.name)
                        Spacer()
                        if model.pictures.images[picture.id] == nil { Text("Image absente").foregroundStyle(.secondary) }
                        else if !picture.isOn { Text("Masquée").foregroundStyle(.secondary) }
                    }
                }
            }
            .onDelete { offsets in offsets.map { pictures[$0].id }.forEach(model.removePicture) }
            if room > 0 {
                PhotosPicker(selection: $picked, maxSelectionCount: room, matching: .images, preferredItemEncoding: .current) {
                    Label("Choisir dans Photos", systemImage: "photo.on.rectangle")
                }
                .disabled(isAdding)
                Button("Choisir dans Fichiers", systemImage: "folder") { picksFiles = true }.disabled(isAdding)
            }
            if isAdding { HStack { ProgressView(); Text("Ajout…").foregroundStyle(.secondary) } }
        } header: { Text("Tes images") } footer: {
            Text("Choisis des PNG à fond transparent : une photo ordinaire apparaît avec son fond. Jusqu'à \(ThemeOptions.maxPictures) images. L'app en garde une copie sur cet iPhone et ne l'envoie nulle part. Elles ne sont pas dans la sauvegarde de l'app.")
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            add(items.map { item in ("", { try await item.loadTransferable(type: Data.self) }) })
        }
        .fileImporter(isPresented: $picksFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): add(urls.map { url in (url.deletingPathExtension().lastPathComponent, { try await Self.read(url) }) })
            case .failure(let error): problem = error.localizedDescription
            }
        }
        .alert("Image non ajoutée", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
    }

    nonisolated private static func read(_ url: URL) async throws -> Data? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    private func add(_ sources: [(name: String, load: () async throws -> Data?)]) {
        isAdding = true
        Task {
            defer { isAdding = false }
            for source in sources.prefix(room) {
                do {
                    guard let data = try await source.load() else { throw PictureStore.Failure(text: "Image introuvable.") }
                    try await model.addPicture(data, name: source.name)
                } catch { problem = (error as? PictureStore.Failure)?.text ?? error.localizedDescription }
            }
        }
    }
}

private struct PictureThumb: View {
    let image: CGImage?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() } else { Image(systemName: "photo").foregroundStyle(.secondary) }
        }
        .frame(width: size, height: size)
    }
}

private struct PictureDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var model: DashModel
    let id: UUID
    @State private var asks = false

    /// Une image qui vient d'être supprimée peut encore être lue une fois.
    private var picture: Binding<ThemePicture> {
        Binding(get: { model.config.theme.pictures.first { $0.id == id } ?? ThemePicture(id: id, name: "") },
                set: { new in if let i = model.config.theme.pictures.firstIndex(where: { $0.id == id }) { model.config.theme.pictures[i] = new } })
    }

    var body: some View {
        Form {
            Section {
                PictureThumb(image: model.pictures.images[id], size: 120).frame(maxWidth: .infinity)
                TextField("Nom", text: picture.name)
                Toggle("Montrer cette image", isOn: picture.isOn)
            }
            Section {
                Picker("Taille", selection: picture.size) {
                    ForEach(Bento.Step.allCases) { Text(Bento.Step.title(["Petite", "Moyenne", "Grande"])($0)).tag($0) }
                }
                Picker("Petite animation", selection: picture.gesture) { ForEach(ThemePicture.Gesture.allCases) { Text($0.title).tag($0) } }
                Toggle("Retourner comme dans un miroir", isOn: picture.isMirrored)
            }
            Section {
                Button("Supprimer cette image", role: .destructive) { asks = true }
                    .confirmationDialog("Supprimer cette image de l'app ?", isPresented: $asks, titleVisibility: .visible) {
                        Button("Supprimer", role: .destructive) { dismiss(); model.removePicture(id) }
                    } message: { Text("L'original reste dans Photos ou Fichiers.") }
            }
        }
        .navigationTitle(picture.wrappedValue.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
