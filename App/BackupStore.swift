import Foundation
import DashCore

/// Sauvegarde dans un dossier choisi par l'utilisateur, par exemple dans iCloud Drive.
@MainActor @Observable
final class BackupStore {
    enum Status: Equatable {
        case off, ready
        /// Le dossier contient déjà une sauvegarde : ne rien écraser avant la réponse.
        case undecided
        case failed(String)
    }

    private(set) var status = Status.off
    private(set) var folderName: String?
    private(set) var lastDate: Date?
    private(set) var found: Backup?
    var isAutomatic: Bool { didSet { UserDefaults.standard.set(isAutomatic, forKey: "backupAuto") } }
    var includesLog: Bool { didSet { UserDefaults.standard.set(includesLog, forKey: "backupLog") } }

    @ObservationIgnored private var pending: Task<Void, Never>?
    private static let file = "Tableau de bord.json", previous = "Tableau de bord (précédente).json"

    init() {
        let d = UserDefaults.standard
        isAutomatic = d.object(forKey: "backupAuto") as? Bool ?? true
        includesLog = d.object(forKey: "backupLog") as? Bool ?? true
        lastDate = d.object(forKey: "backupDate") as? Date
        if let url = folder() {
            folderName = url.lastPathComponent
            status = d.bool(forKey: "backupUndecided") ? .undecided : .ready
        }
    }

    private func folder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: "backupFolder") else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
        if stale { remember(url) }
        return url
    }

    private func remember(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        UserDefaults.standard.set(try? url.bookmarkData(), forKey: "backupFolder")
    }

    private func set(_ new: Status) {
        status = new
        UserDefaults.standard.set(new == .undecided, forKey: "backupUndecided")
    }

    /// Retient le dossier. S'il contient déjà une sauvegarde, attend une décision.
    func choose(_ url: URL) async {
        remember(url)
        guard folder() != nil else { status = .failed("Dossier inaccessible"); return }
        folderName = url.lastPathComponent
        found = nil
        await look()
    }

    func look() async {
        guard let url = folder() else { return }
        let result = await Task.detached { Self.read(url) }.value
        switch result {
        case .success(nil): set(.ready)
        case .success(let backup?): found = backup; set(.undecided)
        case .failure: set(.undecided)
        }
    }

    /// La sauvegarde trouvée a été restaurée, ou l'utilisateur accepte de la remplacer.
    func decide() { found = nil; set(.ready) }

    func forget() {
        pending?.cancel()
        UserDefaults.standard.removeObject(forKey: "backupFolder")
        folderName = nil; found = nil
        set(.off)
    }

    /// Regroupe les changements rapprochés en une seule écriture.
    func schedule(_ make: @escaping @MainActor () -> Backup) {
        guard isAutomatic, status != .off, status != .undecided else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { await self?.save(make()) }
        }
    }

    func save(_ backup: Backup) async {
        guard status != .undecided, let url = folder() else { return }
        pending = nil
        var backup = backup
        if !includesLog { backup.log = nil }
        let content = backup
        do {
            try await Task.detached { try Self.write(content, to: url) }.value
            lastDate = backup.date
            UserDefaults.standard.set(backup.date, forKey: "backupDate")
            set(.ready)
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    // MARK: - Fichiers

    nonisolated private static func read(_ folder: URL) -> Result<Backup?, Error> {
        Result {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            // Pas encore téléchargé, un fichier iCloud s'appelle « .nom.icloud ».
            guard names.contains(where: { $0 == file || $0 == ".\(file).icloud" }) else { return nil }
            return try load(folder.appendingPathComponent(file))
        }
    }

    nonisolated static func load(_ url: URL) throws -> Backup {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var problem: NSError?, result: Result<Backup, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, error: &problem) { url in
            result = Result { try Backup(data: Data(contentsOf: url)) }
        }
        if let problem { throw problem }
        return try result!.get()
    }

    nonisolated private static func write(_ backup: Backup, to folder: URL) throws {
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let data = try backup.data(), target = folder.appendingPathComponent(file)
        var problem: NSError?, failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &problem) { url in
            do {
                // La dernière version d'un autre jour est gardée à côté.
                if let old = try? Data(contentsOf: url) {
                    let date = (try? Backup(data: old))?.date
                    if date.map({ !Calendar.current.isDateInToday($0) }) ?? true {
                        try old.write(to: folder.appendingPathComponent(previous), options: .atomic)
                    }
                }
                try data.write(to: url, options: .atomic)
            } catch { failure = error }
        }
        if let error = problem ?? failure { throw error }
    }
}

/// Historique de la vraie voiture, gardé sur l'iPhone.
enum LogStore {
    private static var url: URL {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("historique.json")
    }

    static func load() -> Logbook {
        guard let data = try? Data(contentsOf: url) else { return Logbook() }
        if let log = try? JSONDecoder().decode(Logbook.self, from: data) { return log }
        // Illisible : mis de côté plutôt qu'écrasé.
        try? data.write(to: url.deletingPathExtension().appendingPathExtension("illisible.json"))
        return Logbook()
    }

    static func save(_ log: Logbook) {
        try? JSONEncoder().encode(log).write(to: url, options: .atomic)
    }
}
