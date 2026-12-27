import CoreLocation
import DashCore

/// Altitude et cap, d'après le GPS de l'iPhone. Rien ne sort de l'appareil.
/// Ne tourne que si une vue activée affiche une de ces infos.
@MainActor @Observable
final class PlaceSource: NSObject, CLLocationManagerDelegate {
    enum Status { case off, needsPermission, denied, searching, ready }

    private(set) var status = Status.off
    @ObservationIgnored private(set) var place: Place?
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var lastFix = Date.distantPast

    /// Assez court pour une complication.
    var short: String {
        switch status {
        case .needsPermission, .denied: return "Position refusée"
        default: return "Position…"
        }
    }

    var detail: String {
        switch status {
        case .off: return "Aucune vue ne les affiche"
        case .needsPermission: return "Position à autoriser"
        case .denied: return "Refusée dans les réglages de l'iPhone"
        case .searching: return "Recherche de la position"
        case .ready: return "Reçue"
        }
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .automotiveNavigation
    }

    func askPermission() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    /// À appeler régulièrement : ne fait quelque chose que si la situation a changé.
    func update(enabled: Bool) {
        guard enabled else { halt(.off); return }
        switch manager.authorizationStatus {
        case .notDetermined: halt(.needsPermission); return
        case .denied, .restricted: halt(.denied); return
        default: break
        }
        if !isRunning { isRunning = true; manager.startUpdatingLocation() }
        // Dans un tunnel, une vieille altitude ne doit pas passer pour une mesure.
        if Date().timeIntervalSince(lastFix) > 30 { place = nil }
        set(place == nil ? .searching : .ready)
    }

    func stop() { halt(.off) }

    private func halt(_ why: Status) {
        if isRunning { isRunning = false; manager.stopUpdatingLocation() }
        place = nil; lastFix = .distantPast
        set(why)
    }

    private func set(_ new: Status) { if new != status { status = new } }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        MainActor.assumeIsolated {
            guard isRunning, Date().timeIntervalSince(last.timestamp) < 10 else { return }
            var new = place ?? Place()
            var isUseful = false
            if last.verticalAccuracy > 0, last.verticalAccuracy < 30 {
                new.altitude = new.altitude.map { $0 + (last.altitude - $0) * 0.3 } ?? last.altitude
                isUseful = true
            }
            // Le cap vient du déplacement : la boussole de l'iPhone est faussée par la voiture.
            if last.course >= 0, last.speed > 2 { new.heading = last.course; isUseful = true }
            // À l'arrêt, le dernier cap reste vrai tant que des positions arrivent.
            guard isUseful || place != nil else { return }
            lastFix = Date()
            place = new
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
