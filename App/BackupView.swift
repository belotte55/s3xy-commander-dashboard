import SwiftUI
import UniformTypeIdentifiers
import DashCore

struct BackupView: View {
    @Bindable var model: DashModel
    @State private var picksFolder = false
    @State private var picksFile = false
    @State private var file: URL?
    @State private var toRestore: Backup?
    @State private var problem: String?

    private var store: BackupStore { model.backup }

    var body: some View {
        @Bindable var store = model.backup
        Form {
            Section {
                if let name = store.folderName {
                    LabeledContent("Dossier", value: name)
                    LabeledContent("État", value: state)
                    if store.status == .undecided {
                        if let found = store.found {
                            Button("Restaurer la sauvegarde du \(found.date.formatted(date: .abbreviated, time: .shortened))") { toRestore = found }
                        } else {
                            Button("Relire la sauvegarde") { Task { await store.look() } }
                        }
                        Button("La remplacer par les réglages actuels", role: .destructive) {
                            store.decide(); Task { await store.save(model.makeBackup()) }
                        }
                    } else {
                        Button("Sauvegarder maintenant") { Task { await store.save(model.makeBackup()) } }
                    }
                    Toggle("Automatique", isOn: $store.isAutomatic)
                    Button("Ne plus utiliser ce dossier") { store.forget() }
                }
                Button(store.folderName == nil ? "Choisir un dossier…" : "Changer de dossier…") { picksFolder = true }
                    .fileImporter(isPresented: $picksFolder, allowedContentTypes: [.folder]) { result in
                        if case .success(let url) = result {
                            Task {
                                await store.choose(url)
                                if store.status == .ready { await store.save(model.makeBackup()) }
                            }
                        }
                    }
                Toggle("Inclure l'historique", isOn: $store.includesLog)
            } header: { Text("Dossier de sauvegarde") } footer: {
                Text("Choisis un dossier dans iCloud Drive pour retrouver tes cadrans, réglages, alertes et historique après une réinstallation. La tare d'inclinaison n'est pas incluse.")
            }
            Section {
                if let file { ShareLink("Envoyer une copie", item: file) }
                Button("Restaurer depuis un fichier…") { picksFile = true }
                    .fileImporter(isPresented: $picksFile, allowedContentTypes: [.json]) { result in
                        guard case .success(let url) = result else { return }
                        do { toRestore = try BackupStore.load(url) } catch { problem = "Ce fichier n'est pas une sauvegarde lisible." }
                    }
                if model.canUndoRestore { Button("Revenir aux réglages d'avant la restauration") { model.undoRestore() } }
            } header: { Text("Fichier") }
        }
        .navigationTitle("Sauvegarde")
        .navigationBarTitleDisplayMode(.inline)
        .task { file = copy() }
        .alert("Restaurer cette sauvegarde ?", isPresented: Binding(get: { toRestore != nil }, set: { if !$0 { toRestore = nil } }), presenting: toRestore) { backup in
            Button("Annuler", role: .cancel) {}
            Button("Restaurer") { model.restore(backup) }
        } message: { backup in
            Text("Tes cadrans et réglages seront remplacés par ceux du \(backup.date.formatted(date: .abbreviated, time: .shortened)) (\(backup.config.faces.count) cadrans). L'historique est complété, jamais effacé.")
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} }
    }

    private var state: String {
        switch store.status {
        case .off: return "Aucun dossier"
        case .ready: return store.lastDate.map { "Sauvegardé \($0.formatted(.relative(presentation: .named)))" } ?? "Prêt"
        case .undecided: return store.found == nil ? "Sauvegarde illisible" : "Sauvegarde trouvée"
        case .failed(let reason): return "Échec : \(reason)"
        }
    }

    private func copy() -> URL? {
        let url = URL.temporaryDirectory.appendingPathComponent("Tableau de bord.json")
        guard let data = try? model.makeBackup().data(), (try? data.write(to: url)) != nil else { return nil }
        return url
    }
}
