import Foundation
import UIKit
import DashCore
import S3XYCommander

enum Source: String { case car, simulation }

@MainActor @Observable
final class DashModel {
    let link = CommanderLink()
    let backup = BackupStore()
    @ObservationIgnored let player = AlertPlayer()
    @ObservationIgnored private let motion = MotionSource()
    let route = RouteSource()
    let places = PlaceSource()
    let weather = WeatherSource()
    let pictures = PictureStore()
    @ObservationIgnored private var navigationNote = ""

    private(set) var now = Snapshot()
    private(set) var raw = VehicleData()
    private(set) var page: Page
    /// Nom du cadran, affiché brièvement après un changement.
    private(set) var flash: String?
    /// Décalage lent de l'image, pour ne pas marquer l'écran OLED.
    private(set) var shift = CGSize.zero
    private(set) var isEditing = false
    private(set) var showsOverview = false
    /// L'écran automatique a changé pendant la vue d'ensemble.
    @ObservationIgnored private var homeIsDue = false
    /// La voiture roule : plus de modification. À part de `now`, pour ne changer qu'au démarrage et à l'arrêt.
    private(set) var isMoving = false
    /// Le prochain changement de page vient de la vue d'ensemble : pas de glissement.
    @ObservationIgnored var skipsSlide = false
    private(set) var canUndo = false
    var focused = false
    /// Alerte affichée en bas d'écran pendant quelques secondes.
    private(set) var alert: (text: String, isCritical: Bool)?
    /// Reste affiché tant que la voiture attend les mains sur le volant.
    private(set) var handsOnAlert: (text: String, isCritical: Bool)?
    var banner: (text: String, isCritical: Bool)? { handsOnAlert ?? alert }
    private(set) var isDimmed = false
    /// Aide en marche, ou montrée depuis Réglages.
    private(set) var assist: Assist?
    private(set) var isPreviewingAssist = false
    /// Demande de la voiture, ou montrée depuis Réglages. À part de `now` : ne change qu'avec la demande.
    private(set) var hands = Level.normal
    private(set) var isPreviewingHands = false
    @ObservationIgnored private var handsPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var previewTask: Task<Void, Never>?
    private(set) var isPreviewingTheme = false
    /// Météo montrée depuis Réglages, à la place de la vraie.
    private(set) var shownWeather: Weather?
    @ObservationIgnored private var weatherPreviewTask: Task<Void, Never>?
    @ObservationIgnored private var themePreviewTask: Task<Void, Never>?
    private(set) var lightsOn = false
    @ObservationIgnored private var carLog = LogStore.load()
    @ObservationIgnored private var simulatedLog = Logbook()
    /// Copie pour l'affichage, rafraîchie toutes les 5 s : une liste redessinée en continu perd les gestes.
    private(set) var log = Logbook()
    /// À part de `now`, pour que Réglages ne se redessine pas à chaque mesure.
    private(set) var tiltReady = false
    private(set) var canUndoRestore = UserDefaults.standard.data(forKey: "configBeforeRestore") != nil

