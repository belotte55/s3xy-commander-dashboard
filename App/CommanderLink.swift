import Foundation
import S3XYCommander

/// Liaison en lecture seule avec le Commander : recherche, connexion, reconnexion.
@MainActor @Observable
final class CommanderLink: PairingAuthorizationHandler {
    enum Status: Equatable {
        case idle, searching, connecting(String), pairing, streaming
        case retrying(String)
        case unauthorized
    }

    private(set) var status = Status.idle
    /// Gardé d'un lancement à l'autre : on le lit souvent après avoir quitté la voiture.
    private(set) var log = UserDefaults.standard.stringArray(forKey: "linkLog") ?? []
    @ObservationIgnored var onData: ((VehicleData) -> Void)?

    @ObservationIgnored private var client: S3XYCommanderClient?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var pairingAnswer: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var stepStart = Date()

    private static let stepTimeout: TimeInterval = 20
    private static let knownKey = "knownCommander"

    private var knownID: UUID? {
        get { UserDefaults.standard.string(forKey: Self.knownKey).flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: Self.knownKey) }
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { await run() }
    }

    func stop() {
        guard loop != nil else { return }
        loop?.cancel()
        loop = nil
        answerPairing(false)
        client?.disconnect()
        client = nil
        status = .idle
        note("Liaison arrêtée")
    }

    // MARK: - Boucle de connexion

    private func run() async {
        var failures = 0
        while !Task.isCancelled {
            var streamed = false
            do {
                try await session { streamed = true }
            } catch {
                if Task.isCancelled { return }
                if case CommanderError.bluetoothUnauthorized = error {
                    status = .unauthorized
                    note("Bluetooth refusé")
                    loop = nil
                    return
                }
                let message = Self.message(error)
                if status != .retrying(message) { note("\(message) [\(error)]") }
                status = .retrying(message)
            }
            if Task.isCancelled { return }
            failures = streamed ? 0 : failures + 1
            try? await Task.sleep(for: .seconds([1, 2, 5, 10][min(failures, 3)]))
        }
    }

    /// Une connexion complète, jusqu'à sa perte.
    private func session(onStreaming: () -> Void) async throws {
        // Un client neuf à chaque essai : rien ne reste d'un essai bloqué.
        let client = S3XYCommanderClient()
        self.client = client
        if case .retrying = status {} else { status = .searching }

        let found = try await client.scan(timeout: 6, preferred: knownID)
        try Task.checkCancellation()
        guard let commander = found.first(where: { $0.id == knownID })
                ?? found.max(by: { $0.rssi < $1.rssi }) else { throw LinkError.notFound }

        let observer = Task { [weak self] in
            for await obs in client.vehicleData {
                guard let self, self.client === client else { return }
                if obs.phase == .disconnected { return }
                self.receive(obs)
            }
        }
        let watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, self.client === client else { return }
                if case .connecting = self.status, Date().timeIntervalSince(self.stepStart) > Self.stepTimeout {
                    client.disconnect()
                }
            }
        }
        defer { watchdog.cancel(); observer.cancel() }

        step("Connexion…")
        do {
            try await client.connect(to: commander, pairingAuthorizationHandler: self)
            try await client.subscribeAll()
        } catch {
            client.disconnect()
            throw error
        }
        try Task.checkCancellation()
        knownID = commander.id
        status = .streaming
        note("Connecté")
        onStreaming()
        await observer.value
        try Task.checkCancellation()
        throw LinkError.lost
    }

    private func receive(_ obs: CommanderObservation) {
        switch obs.phase {
        case .discovering: step("Lecture des services…")
        case .handshake: step("Échange de clés…")
        case .registering: if status != .pairing { step("Identification…") }
        case .subscribing: step("Abonnement aux données…")
        default: break
        }
        if obs.pushCount > 0 { onData?(obs.accumulated) }
    }

    private func step(_ label: String) {
        guard status != .connecting(label), status != .streaming else { return }
        status = .connecting(label)
        stepStart = Date()
        note(label)
    }

    // MARK: - Appairage

    nonisolated func commanderRequestsPhysicalAuthorization() async -> Bool {
        await waitForPairing()
    }

    private func waitForPairing() async -> Bool {
        status = .pairing
        note("Autorisation demandée")
        return await withCheckedContinuation { pairingAnswer = $0 }
    }

    func answerPairing(_ done: Bool) {
        guard let answer = pairingAnswer else { return }
        pairingAnswer = nil
        if done { step("Nouvel essai…") }
        answer.resume(returning: done)
    }

    // MARK: - Messages

    private enum LinkError: Error { case notFound, lost }

    private static func message(_ error: Error) -> String {
        switch error {
        case LinkError.notFound: return "Commander introuvable"
        case LinkError.lost: return "Connexion perdue"
        case CommanderError.bluetoothUnavailable: return "Bluetooth éteint"
        case CommanderError.handshakeFailed: return "Échange de clés refusé"
        case CommanderError.sendUUIDRejected: return "Autorisation refusée"
        default: return "Connexion impossible"
        }
    }

    func note(_ text: String) {
        log.append("\(Date().formatted(.dateTime.day().month(.twoDigits).hour().minute().second()))  \(text)")
        if log.count > 300 { log.removeFirst(100) }
        UserDefaults.standard.set(log, forKey: "linkLog")
    }
}
