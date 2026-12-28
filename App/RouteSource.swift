import CoreLocation
import MapKit
import DashCore

/// Recalcule la route avec Plans, de la position de l'iPhone à la destination de la voiture.
/// Rien n'est demandé à Apple tant que le réglage est coupé ou sans destination.
@MainActor @Observable
final class RouteSource: NSObject, CLLocationManagerDelegate {
    enum Status: Equatable {
        case off, needsPermission, denied, noDestination, noPosition, computing, ready, failed

        /// Assez court pour une complication.
        var short: String {
            switch self {
            case .off: return "Virages coupés"
            case .needsPermission, .denied: return "Position refusée"
            case .noDestination: return "Pas de trajet"
            case .noPosition: return "Position…"
            case .computing: return "Calcul…"
            case .ready: return "Pas de virage"
            case .failed: return "Plans indisponible"
            }
        }

        var detail: String {
            switch self {
            case .off: return "Coupé"
            case .needsPermission: return "Position à autoriser"
            case .denied: return "Position refusée dans les réglages de l'iPhone"
            case .noDestination: return "Aucune destination reçue"
            case .noPosition: return "Recherche de la position"
            case .computing: return "Calcul de l'itinéraire"
            case .ready: return "Itinéraire suivi"
            case .failed: return "Plans ne répond pas, nouvel essai bientôt"
            }
        }
    }

    private(set) var status = Status.off
    @ObservationIgnored private(set) var turn: NextTurn?
    @ObservationIgnored private(set) var ahead: RouteAhead?
    /// Heure de la dernière position posée sur le tracé.
    @ObservationIgnored private var lastFix = Date.distantPast
    @ObservationIgnored var onStatus: ((Status) -> Void)?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var guide: RouteGuide?
    @ObservationIgnored private var destination: GeoPoint?
    @ObservationIgnored private var position: CLLocation?
    @ObservationIgnored private var request: Task<Void, Never>?
    @ObservationIgnored private var lastRequest = Date.distantPast
    @ObservationIgnored private var strays = 0
    @ObservationIgnored private var isRunning = false

    private static let retry: TimeInterval = 15

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
    }

    func askPermission() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    func stop() { follow(nil, enabled: false) }

    /// À appeler régulièrement : ne fait quelque chose que si la situation a changé.
    func follow(_ new: GeoPoint?, enabled: Bool) {
        guard enabled else { halt(.off); return }
        switch manager.authorizationStatus {
        case .notDetermined: halt(.needsPermission); return
        case .denied, .restricted: halt(.denied); return
        default: break
        }
        guard let new else { halt(.noDestination); return }
        if destination.map({ $0.distance(to: new) > 50 }) ?? true {
            clearRoute()
            destination = new
        }
        if !isRunning { isRunning = true; manager.startUpdatingLocation() }
        guard request == nil else { return }
        guard let position else { set(.noPosition); return }
        if guide == nil, Date().timeIntervalSince(lastRequest) > Self.retry { compute(from: position, to: new) }
    }

    private func halt(_ why: Status) {
        if isRunning { isRunning = false; manager.stopUpdatingLocation() }
        if destination != nil { clearRoute(); destination = nil }
        position = nil
        set(why)
    }

    private func clearRoute() {
        request?.cancel(); request = nil
        guide = nil; turn = nil; ahead = nil; strays = 0
        lastRequest = .distantPast
    }

    private func set(_ new: Status) {
        guard new != status else { return }
        status = new
        onStatus?(new)
    }

    private func compute(from start: CLLocation, to end: GeoPoint) {
        lastRequest = Date()
        set(.computing)
        request = Task { [weak self] in
            let r = MKDirections.Request()
            r.source = MKMapItem(placemark: MKPlacemark(coordinate: start.coordinate))
            r.destination = MKMapItem(placemark: MKPlacemark(coordinate: .init(latitude: end.latitude, longitude: end.longitude)))
            r.transportType = .automobile
            let route = try? await MKDirections(request: r).calculate().routes.first
            guard let self, !Task.isCancelled else { return }
            request = nil
            // La fin d'un trajet peut se faire à pied : la voiture s'arrête avant.
            guide = route.flatMap { RouteGuide($0.steps.filter { $0.transportType == .automobile }.map(Self.step)) }
            strays = 0
            set(guide == nil ? .failed : .ready)
            if let position { advance(position) }
        }
    }

    private static func step(_ s: MKRoute.Step) -> RouteStep {
        let line = s.polyline, all = UnsafeBufferPointer(start: line.points(), count: line.pointCount)
        return RouteStep(s.instructions, all.map { GeoPoint($0.coordinate.latitude, $0.coordinate.longitude) })
    }

    private func advance(_ location: CLLocation) {
        guard guide != nil, location.horizontalAccuracy >= 0, location.horizontalAccuracy < 100 else { return }
        turn = guide?.update(GeoPoint(location.coordinate.latitude, location.coordinate.longitude))
        lastFix = Date()
        // Trois positions de suite loin du tracé : la voiture suit une autre route.
        strays = (guide?.deviation ?? 0) > max(45, location.horizontalAccuracy * 1.5) ? strays + 1 : 0
        guard strays >= 3 else { return }
        turn = nil; ahead = nil
        if request == nil, let destination, Date().timeIntervalSince(lastRequest) > Self.retry {
            guide = nil
            compute(from: location, to: destination)
        }
    }

    /// Le GPS ne répond qu'une fois par seconde : entre deux, la vitesse de la voiture fait avancer le tracé.
    func advance(speed: Double?) {
        guard strays < 3, let guide, let progress = guide.progress else { ahead = nil; return }
        let at = progress + (speed ?? 0) / 3.6 * min(1.5, max(0, Date().timeIntervalSince(lastFix)))
        turn = guide.next(at: at)
        ahead = guide.ahead(at: at)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        MainActor.assumeIsolated { position = last; advance(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
