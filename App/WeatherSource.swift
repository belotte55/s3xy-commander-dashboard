import CoreLocation
import DashCore

/// Météo du moment, demandée à Open-Meteo avec une position arrondie. Ne fait rien tant que l'option est coupée.
@MainActor @Observable
final class WeatherSource: NSObject, CLLocationManagerDelegate {
    enum Status: Equatable { case off, needsPermission, denied, searching, failed, ready }

    private(set) var status = Status.off
    private(set) var now: Weather?
    private(set) var date: Date?
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var nextTry = Date.distantPast
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Sans cookies ni cache : chaque demande ne contient que la position arrondie.
    @ObservationIgnored private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.httpAdditionalHeaders = ["User-Agent": "Dashboard"]
        return URLSession(configuration: config)
    }()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }

    var detail: String {
        switch status {
        case .off: return "Désactivée"
        case .needsPermission: return "Position à autoriser"
        case .denied: return "Position refusée dans les réglages de l'iPhone"
        case .searching: return "Recherche…"
        case .failed: return now == nil ? "Pas de réponse, nouvel essai bientôt" : "\(now!.title) (ancienne)"
        case .ready: return now?.title ?? "—"
        }
    }

    func askPermission() {
        nextTry = .distantPast
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    /// À appeler régulièrement : une demande tous les quarts d'heure, au plus.
    func update(enabled: Bool) {
        guard enabled else { stop(); now = nil; date = nil; return }
        switch manager.authorizationStatus {
        case .notDetermined: set(.needsPermission); return
        case .denied, .restricted: set(.denied); now = nil; return
        default: break
        }
        // Une météo de plus d'une heure et demie n'est plus celle du moment.
        if let date, Date().timeIntervalSince(date) > 5400 { now = nil; self.date = nil }
        guard Date() >= nextTry, task == nil else { return }
        nextTry = Date() + 180
        if now == nil { set(.searching) }
        manager.requestLocation()
    }

    func stop() {
        task?.cancel(); task = nil
        nextTry = .distantPast
        set(.off)
    }

    private func set(_ new: Status) { if new != status { status = new } }

    private func fetch(_ point: GeoPoint) {
        guard status != .off, task == nil else { return }
        task = Task {
            let answer = try? await session.data(from: Weather.request(point))
            guard !Task.isCancelled else { return }
            task = nil
            guard let answer, (answer.1 as? HTTPURLResponse)?.statusCode == 200, let new = Weather(json: answer.0) else { set(.failed); return }
            now = new; date = Date(); nextTry = Date() + 900
            set(.ready)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let point = GeoPoint(last.coordinate.latitude, last.coordinate.longitude)
        MainActor.assumeIsolated { fetch(point) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { if status != .off { set(.failed) } }
    }
}