    var config: DashConfig {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(config), forKey: "config")
            backup.schedule { [unowned self] in makeBackup() }
            // Des records pris à l'ancienne échelle seraient faux.
            if config.scales != oldValue.scales { now.peaks.reset([.brakes, .coolant]) }
        }
    }
    /// Passe par ici pour demander la position au moment où l’utilisateur active les virages.
    var usesMaps: Bool {
        get { config.usesMaps }
        set { config.usesMaps = newValue; if newValue { route.askPermission() } }
    }
    /// Demande la position au moment où l'utilisateur active la météo.
    var usesWeather: Bool {
        get { config.weather.isOn }
        set { config.weather.isOn = newValue; if newValue { weather.askPermission() } }
    }
    var source: Source? {
        didSet {
            guard source != oldValue else { return }
            UserDefaults.standard.set(source?.rawValue, forKey: "source")
            clear()
            restart()
        }
    }

    static let historyCount = 100
    @ObservationIgnored private var state = CarState()
    @ObservationIgnored private var picker = ScreenPicker()
    @ObservationIgnored private var announcer = TurnAnnouncer()
    @ObservationIgnored private var alerts = AlertEngine()
    @ObservationIgnored private var night = NightDetector()
    @ObservationIgnored private var rawNotes = RawNotes()
    @ObservationIgnored private var handsOnLevel = Level.normal
    @ObservationIgnored private var alertTask: Task<Void, Never>?
    @ObservationIgnored private var lastFace: Page
    @ObservationIgnored private var undoStack: [DashConfig] = []
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var flashTask: Task<Void, Never>?
    @ObservationIgnored private var simulationTime = 0.0
    @ObservationIgnored private var lastData = Date.distantPast
    @ObservationIgnored private var lastMode: UInt32?
    @ObservationIgnored private var active = false

    init() {
        let config = DashConfig.decode(UserDefaults.standard.data(forKey: "config"))
        let saved = UserDefaults.standard.string(forKey: "face").flatMap(UUID.init).map(Page.face)
        let face = config.enabledPage(near: saved ?? .face(config.faces[0].id))
        self.config = config
        page = face
        lastFace = face
        source = UserDefaults.standard.string(forKey: "source").flatMap(Source.init)
        link.onData = { [weak self] in self?.receive($0) }
        route.onStatus = { [weak self] in self?.link.note("Virages : \($0.detail)") }
        if source == .car { loadCarTrip() }
        if source == .simulation { now.journey = Simulation.journey; simulatedLog = Simulation.log(now: Date()) }
        #if DEBUG
        // Pour les vérifications : « -simulationStart 60 » au lancement.
        simulationTime = UserDefaults.standard.double(forKey: "simulationStart")
        #endif
    }

    var face: Face { config[page] }
    var isLive: Bool { source == .simulation || link.status == .streaming }

    // MARK: - Cycle de vie

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        if !value { saveTrip(); LogStore.save(carLog); backupInBackground() }
        restart()
    }

    private func restart() {
        ticker?.cancel()
        ticker = nil
        // En arrière-plan, la liaison est rendue pour l'app officielle.
        if active, source == .car { link.start() } else { link.stop() }
        guard active, source != nil else { motion.stop(); route.stop(); places.stop(); weather.stop(); return }
        motion.start()
        ticker = Task { [weak self] in
            var count = 0
            while !Task.isCancelled {
                self?.tick(count)
                count += 1
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func clear() {
        now = Snapshot(); state = CarState(); raw = VehicleData(); picker = ScreenPicker()
        announcer = TurnAnnouncer(); alerts = AlertEngine(); night = NightDetector()
        alert = nil; isDimmed = false; lightsOn = false
        rawNotes = RawNotes(); handsOnAlert = nil; handsOnLevel = .normal
        hands = .normal; isPreviewingHands = false; handsPreviewTask?.cancel()
        simulationTime = 0; assist = nil; isPreviewingAssist = false; previewTask?.cancel()
        if source == .simulation { now.journey = Simulation.journey; simulatedLog = Simulation.log(now: Date()) }
        page = config.enabledPage(near: lastFace)
        endEditing()
        homeIsDue = false; showsOverview = false; isMoving = false
        navigationNote = ""
        if source == .car { loadCarTrip() }
    }

    // MARK: - Trajet

    func resetTrip() {
        now.trip = Trip(); now.gPeaks = GPeaks()
        if config.peaksFollowTrip { now.peaks = Peaks() }
        if config.climbFollowsTrip { now.climb = Climb() }
        saveTrip()
    }

    /// Depuis Réglages.
    func resetAllPeaks() { now.peaks = Peaks(); saveTrip() }

    /// Un toucher sur une info « min / max ».
    func resetPeaks(_ item: Complication) {
        guard !isEditing else { return }
        if let metric = item.peak { now.peaks.reset([metric]) }
        if item == .peaks { now.peaks = Peaks() }
        if item == .gforce { now.gPeaks = GPeaks() }
        if item == .climb { now.climb = Climb() }
        saveTrip()
        announce(item.peak.map { "\($0.title) : à zéro" } ?? "\(item.title) : à zéro")
    }

    private func loadCarTrip() {
        let trip = Self.loadTrip()
        now.trip = trip ?? Trip()
        let saved = UserDefaults.standard.data(forKey: "peaks").flatMap { try? JSONDecoder().decode(Peaks.self, from: $0) }
        now.peaks = trip == nil && config.peaksFollowTrip ? Peaks() : saved ?? Peaks()
        var climb = UserDefaults.standard.data(forKey: "climb").flatMap { try? JSONDecoder().decode(Climb.self, from: $0) } ?? Climb()
        climb.pause()
        now.climb = trip == nil && config.climbFollowsTrip ? Climb() : climb
    }

    /// Un trajet interrompu moins de 4 h (iOS a fermé l'app, pause) continue.
    private static func loadTrip() -> Trip? {
        let d = UserDefaults.standard
        guard let v = d.array(forKey: "trip") as? [Double], v.count >= 4,
              Date().timeIntervalSince1970 - v[3] < 4 * 3600 else { return nil }
        return Trip(distance: v[0], energy: v[1], duration: v[2], regen: v.count > 4 ? v[4] : 0)
    }

    private func saveTrip() {
        guard source == .car else { return }
        let t = now.trip
        UserDefaults.standard.set([t.distance, t.energy, t.duration, Date().timeIntervalSince1970, t.regen], forKey: "trip")
        UserDefaults.standard.set(try? JSONEncoder().encode(now.peaks), forKey: "peaks")
        UserDefaults.standard.set(try? JSONEncoder().encode(now.climb), forKey: "climb")
    }

    // MARK: - Données

    private func receive(_ data: VehicleData) {
        guard source == .car else { return }
        lastData = Date()
        raw = data
        state = CarState(data)
        noteNavigation(data)
        if config.notesRawValues, let text = rawNotes.update(state, at: lastData) { link.note(text) }
        // Aide à repérer quel numéro correspond à quel mode de conduite.
        if let mode = data.accelerationMode, mode != lastMode {
            lastMode = mode
            link.note("Mode d'accélération : valeur \(mode)")
        }
    }

    /// Quelles données de navigation arrivent, sans lieu ni coordonnées : le journal peut être partagé.
    private func noteNavigation(_ v: VehicleData) {
        func seen(_ x: Float?) -> String { x.map { $0 == 0 ? "0" : "reçu" } ?? "absent" }
        let name = v.navDestinationLocationName.map { $0.isEmpty ? "vide" : "reçu" } ?? "absent"
        let text = "Navigation : nom \(name), position \(seen(v.navDestinationLatitude)), distance \(seen(v.navDistanceInMiles)), temps \(seen(v.navMinutesToArrival))"
        guard text != navigationNote else { return }
        navigationNote = text
        link.note(text)
    }

    /// Prochain virage et texte à afficher quand il n'y en a pas.
    private func updateTurn(_ next: inout Snapshot) {
        var target = state.destinationPoint, isReal = source == .car
        #if DEBUG
        // Pour les vérifications : « -testDestination 48.80,2.12 » suit un vrai itinéraire en simulation.
        if let test = UserDefaults.standard.string(forKey: "testDestination")?.split(separator: ",").compactMap({ Double($0) }), test.count == 2 {
            target = GeoPoint(test[0], test[1]); isReal = true
        }
        #endif
        guard isReal else { next.turn = Simulation.nextTurn(at: simulationTime); next.ahead = Simulation.ahead(at: simulationTime); next.turnStatus = "Pas de virage"; return }
        route.follow(target, enabled: config.usesMaps)
        route.advance(speed: state.speed)
        next.turn = route.turn; next.ahead = route.ahead
        next.turnStatus = route.status == .noDestination && !state.knowsNavigation ? "Rien reçu" : route.status.short
    }

    /// Celle de cet iPhone, même en simulation ; inventée seulement là où elle n'existe pas.
    private func updatePhone(_ next: inout Snapshot) {
        let device = UIDevice.current
        if !device.isBatteryMonitoringEnabled { device.isBatteryMonitoringEnabled = true }
        if device.batteryLevel >= 0 {
            next.phone = PhoneBattery(level: (Double(device.batteryLevel) * 100).rounded(), isPlugged: device.batteryState == .charging || device.batteryState == .full)
        } else {
            next.phone = source == .simulation ? Simulation.phone(at: simulationTime) : nil
        }
    }

    private func updatePlace(_ next: inout Snapshot) {
        if source == .simulation {
            next.place = Simulation.place(at: simulationTime)
        } else {
            places.update(enabled: config.usesLocation)
            next.place = places.place
            next.placeStatus = places.short
        }
        // À l'arrêt, seul le GPS bouge.
        if next.place?.altitude == nil { next.climb.pause() } else if (state.speed ?? 0) > 0 { next.climb.add(next.place?.altitude) }
    }

    /// Demande la position au moment où l’utilisateur choisit une info qui en a besoin.
    func askLocation(for item: Complication) {
        if item.usesLocation, source == .car { places.askPermission() }
    }

    private func updateAssist() {
        guard !isPreviewingAssist else { return }
        let new = source == .simulation ? Simulation.assist(at: simulationTime) : config.assist(state)
        if new != assist { assist = new }
    }

    func previewAssist(_ value: Assist) {
        endEditing()
        assist = value; isPreviewingAssist = true
        previewTask?.cancel()
        previewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.isPreviewingAssist = false }
        }
    }

    func addPicture(_ data: Data, name: String) async throws {
        let id = try await pictures.add(data)
        let clean = name.trimmingCharacters(in: .whitespaces)
        config.theme.pictures.append(ThemePicture(id: id, name: clean.isEmpty ? "Image \(config.theme.pictures.count + 1)" : String(clean.prefix(24))))
    }

    func removePicture(_ id: UUID) {
        config.theme.pictures.removeAll { $0.id == id }
        pictures.remove(id)
    }

    /// Ce qui peut surgir avec le thème choisi.
    var figures: [Figure] {
        guard config.theme.theme == .custom else { return config.theme.cast.map(Figure.drawn) }
        return config.theme.pictures.filter(\.isOn).compactMap { one in pictures.images[one.id].map { .picture(one, $0) } }
    }

    /// Montre toutes les animations, même en roulant.
    func previewTheme() {
        endEditing()
        isPreviewingTheme = true
        themePreviewTask?.cancel()
        themePreviewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.isPreviewingTheme = false }
        }
    }

    /// Montre une météo choisie pendant 8 secondes, même sans position.
    func previewWeather(_ value: Weather) {
        endEditing()
        shownWeather = value
        weatherPreviewTask?.cancel()
        weatherPreviewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.shownWeather = nil }
        }
    }

    func previewHands(_ level: Level) {
        endEditing()
        hands = level; isPreviewingHands = true
        handsPreviewTask?.cancel()
        handsPreviewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.isPreviewingHands = false }
        }
    }

    private func updateHandsOn() {
        let level = now.handsOnLevel, message = now.handsOnMessage
        let shownLevel = message == nil ? Level.normal : level
        // Une vraie demande passe avant l'aperçu.
        if isPreviewingHands, shownLevel != .normal, source == .car { isPreviewingHands = false }
        if !isPreviewingHands, hands != shownLevel { hands = shownLevel }
        if level != handsOnLevel {
            if message != nil, level == .critical || handsOnLevel == .normal {
                if config.handsOnPlays { player.play(config.alertSound) }
                if config.handsOnVibrates { player.vibrate(critical: level == .critical) }
            }
            handsOnLevel = level
        }
        let shown = config.handsOnBanner ? message : nil
        if handsOnAlert?.text != shown || (shown != nil && handsOnAlert?.isCritical != (level == .critical)) {
            handsOnAlert = shown.map { ($0, level == .critical) }
        }
    }

    private func tick(_ count: Int) {
        let date = Date()
        if source == .simulation {
            simulationTime += 0.1
            raw = Simulation.vehicleData(at: simulationTime)
            state = CarState(raw)
        } else if link.status != .streaming || (date.timeIntervalSince(lastData) > 5 && (state.speed ?? 0) > 0) {
            // Liaison coupée, ou muette en roulant : ne pas laisser une vitesse figée.
            state = state.withoutLiveValues
        }

        var next = now
        next.state = state
        next.trip.add(speed: state.speed, power: state.power, at: date)
        next.recent.add(speed: state.speed, power: state.power, at: date)
        if count % 2 == 0, let power = state.power {
            next.history.append(power)
            if next.history.count > Self.historyCount { next.history.removeFirst() }
        }
        motion.update()
        if motion.isAvailable {
            next.tilt = motion.tilt
            next.g = motion.g
            next.tiltReady = motion.flat != nil
        } else {
            next.tilt = source == .simulation ? Simulation.tilt(at: simulationTime) : nil
            next.g = source == .simulation ? Simulation.g(at: simulationTime) : nil
            next.tiltReady = source == .simulation
        }
        updateTurn(&next)
        updatePlace(&next)
        updatePhone(&next)
        if count % 10 == 0 { weather.update(enabled: config.weather.isOn) }
        next.announced = announcer.update(next.turn, state, lead: config.turnLead.seconds)
        next.journey.update(state)
        next.trend.add(speed: state.speed, power: state.power, at: date)
        next.config = config
        next.updatePeaks()
        // Manipuler l'iPhone à l'arrêt ne doit pas fausser les records.
        if let g = next.g, (state.speed ?? 0) > 3 { next.gPeaks.add(g) }

        let before = picker.screen
        let screen = picker.update(state, at: date)
        if screen == .charging {
            if before != .charging { next.charge = ChargeSession() }
            next.charge.add(state, at: date)
        }
        let added = updateLog(charging: screen == .charging, at: date)
        if added || count % 50 == 0 {
            publishLog()
            let month = date - 30 * 86_400
            next.month = log.summary(since: month, config)
            next.usualConsumption = log.usualConsumption
            next.price = log.price(since: month, config)
        }
        now = next
        if next.tiltReady != tiltReady { tiltReady = next.tiltReady }
        updatePage(changed: screen != before)
        for rule in alerts.update(now, at: date) { announce(rule) }
        updateHandsOn()
        updateAssist()
        night.update(state, at: date)
        let dims = night.isDimmed(config, hour: Calendar.current.component(.hour, from: date))
        if dims != isDimmed { isDimmed = dims }
        if night.lights != lightsOn { lightsOn = night.lights }

        if isEditing, !canEdit { endEditing() }
        if isMoving == canEdit {
            isMoving = !canEdit
            // La voiture démarre : le tableau de bord revient.
            if isMoving, showsOverview { closeOverview() }
        }
        if count % 100 == 99 { saveTrip(); if source == .car { LogStore.save(carLog) } }
        if count % 600 == 599 {
            let angle = Double(count / 600 % 12) * .pi / 6
            shift = CGSize(width: 3 * cos(angle), height: 2 * sin(angle))
        }
    }

    // MARK: - Alertes

    private func announce(_ rule: AlertRule) {
        if rule.plays { player.play(config.alertSound) }
        if rule.vibrates { player.vibrate(critical: rule.isCritical) }
        guard rule.showsBanner else { return }
        alert = (rule.message(now), rule.isCritical)
        alertTask?.cancel()
        alertTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { self?.alert = nil }
        }
    }

    // MARK: - Historique et sauvegarde

    private func publishLog() { log = source == .simulation ? simulatedLog : carLog }

    /// Renvoie vrai quand un trajet ou une charge vient d'être enregistré.
    private func updateLog(charging: Bool, at date: Date) -> Bool {
        let pause = Double(config.tripPause) * 60
        if source == .simulation { return simulatedLog.add(state, charging: charging, at: date, pause: pause) }
        guard carLog.add(state, charging: charging, at: date, pause: pause) else { return false }
        LogStore.save(carLog)
        backup.schedule { [unowned self] in makeBackup() }
        return true
    }

    func editLog(_ change: (inout Logbook) -> Void) {
        if source == .simulation { change(&simulatedLog); publishLog(); return }
        change(&carLog)
        publishLog()
        LogStore.save(carLog)
        backup.schedule { [unowned self] in makeBackup() }
    }

    func makeBackup() -> Backup { Backup(date: Date(), config: config, log: carLog) }

    private func backupInBackground() {
        guard backup.isAutomatic, backup.status == .ready else { return }
        let id = UIApplication.shared.beginBackgroundTask()
        Task {
            await backup.save(makeBackup())
            UIApplication.shared.endBackgroundTask(id)
        }
    }

    func restore(_ saved: Backup) {
        UserDefaults.standard.set(try? JSONEncoder().encode(config), forKey: "configBeforeRestore")
        canUndoRestore = true
        if let log = saved.log { carLog.merge(log); LogStore.save(carLog); publishLog() }
        backup.decide()
        replaceConfig(saved.config, "Sauvegarde restaurée")
    }

    func undoRestore() {
        guard let data = UserDefaults.standard.data(forKey: "configBeforeRestore") else { return }
        UserDefaults.standard.removeObject(forKey: "configBeforeRestore")
        canUndoRestore = false
        replaceConfig(DashConfig.decode(data), "Réglages précédents")
    }

    private func replaceConfig(_ new: DashConfig, _ message: String) {
        endEditing()
        config = new
        show(homePage, announce: true)
        flash = message
    }

    // MARK: - Pages

    private var automaticPage: Page? {
        switch picker.screen {
        case .parked where config.autoParked: return .parked
        case .charging where config.autoCharging: return .charging
        case .charging where config.autoParked: return .parked
        default: return nil
        }
    }

    var pages: [Page] { (automaticPage.map { [$0] } ?? []) + config.enabledFaces.map { .face($0.id) } }
    private var homePage: Page { automaticPage ?? config.enabledPage(near: lastFace) }

    private func updatePage(changed: Bool) {
        guard !isEditing else { return }
        if showsOverview {
            // La ligne de vignettes ne doit pas bouger sous le doigt : le changement attend la fermeture.
            if changed { homeIsDue = true }
        } else if changed || !pages.contains(page) {
            show(homePage, announce: false)
        }
    }

    private func show(_ new: Page, announce: Bool) {
        let target = config.contains(new) ? new : .face(config.faces[0].id)
        if case .face(let id) = target {
            lastFace = target
            UserDefaults.standard.set(id.uuidString, forKey: "face")
        }
        if page != target {
            page = target
            focused = false
        }
        if announce { self.announce(config[target].name) }
    }

    private func announce(_ text: String) {
        flash = text
        flashTask?.cancel()
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { self?.flash = nil }
        }
    }

    /// Page d'à côté ; `nil` s'il n'y en a qu'une, ou au bout sans la boucle.
    func neighbour(_ step: Int) -> Page? {
        config.neighbour(of: page, in: pages, step: step)
    }

    func turnPage(_ step: Int) {
        guard !isEditing, !focused, let target = neighbour(step) else { return }
        show(target, announce: true)
    }

    // MARK: - Vue d'ensemble

    func openOverview() {
        guard !showsOverview else { return }
        endEditing()
        isMoving = !canEdit
        showsOverview = true
    }

    func closeOverview() {
        // La vue affichée vient d'être désactivée : sa voisine la remplace.
        if !isEditing, homeIsDue || !pages.contains(page) { skipsSlide = true; show(homePage, announce: false) }
        homeIsDue = false; showsOverview = false; undoStack = []; canUndo = false
    }

    func setEnabled(_ isOn: Bool, _ target: Page) {
        var new = config
        new.setEnabled(isOn, target)
        commit(new)
    }

    /// Une vignette touchée devient la vue affichée.
    func open(_ target: Page) {
        skipsSlide = page != target
        show(target, announce: false)
        // Une vue choisie passe avant celle que l'app aurait affichée.
        homeIsDue = false
        closeOverview()
    }

    func editFromOverview(_ target: Page) {
        guard canEdit else { return }
        skipsSlide = page != target
        // L'édition d'abord : une vue désactivée se modifie aussi.
        undoStack = []; canUndo = false
        beginEditing(target)
        homeIsDue = false; showsOverview = false
    }

    func moveFace(_ id: UUID, to index: Int, joinsLast: Bool = false) {
        var new = config
        new.move(id, to: index)
        if joinsLast, canUndo { config = new } else { commit(new) }
    }

    func rename(_ target: Page, _ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        var new = config
        new[target].name = String(name.prefix(24))
        commit(new)
    }

    func duplicate(_ target: Page) {
        var new = config
        let added = new.add(copyOf: config[target], after: target)
        commit(new)
        show(added, announce: false)
    }

    func delete(_ target: Page, next: Page) {
        var new = config
        new.remove(target)
        commit(new)
        if page == target { show(next, announce: false) }
    }

    // MARK: - Édition

    /// L'édition est réservée à l'arrêt, sauf en simulation.
    var canEdit: Bool {
        #if DEBUG
        // Pour les vérifications : « -simulationLocks YES » bloque les modifications en roulant, comme dans la voiture.
        if UserDefaults.standard.bool(forKey: "simulationLocks") { return (state.speed ?? 0) < 1 }
        #endif
        return source == .simulation || (state.speed ?? 0) < 1
    }

    func beginEditing(_ target: Page? = nil) {
        guard canEdit else { return }
        if !isEditing { undoStack = []; canUndo = false }
        focused = false
        isEditing = true
        if let target { show(target, announce: false) }
    }

    /// Depuis la fenêtre d'édition, qui reste ouverte.
    var isSimulating: Bool {
        get { source == .simulation }
        set {
            guard newValue != isSimulating else { return }
            let edited = page
            saveTrip()
            source = newValue ? .simulation : .car
            beginEditing(edited)
        }
    }

    func endEditing() {
        isEditing = false
        undoStack = []
        canUndo = false
    }

    func edit(_ change: (inout Face) -> Void) {
        var new = config
        change(&new[page])
        commit(new)
    }

    private func commit(_ new: DashConfig) {
        guard new != config else { return }
        undoStack.append(config)
        canUndo = true
        let asks = source == .car && new.usesLocation && !config.usesLocation
        config = new
        if asks { places.askPermission() }
    }

    func undo() {
        guard let old = undoStack.popLast() else { return }
        config.restoreScreens(from: old)
        canUndo = !undoStack.isEmpty
        show(page, announce: false)
    }

    func addFace(_ model: Face) {
        var new = config
        let added = new.add(copyOf: model)
        commit(new)
        show(added, announce: false)
    }

    func removeFace() {
        var new = config
        new.remove(page)
        commit(new)
        show(page, announce: false)
    }

    // MARK: - Inclinaison

    var hasMotion: Bool { motion.isAvailable }
    var canTare: Bool { motion.canTare && canEdit }
    func tare() { motion.tare() }
    func clearTare() { motion.clearTare() }
}
