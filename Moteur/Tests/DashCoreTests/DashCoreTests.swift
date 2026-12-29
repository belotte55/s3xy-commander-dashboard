import XCTest
@testable import DashCore
import S3XYCommander
import simd

final class DashCoreTests: XCTestCase {
    func testPowerSignAndMissingValues() {
        var v = VehicleData()
        XCTAssertNil(CarState(v).power)
        XCTAssertEqual(Complication.battery.reading(Snapshot()).value, "—")
        v.batteryVoltage = 36_000; v.batteryCurrent = -1_000
        XCTAssertEqual(CarState(v).power!, 36, accuracy: 0.001)
        v.batteryCurrent = 500
        XCTAssertEqual(CarState(v).power!, -18, accuracy: 0.001)
    }

    func testTurnSignalFollowsLamp() {
        var v = VehicleData()
        v.turnSignalLeft = .on; v.turnSignalLeftRaw = 2
        XCTAssertEqual(CarState(v).left, .lit)
        v.turnSignalLeftRaw = 1
        XCTAssertEqual(CarState(v).left, .dark)
        XCTAssertEqual(CarState(v).right, .off)
    }

    func testAlerts() {
        var v = VehicleData()
        v.doorFrontLeft = .closed; v.trunk = .open
        XCTAssertEqual(CarState(v).alert, "Coffre arrière ouvert")
        v.doorFrontLeft = .ajar
        XCTAssertEqual(CarState(v).alert, "2 ouvrants ouverts")
        v.doorFrontLeft = .closed; v.trunk = .closed
        XCTAssertNil(CarState(v).alert)
    }

    func testNoNavigationIsMissing() {
        var v = VehicleData()
        v.navMinutesToArrival = 0; v.navEnergyAtArrival = 0
        XCTAssertNil(CarState(v).minutesToArrival)
        XCTAssertNil(CarState(v).energyAtArrival)
    }

    func testLostLinkClearsLiveValuesOnly() {
        let s = CarState(Simulation.vehicleData(at: 35)).withoutLiveValues
        XCTAssertNil(s.speed); XCTAssertNil(s.power); XCTAssertNil(s.gear)
        XCTAssertNotNil(s.soc)
    }

    func testTripIntegration() {
        var trip = Trip()
        let start = Date(timeIntervalSince1970: 0)
        for i in 0...3600 { trip.add(speed: 100, power: 15, at: start.addingTimeInterval(Double(i))) }
        XCTAssertEqual(trip.distance, 100, accuracy: 0.001)
        XCTAssertEqual(trip.consumption!, 15, accuracy: 0.001)
        XCTAssertEqual(trip.averageSpeed!, 100, accuracy: 0.01)
        // Une coupure ne crée pas de distance.
        trip.add(speed: 100, power: 15, at: start.addingTimeInterval(7200))
        XCTAssertEqual(trip.distance, 100, accuracy: 0.001)
        trip.add(speed: nil, power: nil, at: start.addingTimeInterval(7201))
        trip.add(speed: 100, power: 15, at: start.addingTimeInterval(7202))
        XCTAssertEqual(trip.distance, 100, accuracy: 0.001)
    }

    func testEveryLayoutChangeStaysValid() {
        for a in SideLayout.allCases {
            for b in SideLayout.allCases {
                var side = Side(a)
                side.change(to: b)
                XCTAssertEqual(side.items.count, b.slots.count)
                for (item, size) in zip(side.items, b.slots) { XCTAssertTrue(item.sizes.contains(size)) }
                XCTAssertEqual(Set(side.items).count, side.items.count, "\(a) → \(b)")
            }
        }
    }

    func testLayoutChangeKeepsWhatFits() {
        var side = Side(.largeTwoSmall, [.car, .outside, .cells])
        side.change(to: .twoSmallLarge)
        XCTAssertEqual(side.items, [.outside, .cells, .car])
    }

    func testSetSwapsAndRejectsWrongSize() {
        var side = Side(.largeTwoSmall, [.car, .outside, .cells])
        side.set(.cells, at: 1)
        XCTAssertEqual(side.items, [.car, .cells, .outside])
        side.set(.trip, at: 1)
        XCTAssertEqual(side.items, [.car, .cells, .outside])
        var f = Face.daily
        f.set(.pedal, at: SlotRef(.arc, 0))
        XCTAssertEqual(f.arcs, [.pedal, .range, .regenMax, .battery])
    }

    func testConfigRoundTripAndCorruption() throws {
        var c = DashConfig()
        c.parked.left = Side(.sixSmall); _ = c.add(copyOf: .mountain); c.colorMode = .byType; c.appearance = .night
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
        XCTAssertEqual(DashConfig.decode(Data("{}".utf8)), DashConfig())
        XCTAssertEqual(DashConfig.decode(Data("abc".utf8)), DashConfig())
        XCTAssertEqual(DashConfig.decode(nil), DashConfig())
    }

    /// La personnalisation faite avec la première version est conservée.
    func testFirstVersionConfigIsKept() {
        let old = #"{"left":{"layout":"threeWide","items":["clock","power","range"]},"right":{"layout":"empty","items":[]},"arcs":["cells","range","regenMax","pedal"],"colorMode":"byType","accent":"pink","appearance":"night"}"#
        let c = DashConfig.decode(Data(old.utf8))
        XCTAssertEqual(c.faces[0].left.items, [.clock, .power, .range])
        XCTAssertEqual(c.faces[0].arcs[0], .cells)
        XCTAssertEqual(c.colorMode, .byType)
        XCTAssertEqual(c.faces.count, 3)
    }

    func testFaces() {
        var c = DashConfig()
        let page = c.add(copyOf: c.faces[0])
        XCTAssertEqual(c[page].name, "Quotidien 2")
        c[page].center = .clock
        XCTAssertEqual(c.faces.last?.center, .clock)
        for f in c.faces { c.remove(.face(f.id)) }
        XCTAssertEqual(c.faces.count, 1)
        for f in Face.models {
            for side in [f.left, f.right] {
                for (item, size) in zip(side.items, side.layout.slots) { XCTAssertTrue(item.sizes.contains(size), f.name) }
            }
            XCTAssertTrue(f.arcs.allSatisfy { $0.sizes.contains(.small) }, f.name)
        }
    }

    func testDragSwap() {
        var f = Face.daily // gauche : large, 2 rondes, large ; droite : grande, 2 rondes
        XCTAssertTrue(f.swap(SlotRef(.left, 1), SlotRef(.right, 2)))
        XCTAssertEqual(f.left.items[1], .auxVolts); XCTAssertEqual(f.right.items[2], .cells)
        XCTAssertTrue(f.swap(SlotRef(.arc, 0), SlotRef(.left, 1)))
        XCTAssertEqual(f.arcs[0], .auxVolts)
        XCTAssertFalse(f.swap(SlotRef(.right, 0), SlotRef(.left, 1)))
        XCTAssertFalse(f.swap(SlotRef(.left, 0), SlotRef(.left, 9)))
    }

    func testScreenPicker() {
        var picker = ScreenPicker(), s = CarState()
        let t0 = Date(timeIntervalSince1970: 0)
        s.gear = "D"; s.speed = 50; s.power = -40
        XCTAssertEqual(picker.update(s, at: t0), .drive, "la récupération n'est pas une charge")
        s.gear = "P"; s.speed = 0; s.power = 0.3
        XCTAssertEqual(picker.update(s, at: t0 + 1), .drive)
        XCTAssertEqual(picker.update(s, at: t0 + 5), .parked)
        s.power = -11
        picker.update(s, at: t0 + 6)
        XCTAssertEqual(picker.update(s, at: t0 + 10), .charging)
        XCTAssertEqual(picker.update(s.withoutLiveValues, at: t0 + 11), .charging, "liaison coupée : on garde l'écran")
        s.gear = "D"; s.power = 1
        XCTAssertEqual(picker.update(s, at: t0 + 12), .drive)
    }

    func testChargeSession() {
        var c = ChargeSession(), s = CarState()
        s.power = -60; s.soc = 40; s.capacity = 75
        for i in 0...600 { c.add(s, at: Date(timeIntervalSince1970: Double(i))) }
        XCTAssertEqual(c.energy, 10, accuracy: 0.001)
        XCTAssertEqual(ChargeSession.minutes(to: 80, s)!, 30, accuracy: 0.001)
        s.soc = 85
        XCTAssertEqual(ChargeSession.minutes(to: 80, s), 0)
    }

    func testLevels() {
        var n = Snapshot()
        XCTAssertEqual(n.level(.battery), .normal)
        n.state.soc = 21; XCTAssertEqual(n.level(.battery), .normal)
        n.state.soc = 20; XCTAssertEqual(n.level(.battery), .warning)
        n.state.soc = 8; XCTAssertEqual(n.level(.battery), .critical)
        n.state.outsideTemp = -15; XCTAssertEqual(n.level(.outside), .warning)
        n.state.cellTemp = 60; XCTAssertEqual(n.level(.cells), .critical)
        n.config.alerts = [AlertRule(.battery, 30)]
        n.state.soc = 25; XCTAssertEqual(n.level(.battery), .warning)
        XCTAssertEqual(n.level(.cells), .normal, "alerte supprimée")
        n.config.alerts[0].isOn = false; XCTAssertEqual(n.level(.battery), .normal)
    }

    func testAlertsFireOncePerCrossing() {
        var e = AlertEngine(), n = Snapshot()
        n.config.alerts = AlertRule.defaults
        func at(_ t: Double, _ soc: Double) -> [Double] {
            n.state.soc = soc
            return e.update(n, at: Date(timeIntervalSince1970: t)).map(\.threshold)
        }
        XCTAssertEqual(at(0, 20), []); XCTAssertEqual(at(1, 21), []) // trop bref
        XCTAssertEqual(at(2, 20), []); XCTAssertEqual(at(4, 20), [20])
        XCTAssertEqual(at(5, 21), []); XCTAssertEqual(at(6, 20), []); XCTAssertEqual(at(9, 20), []) // oscille
        XCTAssertEqual(at(10, 9), []); XCTAssertEqual(at(12, 9), [10])
        XCTAssertEqual(at(20, 60), []); XCTAssertEqual(at(21, 9), []); XCTAssertEqual(at(24, 9), [10], "la plus grave seulement")
    }

    func testRealRange() {
        var n = Snapshot()
        n.state.usableEnergy = 40
        XCTAssertNil(n.realRange)
        for i in 0...30 { n.trend.add(speed: 60, power: 60, at: Date(timeIntervalSince1970: Double(i))) }
        XCTAssertNil(n.realRange, "500 m ne suffisent pas")
        n.usualConsumption = 20
        XCTAssertEqual(n.realRange!, 200, accuracy: 1e-9)
        n.trip = Trip(distance: 10, energy: 1.6, duration: 600)
        XCTAssertEqual(n.realRange!, 250, accuracy: 1e-9)
        n.config.rangeBasis = .usual
        XCTAssertEqual(n.realRange!, 200, accuracy: 1e-9)
        n.config.rangeBasis = .trip
        n.trip = Trip(distance: 10, energy: -1, duration: 600)
        XCTAssertEqual(n.realRange!, 500, accuracy: 1e-9)
    }

    func testGForceDirections() {
        // iPhone debout en paysage, écran vers le conducteur : gravité selon +x ou -x, l'écran regarde vers l'arrière.
        let flat = SIMD3<Double>(-1, 0, 0), axes = CarAxes(flat: flat, screenRight: SIMD3(0, -1, 0))!
        XCTAssertEqual(axes.forward.z, -1, accuracy: 1e-9, "l'avant est derrière l'écran")
        // Accélérer vers l'avant (-z) : iOS mesure l'opposé.
        XCTAssertEqual(GForce(measured: SIMD3(0, 0, 0.3), axes: axes).forward, 0.3, accuracy: 1e-9)
        XCTAssertEqual(GForce(measured: SIMD3(0, 0.2, 0), axes: axes).right, 0.2, accuracy: 1e-9)
        // Cohérence avec la gravité : en chute libre, mesure totale nulle, donc userAcceleration = -gravité.
        let fall = -flat
        XCTAssertEqual(-simd_dot(fall, axes.up), -1, accuracy: 1e-9)
        var p = GPeaks()
        p.add(GForce(forward: 0.3, right: -0.4)); p.add(GForce(forward: -0.6, right: 0.1))
        XCTAssertEqual([p.acceleration, p.braking, p.cornering], [0.3, 0.6, 0.4])
    }

    func testNight() {
        XCTAssertTrue(NightDetector.isNight(hour: 23, from: 21, to: 7)); XCTAssertTrue(NightDetector.isNight(hour: 3, from: 21, to: 7))
        XCTAssertFalse(NightDetector.isNight(hour: 7, from: 21, to: 7)); XCTAssertTrue(NightDetector.isNight(hour: 2, from: 1, to: 5))
        var d = NightDetector(), s = CarState(), c = DashConfig()
        c.dimming = .lights; s.lowBeam = true
        d.update(s, at: Date(timeIntervalSince1970: 0)); XCTAssertFalse(d.isDimmed(c, hour: 12))
        d.update(s, at: Date(timeIntervalSince1970: 5)); XCTAssertTrue(d.isDimmed(c, hour: 12))
        s.lowBeam = false; d.update(s, at: Date(timeIntervalSince1970: 6)); XCTAssertTrue(d.lights)
        s.lowBeam = true; d.update(s, at: Date(timeIntervalSince1970: 8)); s.lowBeam = false
        d.update(s, at: Date(timeIntervalSince1970: 9)); XCTAssertTrue(d.lights, "le délai repart de zéro")
    }

    private func drive(_ log: inout Logbook, from t: Double, seconds: Int, gear: String = "D", speed: Double = 60, power: Double = 10) {
        var s = CarState(); s.gear = gear; s.speed = speed; s.power = power; s.soc = 70
        for i in 0...seconds { log.add(s, charging: false, at: Date(timeIntervalSince1970: t + Double(i)), pause: 1800) }
    }

    func testLogbookTrips() throws {
        var log = Logbook()
        drive(&log, from: 0, seconds: 600)
        drive(&log, from: 600, seconds: 900, gear: "P", speed: 0, power: 0.3)
        XCTAssertEqual(log.trips.count, 0, "pause courte : le trajet continue")
        // Fermeture de l'app pendant la pause.
        log = try JSONDecoder().decode(Logbook.self, from: JSONEncoder().encode(log))
        drive(&log, from: 1600, seconds: 600)
        XCTAssertEqual(log.currentTrip!.distance, 20, accuracy: 0.1)
        drive(&log, from: 2201, seconds: 1900, gear: "P", speed: 0, power: 0.3)
        XCTAssertEqual(log.trips.count, 1); XCTAssertNil(log.currentTrip)
        XCTAssertEqual(log.trips[0].consumption!, 10 / 60 * 100, accuracy: 0.2)
        drive(&log, from: 9000, seconds: 10); drive(&log, from: 9011, seconds: 1900, gear: "P", speed: 0)
        XCTAssertEqual(log.trips.count, 1, "une manœuvre de parking n'est pas un trajet")
    }

    func testLogbookCharges() {
        var log = Logbook(), s = CarState(), t = 0.0
        s.gear = "P"; s.speed = 0; s.soc = 40; s.acTotal = 1000; s.dcTotal = 500
        func run(_ seconds: Int, _ charging: Bool) {
            for _ in 0..<seconds { log.add(s, charging: charging, at: Date(timeIntervalSince1970: t), pause: 1800); t += 1 }
        }
        run(5, false)
        s.power = -60; run(601, true)
        s.power = 0; s.soc = 53; s.dcTotal = 510; run(200, false)
        XCTAssertEqual(log.charges.count, 1)
        XCTAssertEqual(log.charges[0].energy, 10, accuracy: 0.1)
        XCTAssertTrue(log.charges[0].isFast); XCTAssertFalse(log.charges[0].isPartial)
        // Charge faite app fermée : retrouvée par le compteur.
        t += 30_000; s.acTotal = 1020; s.soc = 80; run(5, false)
        XCTAssertEqual(log.charges.count, 2)
        XCTAssertEqual(log.charges[1].energy, 20, accuracy: 1e-9)
        XCTAssertTrue(log.charges[1].isPartial); XCTAssertFalse(log.charges[1].isFast)
        XCTAssertEqual(log.charges[1].startSoc, 53)
        // App fermée en pleine charge.
        s.power = -7; run(60, true); t += 7200; s.acTotal = 1034; s.power = 0; run(200, false)
        XCTAssertEqual(log.charges.count, 3)
        XCTAssertEqual(log.charges[2].energy, 14, accuracy: 1e-9); XCTAssertTrue(log.charges[2].isPartial)
    }

    func testCosts() {
        var c = DashConfig(), log = Simulation.log(now: Date(timeIntervalSince1970: 1e9))
        XCTAssertNil(log.summary(since: nil, c).cost)
        c.homePrice = 0.2; c.fastPrice = 0.5; c.lossPercent = 10
        XCTAssertEqual(log.charges[0].cost(c)!, 38.2 * 1.1 * 0.5, accuracy: 1e-9)
        log.setPrice(0.3, for: log.charges[0].id)
        XCTAssertEqual(log.charges[0].cost(c)!, 38.2 * 1.1 * 0.3, accuracy: 1e-9)
        let month = log.summary(since: Date(timeIntervalSince1970: 1e9 - 30 * 86_400), c)
        XCTAssertEqual(month.trips, 4)
        XCTAssertEqual(month.cost!, month.energy * 0.22, accuracy: 1e-9)
        XCTAssertEqual(Logbook().price(since: nil, c)!, 0.22, accuracy: 1e-9)
        XCTAssertEqual(log.csv(c).split(separator: "\n").count, 1 + log.trips.count + log.charges.count)
        XCTAssertTrue(log.csv(c).split(separator: "\n").allSatisfy { $0.filter { $0 == ";" }.count == 10 })
    }

    func testBackup() throws {
        var c = DashConfig(); c.homePrice = 0.2; c.dimming = .hours; c.gScale = 1; c.alerts.removeLast(); c.currency = .franc
        let log = Simulation.log(now: Date(timeIntervalSince1970: 1e9))
        let b = try Backup(data: Backup(date: Date(timeIntervalSince1970: 5), config: c, log: log).data())
        XCTAssertEqual(b.config, c); XCTAssertEqual(b.log, log)
        var mine = Logbook(trips: [log.trips[1]], charges: [])
        mine.merge(b.log!); mine.merge(b.log!)
        XCTAssertEqual(mine.trips, log.trips); XCTAssertEqual(mine.charges, log.charges)
        XCTAssertThrowsError(try Backup(data: Data("{}".utf8)))
    }

    func testLamps() throws {
        var v = VehicleData()
        XCTAssertNil(CarState(v).lamps)
        v.lightsLowBeam = 17; v.lightsPark = 17; v.lightsHighBeam = 0; v.lightsFogRear = 1; v.autoLights = 3
        let s = CarState(v)
        XCTAssertEqual(s.lamps, [.low, .parking, .fogRear]); XCTAssertEqual(s.lampSwitch, .off)
        v.autoLights = 2; XCTAssertNil(CarState(v).lampSwitch)
        var c = DashConfig(); c.lamps = [.high]; c.lampPlace = .bottom; c.showsLampsOff = true; c.colorsLamps = false
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
        c.lamps = []
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)).lamps, [], "tout décocher reste possible")
    }

    func testMediaAndClimate() {
        var v = VehicleData()
        XCTAssertNil(CarState(v).media)
        v.mediaNowPlayingStation = "Radio"; v.climateHeatedSeatsFL = 3; v.climateHeatedSeatsFR = 9
        let s = CarState(v)
        XCTAssertEqual(s.media?.title, "Radio")
        XCTAssertEqual(s.climate.frontLeft, 3); XCTAssertNil(s.climate.frontRight)
        v.mediaPlaybackStatus = .stopped
        XCTAssertNil(CarState(v).media)
    }

    func testPowerScale() {
        XCTAssertEqual(PowerScale.fraction(0), 0)
        XCTAssertGreaterThan(PowerScale.fraction(15), 0.2)
        XCTAssertEqual(PowerScale.fraction(500), 1)
        XCTAssertEqual(PowerScale.fraction(-90), 1)
    }

    func testTilt() throws {
        // iPhone en paysage, droite de l'écran = +y, haut = -x, écran penché de 20° vers l'arrière.
        let right = SIMD3<Double>(0, 1, 0)
        func turn(_ v: SIMD3<Double>, _ axis: SIMD3<Double>, _ deg: Double) -> SIMD3<Double> {
            simd_quatd(angle: deg * .pi / 180, axis: simd_normalize(axis)).act(v)
        }
        let flat = turn(SIMD3(1, 0, 0), right, 20)
        let up = -flat, forward = simd_cross(up, right)
        let level = try XCTUnwrap(Tilt(gravity: flat, flat: flat, screenRight: right))
        XCTAssertEqual(level.pitch, 0, accuracy: 1e-6); XCTAssertEqual(level.roll, 0, accuracy: 1e-6)
        // Avant levé de 8° : la gravité recule vers l'arrière de la voiture.
        let climb = -(up * cos(8 * Double.pi / 180) + forward * sin(8 * Double.pi / 180))
        let a = try XCTUnwrap(Tilt(gravity: climb, flat: flat, screenRight: right))
        XCTAssertEqual(a.pitch, 8, accuracy: 1e-6); XCTAssertEqual(a.roll, 0, accuracy: 1e-6)
        // Penchée à droite de 5° : la gravité part vers la droite.
        let lean = flat * cos(5 * Double.pi / 180) + right * sin(5 * Double.pi / 180)
        let b = try XCTUnwrap(Tilt(gravity: lean, flat: flat, screenRight: right))
        XCTAssertEqual(b.roll, 5, accuracy: 1e-6); XCTAssertEqual(b.pitch, 0, accuracy: 1e-6)
        XCTAssertNil(Tilt(gravity: -flat, flat: flat, screenRight: right), "iPhone retourné")
    }

    func testChargingDoesNotReduceTripEnergy() {
        var trip = Trip(distance: 10, energy: 2, duration: 600)
        for i in 0...60 { trip.add(speed: 0, power: -120, at: Date(timeIntervalSince1970: Double(i))) }
        XCTAssertEqual(trip.energy, 2)
    }

    func testRecentConsumption() {
        func at(_ s: Double) -> Date { Date(timeIntervalSince1970: s) }
        var c = RecentConsumption()
        XCTAssertNil(c.kWhPer100km)
        // 18 kW à 100 km/h = 18 kWh/100 km.
        for i in 0...200 { c.add(speed: 100, power: 18, at: at(Double(i) / 10)) }
        XCTAssertEqual(c.kWhPer100km!, 18, accuracy: 0.001)
        // Après 10 s de récupération, l'ancienne consommation est oubliée.
        for i in 201...303 { c.add(speed: 100, power: -20, at: at(Double(i) / 10)) }
        XCTAssertEqual(c.kWhPer100km!, -20, accuracy: 0.001)
        // À l'arrêt, pas de valeur.
        for i in 304...420 { c.add(speed: 0, power: 1, at: at(Double(i) / 10)) }
        XCTAssertNil(c.kWhPer100km)
        // Liaison coupée : on repart de zéro.
        for i in 421...520 { c.add(speed: 100, power: 18, at: at(Double(i) / 10)) }
        c.add(speed: nil, power: nil, at: at(52.1))
        XCTAssertNil(c.kWhPer100km)
    }

    func testSimulatedTurns() {
        // La distance baisse sans à-coup jusqu'au virage, puis on passe au suivant.
        var last: NextTurn?, seen: [Maneuver] = []
        for t in stride(from: 0.0, to: 90, by: 0.1) {
            let turn = Simulation.nextTurn(at: t)
            if let turn, let last, turn.maneuver == last.maneuver {
                XCTAssertLessThanOrEqual(turn.distance, last.distance + 0.5)
                XCTAssertGreaterThan(turn.distance, last.distance - 5)
            } else if let turn {
                XCTAssertLessThan(last?.distance ?? 0, 5)
                seen.append(turn.maneuver)
            }
            last = turn
        }
        XCTAssertEqual(seen, [.left, .slightRight, .roundabout, .arrive])
        XCTAssertNil(Simulation.nextTurn(at: 70))
        // Une vraie voiture n'en fournit pas.
        XCTAssertNil(Snapshot().turn)
    }

    func testTurnAnnouncement() {
        XCTAssertTrue(NextTurn(.left, distance: 290, road: "").isNear(speed: 0))
        XCTAssertFalse(NextTurn(.left, distance: 500, road: "").isNear(speed: 50))
        XCTAssertTrue(NextTurn(.left, distance: 900, road: "").isNear(speed: 110))
        XCTAssertEqual([5, 84, 420, 980, 1240].map { NextTurn(.left, distance: $0, road: "").distanceText },
                       ["Maintenant", "80 m", "400 m", "1,0 km", "1,2 km"])
    }

    func testArrivalNeedsActiveNavigation() {
        var v = VehicleData()
        v.navDestinationLocationName = "Annecy"; v.navDistanceInMiles = 0; v.navMinutesToArrival = 0
        XCTAssertNil(CarState(v).destination)
        v.navDistanceInMiles = 10
        XCTAssertEqual(CarState(v).destination, "Annecy", "la distance suffit")
        XCTAssertNil(CarState(v).minutesToArrival)
        v.navMinutesToArrival = 12
        XCTAssertEqual(CarState(v).destination, "Annecy")
        XCTAssertEqual(CarState(v).distanceToArrival!, 16.09, accuracy: 0.01)
    }

    func testTripSummary() {
        XCTAssertEqual(Trip(distance: 12.44, energy: 2.13, duration: 1080).summary, "12,4 km · 18 min · 2,1 kWh")    }

    func testNumbers() {
        XCTAssertEqual(Reading.number(-0.3), "0")
        XCTAssertEqual(Reading.number(12.44, 1), "12,4")
        XCTAssertEqual(Reading.minutes(3900), "1 h 05")
    }

    func testSimulationCoversDrivingAndRegen() {
        let states = stride(from: 0.0, to: 180, by: 0.1).map { CarState(Simulation.vehicleData(at: $0)) }
        XCTAssertEqual(states.compactMap(\.speed).max(), 110)
        XCTAssertLessThan(states.compactMap(\.power).min()!, -10)
        XCTAssertGreaterThan(states.compactMap(\.power).max()!, 40)
        XCTAssertTrue(states.contains { $0.alert != nil && $0.speed == 0 })
        XCTAssertFalse(states.contains { $0.alert != nil && $0.speed! > 0 })
        XCTAssertFalse(states.contains { $0.gear == "P" && $0.speed! > 0 })
        XCTAssertTrue(states.contains { $0.gear == "P" && $0.power! < -100 })
    }

    func testSpeedStaysVisibleWhileDriving() {
        var s = CarState(), f = Face.chargeDetails
        s.gear = "D"; s.speed = 0
        XCTAssertEqual(f.center(s, keepsSpeed: true), .speed, "arrêt au feu")
        XCTAssertEqual(f.center(s, keepsSpeed: false), .charge)
        s.gear = "P"
        XCTAssertEqual(f.center(s, keepsSpeed: true), .charge)
        XCTAssertEqual(f.center(CarState(), keepsSpeed: true), .charge)
        f.center = .speed
        XCTAssertEqual(f.center(s, keepsSpeed: true), .speed)
    }

    func testOverspeed() throws {
        var c = DashConfig(), s = CarState(); s.speed = 200
        XCTAssertEqual(c.overspeed(s), .normal, "limitation inconnue")
        s.speedLimit = 110
        func levels(_ speeds: Double...) -> [Level] { speeds.map { s.speed = $0; return c.overspeed(s) } }
        XCTAssertEqual(levels(110, 111, 120, 121), [.normal, .warning, .warning, .critical])
        c.orangeOver = SpeedThreshold(5, .percent); c.redOver = SpeedThreshold(10, .percent)
        XCTAssertEqual(levels(115, 116, 121, 122), [.normal, .warning, .warning, .critical])
        c.redOver.isOn = false
        XCTAssertEqual(levels(180), [.warning])
        c.orangeOver.isOn = false
        XCTAssertEqual(levels(180), [.normal])
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
    }

    func testBentoCardsFillTheScreenWithoutOverlap() {
        for left in SideLayout.allCases { for right in SideLayout.allCases { for gap in Bento.Step.allCases { for strip in [true, false] {
            var f = Face("", left: Side(left), right: Side(right)); f.style = .bento; f.bento.spacing = gap; f.bento.sides = gap
            let b = BentoLayout(f, showsStrip: strip), area = BentoLayout.area.insetBy(dx: -0.01, dy: -0.01)
            var all = f.left.items.indices.map { b.rect(SlotRef(.left, $0)) } + f.right.items.indices.map { b.rect(SlotRef(.right, $0)) }
            for (side, column) in [(f.left, b.left), (f.right, b.right)] { XCTAssertEqual(side.items.isEmpty, column == nil) }
            all += [b.center] + (strip ? [b.strip] : [])
            let rects = all.compactMap { $0 }
            XCTAssertEqual(rects.count, all.count)
            for (i, r) in rects.enumerated() {
                XCTAssertTrue(area.contains(r)); XCTAssertGreaterThan(r.width, 70); XCTAssertGreaterThan(r.height, 50)
                for other in rects[(i + 1)...] { XCTAssertFalse(r.insetBy(dx: 1, dy: 1).intersects(other), "\(left) \(right)") }
            }
            XCTAssertEqual(rects.map(\.maxY).max()!, BentoLayout.area.maxY, accuracy: 0.01)
        } } } }
        // Un virage annoncé d'un côté vide y trouve sa place.
        XCTAssertNotNil(BentoLayout(.bentoFocus, showsStrip: false, turnSide: .left).left)
    }

    func testFreeStylesKeepEverythingOnScreen() {
        let screen = CGRect(x: 68, y: 20, width: 864, height: 420)
        for style in FaceStyle.allCases where style.isFree { for count in style.counts { for place in StyleOptions.Place.allCases { for ring in RingItem.allCases {
            var f = Face.daily; f.style = style; f.options.count = count; f.options.place = place; f.ring = ring
            XCTAssertEqual(f.textCount, count)
            let l = StyleLayout(f), rects = l.cells + [l.center] + [l.guide, l.map].compactMap { $0 }
            XCTAssertEqual(l.cells.count, count)
            for (i, r) in rects.enumerated() {
                XCTAssertTrue(screen.contains(r), "\(style) \(count) \(r)")
                for other in rects[(i + 1)...] { XCTAssertFalse(r.insetBy(dx: 1, dy: 1).intersects(other), "\(style) \(count)") }
                if let gauge = l.gauge { XCTAssertFalse(r.insetBy(dx: 1, dy: 1).intersects(gauge), "\(style) \(count)") }
            }
            if let turn = l.turn {
                for (i, cell) in l.cells.enumerated() where turn.intersects(cell.insetBy(dx: 1, dy: 1)) { XCTAssertTrue(l.covered.contains(i)) }
                XCTAssertFalse(turn.insetBy(dx: 1, dy: 1).intersects(l.center), "\(style)")
            }
            XCTAssertTrue(StyleLayout(f, focused: true).cells.isEmpty)
        } } } }
    }

    func testTransitionIsSaved() throws {
        XCTAssertEqual(DashConfig.decode(Data(#"{"version":3}"#.utf8)).transition, .slide)
        var c = DashConfig(); c.transition = .fade
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)).transition, .fade)
    }

    func testFacesCanBeMovedAndDuplicatedInPlace() {
        var c = DashConfig()
        let old = c.faces.map(\.id)
        for name in ["A", "B", "C"] { var f = Face.daily; f.name = name; _ = c.add(copyOf: f) }
        for id in old { c.remove(.face(id)) }
        let names = { (c: DashConfig) in c.faces.map(\.name).joined() }
        c.move(c.faces[0].id, to: 2); XCTAssertEqual(names(c), "BCA")
        c.move(c.faces[2].id, to: 0); XCTAssertEqual(names(c), "ABC")
        c.move(c.faces[1].id, to: 3); c.move(UUID(), to: 0); XCTAssertEqual(names(c), "ABC", "hors limites, inconnu")
        _ = c.add(copyOf: c.faces[0], after: .face(c.faces[0].id)); XCTAssertEqual(names(c), "AA 2BC")
        _ = c.add(copyOf: c.faces[0], after: .parked); XCTAssertEqual(names(c), "AA 2BCA 3")
    }

    func testFacesCanBeDisabled() throws {
        var c = DashConfig()
        let p = c.faces.map { Page.face($0.id) }
        XCTAssertEqual(p.count, 3)
        c.setEnabled(false, p[1])
        XCTAssertEqual(c.enabledFaces.map { Page.face($0.id) }, [p[0], p[2]]); XCTAssertEqual(c.faces.count, 3)
        XCTAssertEqual(c.enabledPage(near: p[2]), p[2]); XCTAssertNotEqual(c.enabledPage(near: p[1]), p[1])
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
        c.setEnabled(false, p[0]); c.setEnabled(false, p[2])
        XCTAssertFalse(c.canDisable(p[2])); XCTAssertEqual(c.enabledFaces.count, 1, "la dernière reste activée")
        XCTAssertEqual(c.enabledPage(near: p[0]), p[2])
        let copy = c.add(copyOf: c[p[1]], after: p[1]); XCTAssertTrue(c[copy].isEnabled); c.remove(copy)
        c.remove(p[2]); XCTAssertEqual(c.enabledFaces.count, 1, "supprimer la seule activée en réactive une")
        c.setEnabled(true, p[0]); c.setEnabled(true, p[1]); XCTAssertEqual(c.enabledFaces.count, 2)
    }

    func testLoopCanBeTurnedOff() throws {
        var c = DashConfig()
        let a = Page.face(UUID()), b = Page.face(UUID()), all = [Page.parked, a, b]
        XCTAssertEqual(c.neighbour(of: a, in: all, step: 1), b)
        XCTAssertEqual(c.neighbour(of: b, in: all, step: 1), .parked); XCTAssertEqual(c.neighbour(of: .parked, in: all, step: -1), b)
        XCTAssertNil(c.neighbour(of: a, in: [a], step: 1))
        c.loopsPages = false
        XCTAssertNil(c.neighbour(of: b, in: all, step: 1)); XCTAssertNil(c.neighbour(of: .parked, in: all, step: -1))
        XCTAssertEqual(c.neighbour(of: b, in: all, step: -1), a)
        XCTAssertFalse(DashConfig.decode(try JSONEncoder().encode(c)).loopsPages)
        XCTAssertTrue(DashConfig.decode(Data(#"{"version":3}"#.utf8)).loopsPages)
    }

    func testTextInfos() throws {
        for f in Face.models { XCTAssertTrue(f.texts.allSatisfy { $0.sizes.contains(.text) }, f.name) }
        var f = Face.poster
        f.set(.battery, at: SlotRef(.text, 0))
        XCTAssertEqual(f.texts[0], .battery); XCTAssertEqual(f.texts[1], .nextTurn, "échange de place")
        f.set(.car, at: SlotRef(.text, 0)); XCTAssertEqual(f.texts[0], .battery, "ne tient pas en une valeur")
        XCTAssertTrue(f.swap(SlotRef(.text, 0), SlotRef(.text, 2))); XCTAssertEqual(f.texts[2], .battery)
        f.options.count = 5; f.style = .halo; XCTAssertEqual(f.textCount, 4)
        f.options.panel = .pink; f.options.isSoft = true
        XCTAssertEqual(try JSONDecoder().decode(Face.self, from: JSONEncoder().encode(f)), f)
    }

    func testBentoIsSavedAndOldFacesStayClassic() throws {
        var f = Face.bentoDaily; f.bento.corners = .large; f.bento.strip = .trip
        let data = try JSONEncoder().encode(f)
        XCTAssertEqual(try JSONDecoder().decode(Face.self, from: data), f)
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json["bento"] = nil; json["style"] = nil
        let old = try JSONDecoder().decode(Face.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.style, .classic); XCTAssertEqual(old.left, f.left)
        var target = Face.daily; let id = target.id
        target.apply(f)
        XCTAssertEqual(target.style, .bento); XCTAssertEqual(target.id, id); XCTAssertTrue(target.hasSameContent(as: f))
    }

    func testOldOverspeedSettingIsKept() {
        func read(_ old: String) -> DashConfig { DashConfig.decode(Data(#"{"version":3,"overspeed":"\#(old)"}"#.utf8)) }
        XCTAssertFalse(read("off").orangeOver.isOn)
        XCTAssertEqual(read("exact").orangeOver, SpeedThreshold(0)); XCTAssertEqual(read("exact").redOver, SpeedThreshold(10))
        XCTAssertEqual(read("plus10").orangeOver, SpeedThreshold(10)); XCTAssertEqual(read("plus10").redOver, SpeedThreshold(15))
    }

    func testTurnStaysAnnouncedWhenSlowing() {
        var a = TurnAnnouncer(), s = CarState()
        s.gear = "D"; s.speed = 110
        XCTAssertNil(a.update(NextTurn(.right, distance: 950, road: "A"), s, lead: 30))
        XCTAssertNotNil(a.update(NextTurn(.right, distance: 900, road: "A"), s, lead: 30))
        s.speed = 40
        XCTAssertNotNil(a.update(NextTurn(.right, distance: 600, road: "A"), s, lead: 30))
        XCTAssertNil(a.update(NextTurn(.left, distance: 600, road: "B"), s, lead: 30))
        s.gear = "P"
        XCTAssertNil(a.update(NextTurn(.left, distance: 50, road: "B"), s, lead: 30))
        XCTAssertEqual([900, 300, 201, 200, 100, 16, 5].map { NextTurn(.left, distance: $0, road: "").bars }, [3, 3, 3, 2, 1, 1, 0])
    }

    func testJourney() {
        var j = Journey(), s = CarState()
        XCTAssertNil(j.fraction)
        s.destination = "A"; s.distanceToArrival = 40; j.update(s)
        XCTAssertEqual(j.fraction!, 0)
        s.distanceToArrival = 10; j.update(s)
        XCTAssertEqual(j.fraction!, 0.75, accuracy: 1e-9)
        s.distanceToArrival = 50; j.update(s)
        XCTAssertEqual(j.fraction!, 0)
        s.destination = "B"; s.distanceToArrival = 20; j.update(s)
        XCTAssertEqual(j.fraction!, 0)
        s.distanceToArrival = nil; j.update(s)
        XCTAssertNil(j.fraction)
    }

    func testTrend() {
        var trend = ConsumptionTrend()
        var time = 0.0
        func run(_ seconds: Int, _ speed: Double, _ power: Double) {
            for _ in 0..<seconds { trend.add(speed: speed, power: power, at: Date(timeIntervalSince1970: time)); time += 1 }
        }
        run(301, 100, 30)
        XCTAssertEqual(trend.average(minutes: 5)!, 30, accuracy: 0.01)
        XCTAssertEqual(trend.points(minutes: 5).count, 30)
        run(600, 0, -100) // une charge ne compte pas
        XCTAssertEqual(trend.average(minutes: 5)!, 30, accuracy: 0.01)
        run(130, 100, 10)
        XCTAssertEqual(trend.average(minutes: 2)!, 10, accuracy: 0.5)
        run(3000, 100, 10)
        XCTAssertEqual(trend.points(minutes: 15).count, 90)
    }

    func testChargeCurveCoversWholeSession() {
        var c = ChargeSession(), s = CarState()
        for i in 0...3600 { s.power = -(100 - Double(i) / 60); c.add(s, at: Date(timeIntervalSince1970: Double(i))) }
        XCTAssertLessThanOrEqual(c.curve.count, 120)
        XCTAssertGreaterThan(c.curve.count, 50)
        XCTAssertEqual(c.curve.first!, 100, accuracy: 0.1)
        XCTAssertEqual(c.curve.last!, 40, accuracy: 2)
        s.power = -60; s.soc = 40; s.capacity = 75
        XCTAssertEqual(ChargeSession.end(at: 60, s, from: Date(timeIntervalSince1970: 0))!.timeIntervalSince1970, 900, accuracy: 0.01)
    }

    func testMigrationToVersion3() throws {
        func json(_ c: DashConfig, _ change: (inout [String: Any]) -> Void) throws -> Data {
            var o = try JSONSerialization.jsonObject(with: JSONEncoder().encode(c)) as! [String: Any]
            change(&o)
            return try JSONSerialization.data(withJSONObject: o)
        }
        var old = DashConfig(); old.charging.apply(.chargeDetails)
        // Écran de charge jamais modifié : remplacé une fois. Choisi ensuite exprès : gardé.
        XCTAssertEqual(DashConfig.decode(try json(old) { $0["version"] = nil }).charging.center, .chargeLevel)
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(old)).charging.center, .charge)
        old.charging.set(.pedal, at: SlotRef(.arc, 0))
        XCTAssertEqual(DashConfig.decode(try json(old) { $0["version"] = nil }).charging.center, .charge)
        let off = DashConfig.decode(try json(DashConfig()) { $0["turnPlace"] = nil; $0["showsTurns"] = false; $0["chargeTarget"] = 7 })
        XCTAssertEqual(off.turnPlace, .hidden)
        XCTAssertEqual(off.chargeTarget, 80)
    }

    func testNewSettingsRoundTrip() throws {
        var c = DashConfig()
        c.keepsSpeed = false; c.orangeOver = SpeedThreshold(7, .percent); c.turnPlace = .right; c.turnLead = .late
        c.chargeTarget = 95; c.trendMinutes = 15
        c.parked.tiles = .outline; c.parked.arcStyle = .hidden; c.parked.ring = .none
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
        var s = Snapshot(); s.chargeTarget = 95
        XCTAssertEqual(Complication.chargeEnd.title(s), "95 % à")
    }

    func testAssist() throws {
        var c = DashConfig(), s = CarState()
        s.gear = "D"; s.autopilot = 3
        XCTAssertEqual(c.assist(s), .auto)
        s.autopilot = 2; XCTAssertNil(c.assist(s))
        c.setCode(2, .cruise, true); XCTAssertEqual(c.assist(s), .cruise)
        // Un code change de camp, il n'est jamais dans les deux.
        c.setCode(2, .auto, true); XCTAssertEqual(c.assist(s), .auto); XCTAssertEqual(c.cruiseCodes, [])
        c.setCode(2, .cruise, false); XCTAssertEqual(c.assist(s), .auto)
        c.setCode(2, .auto, false); XCTAssertNil(c.assist(s))
        s.autopilot = 3; s.gear = "P"; XCTAssertNil(c.assist(s))
        c.setCode(6, .cruise, true); c.cruiseEffect[.lane] = true; c.cruiseEffect[.road] = true; c.cruiseEffect.flames = .large
        XCTAssertEqual(c.cruiseEffect.shapes, [.contour, .road, .lane])
        c.cruiseEffect[.contour] = false; XCTAssertFalse(c.cruiseEffect[.contour]); XCTAssertTrue(c.cruiseEffect[.lane])
        c.autoEffect.fill = .neon; c.autoEffect[.waves] = true; c.autoEffect[.trail] = true;
        XCTAssertEqual(c.autoEffect.decors, [.trail, .waves])
        c.handsFirst[.wave] = true; c.handsUrgent[.digits] = true; c.handsUrgent.strength = .large; c.autoEffect.isDashed = true; c.assistWarns = false
        c.parked.showsAssist = false
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
        XCTAssertEqual(try JSONDecoder().decode(AssistEffect.self, from: Data("{}".utf8)), AssistEffect([.contour], .blue))
        let e = AssistEffect([.contour], .blue)
        XCTAssertFalse(e.touchesDigits); XCTAssertFalse(e.isEmpty); XCTAssertTrue(AssistEffect([], .blue).isEmpty)
        XCTAssertTrue(AssistEffect([], .rainbow, flames: .small).touchesDigits)
        XCTAssertLessThan(e.rate(speed: 30), e.rate(speed: 110)); XCTAssertGreaterThan(e.rate(speed: 0), 0)
    }

    /// Garde-fou : aucune fonction d'action ne doit revenir dans la bibliothèque embarquée.
    func testLibraryStaysReadOnly() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/S3XYCommander").standardized
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in ["tryAction", "TeslaAction", "ActionBuild", "sendRawCommand"] {
                XCTAssertFalse(text.contains(word), "\(word) dans \(file.lastPathComponent)")
            }
        }
    }

    func testDestinationAloneIsATrip() {
        XCTAssertFalse(CarState(VehicleData()).knowsNavigation)
        var v = VehicleData()
        v.navDestinationLatitude = 0; v.navDestinationLongitude = 0
        XCTAssertNil(CarState(v).destinationPoint)
        XCTAssertTrue(CarState(v).knowsNavigation)
        v.navDestinationLatitude = 45.9; v.navDestinationLongitude = 6.12
        XCTAssertEqual(CarState(v).destinationPoint!.latitude, 45.9, accuracy: 0.001)
        v.navMinutesToArrival = 0; v.navDistanceInMiles = 0
        XCTAssertNil(CarState(v).destinationPoint, "trajet terminé")
    }

    func testTrunksAndWipers() {
        var v = VehicleData()
        v.doorFrontLeft = .closed; v.frunk = .closed
        XCTAssertFalse(CarState(v).knowsTrunks)
        v.trunk = .open
        XCTAssertTrue(CarState(v).knowsTrunks)
        XCTAssertEqual(CarState(v).openings, [.trunk])
        XCTAssertNil(CarState(v).wiperSpeed); XCTAssertNil(CarState(v).lamps)
        v.wiperSpeed = 0
        XCTAssertNil(CarState(v).lamps)
        v.wiperSpeed = 2
        XCTAssertEqual(CarState(v).lamps, [.rain])
    }

    func testBlankSlots() {
        XCTAssertEqual(Complication.choices(.small).first, .blank)
        var side = Side(.threeWide, [.power, .clock, .arrival])
        side.set(.blank, at: 0); side.set(.blank, at: 2)
        XCTAssertEqual(side.items, [.blank, .clock, .blank], "plusieurs vides, sans échange")
        side.change(to: .oneWide)
        XCTAssertEqual(side.items, [.clock], "une info passe avant un vide")
        side.change(to: .twoWide)
        XCTAssertFalse(side.items.contains(.blank))
        var face = Face.daily
        face.set(.blank, at: SlotRef(.arc, 0)); face.set(.blank, at: SlotRef(.arc, 1))
        XCTAssertEqual(face.arcs, [.blank, .blank, .regenMax, .pedal])
        XCTAssertEqual(try JSONDecoder().decode(Face.self, from: JSONEncoder().encode(face)), face)
    }

    func testPeaks() throws {
        var peaks = Peaks(), s = CarState()
        peaks.add(s)
        XCTAssertNil(peaks[.power])
        for (p, t) in [(40.0, 20.0), (180, 24), (-60, 22)] { s.power = p; s.cellTemp = t; peaks.add(s) }
        XCTAssertEqual(peaks[.power], .init(low: -60, high: 180))
        XCTAssertEqual(peaks[.cells], .init(low: 20, high: 24))
        XCTAssertEqual(try JSONDecoder().decode(Peaks.self, from: JSONEncoder().encode(peaks)), peaks)
        peaks.reset([.power])
        XCTAssertNil(peaks[.power]); XCTAssertNotNil(peaks[.cells])
        s.power = 12; peaks.add(s)
        XCTAssertEqual(peaks[.power], .init(low: 0, high: 12))
        s.gear = "P"; s.power = -121; peaks.add(s)
        XCTAssertEqual(peaks[.power], .init(low: 0, high: 12), "une charge n'est pas de la récupération")
        XCTAssertTrue(Complication.peakPower.resetsOnTap); XCTAssertFalse(Complication.power.resetsOnTap)
    }

    func testMapsSettingIsOffByDefaultAndSaved() throws {
        var c = DashConfig()
        XCTAssertFalse(c.usesMaps); XCTAssertFalse(c.peaksFollowTrip)
        c.usesMaps = true; c.peaksFollowTrip = true
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
    }

    /// 1 km vers le nord, à droite 500 m, puis un rond-point et 300 m.
    private func sampleRoute() -> RouteGuide {
        let k = 111_195.0, lat = 45.0, x = k * cos(lat * .pi / 180)
        func p(_ e: Double, _ n: Double) -> GeoPoint { GeoPoint(lat + n / k, 6 + e / x) }
        return RouteGuide([RouteStep("", [p(0, 0)]), RouteStep("Continuez sur N 12", [p(0, 0), p(0, 1000)]),
                           RouteStep("Tournez à droite sur Rue de la Gare", [p(0, 1000), p(500, 1000)]),
                           RouteStep("Au rond-point, prenez la deuxième sortie sur D 91", [p(500, 1000), p(500, 1300)]),
                           RouteStep("Préparez-vous à vous garer", [p(500, 1300)])])!
    }

    func testRouteGuide() {
        var guide = sampleRoute()
        let k = 111_195.0, x = k * cos(45.0 * .pi / 180)
        func at(_ e: Double, _ n: Double) -> NextTurn? { guide.update(GeoPoint(45 + n / k, 6 + e / x)) }
        var turn = at(4, 200)
        XCTAssertEqual(turn?.maneuver, .right); XCTAssertEqual(turn?.road, "Rue de la Gare")
        XCTAssertEqual(turn!.distance, 800, accuracy: 2); XCTAssertEqual(guide.deviation, 4, accuracy: 0.5)
        turn = at(100, 1000)
        XCTAssertEqual(turn?.maneuver, .roundabout); XCTAssertEqual(turn?.road, "2e sortie · D 91")
        XCTAssertEqual(turn!.distance, 400, accuracy: 2)
        turn = at(500, 1100)
        XCTAssertEqual(turn?.maneuver, .arrive); XCTAssertEqual(turn!.distance, 200, accuracy: 2)
        _ = at(900, 1300)
        XCTAssertGreaterThan(guide.deviation, 300)
        XCTAssertNil(RouteGuide([]))
    }

    func testRouteAhead() {
        let guide = sampleRoute(), a = guide.ahead(at: 600)
        XCTAssertEqual(a.turns.map(\.maneuver), [.right, .roundabout, .arrive])
        XCTAssertEqual(a.turns[1].distance - a.turns[0].distance, 500, accuracy: 2)
        XCTAssertEqual(a.road, "N 12"); XCTAssertEqual(guide.ahead(at: 1200).road, "Rue de la Gare")
        // La voiture est à l'origine, la route devant, le virage part à droite.
        XCTAssertEqual(a.path[0].x, 0, accuracy: 0.1); XCTAssertEqual(a.path[0].y, 0, accuracy: 0.1)
        XCTAssertEqual(a.spots[0].x, 0, accuracy: 1); XCTAssertEqual(a.spots[0].y, 400, accuracy: 1)
        XCTAssertEqual(a.spots[1].x, 500, accuracy: 1); XCTAssertEqual(a.spots[1].y, 400, accuracy: 1)
        XCTAssertLessThan(a.travelled[0].y, -190)
        // Après le virage, le dessin a tourné avec la voiture.
        let b = guide.ahead(at: 1200)
        XCTAssertEqual(b.spots[0].x, 0, accuracy: 1); XCTAssertEqual(b.spots[0].y, 300, accuracy: 1)
        XCTAssertEqual(guide.ahead(at: 99_999).turns.map(\.maneuver), [.arrive])
        for (text, street) in [("Continuez sur N 12 vers Rouen", "N 12"), ("Restez sur 300 m", ""), ("Tournez à gauche", "")] {
            XCTAssertEqual(RouteGuide.street(text), street)
        }
        // La simulation annonce la même chose par ses deux chemins.
        for t in stride(from: 0.0, to: 55.5, by: 0.5) {
            let turn = Simulation.nextTurn(at: t)!, first = Simulation.ahead(at: t)!.turns[0]
            if turn.distance > 6 { XCTAssertEqual(first.maneuver, turn.maneuver, "\(t)"); XCTAssertEqual(first.distance, turn.distance, accuracy: 6, "\(t)") }
        }
        XCTAssertNil(Simulation.ahead(at: 70))
    }

    func testTurnDistanceAndCity() throws {
        XCTAssertTrue(Complication.turnDistance.sizes.contains(.small))
        var s = Snapshot()
        XCTAssertEqual(Complication.turnDistance.reading(s).value, Reading.missing)
        s.turn = NextTurn(.left, distance: 252, road: "")
        var r = Complication.turnDistance.reading(s)
        XCTAssertEqual(r.value, "250"); XCTAssertEqual(r.unit, "m"); XCTAssertEqual(r.fraction!, 0.252, accuracy: 0.001)
        XCTAssertEqual(Complication.turnDistance.title(s), "À gauche")
        s.config.turnGauge = 300
        r = Complication.turnDistance.reading(s)
        XCTAssertEqual(r.fraction!, 0.84, accuracy: 0.001)
        s.turn?.distance = 1240
        XCTAssertEqual(Complication.turnDistance.reading(s).unit, "km"); XCTAssertEqual(Complication.turnDistance.reading(s).fraction, 1)

        var c = DashConfig()
        c.turnGauge = 500
        let page = c.add(copyOf: .city)
        c[page].options.reach = .far; c[page].options.following = 1; c[page].options.showsPath = false
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)), c)
        XCTAssertTrue(c.usesLocation); XCTAssertFalse(DashConfig().usesLocation)
        XCTAssertNil(StyleLayout(c[page]).map)
        XCTAssertEqual(StyleOptions.Reach.auto.meters(next: 100), 200); XCTAssertEqual(StyleOptions.Reach.auto.meters(next: 3000), 1000)
    }

    /// Phrases réellement renvoyées par Plans.
    func testMapsInstructions() {
        let cases: [(String, Double, Maneuver?, String)] = [
            ("Sortez du rond-point sur Avenue Foch", 0, .roundabout, "Avenue Foch"),
            ("Au rond-point, prenez la quatrième sortie sur Route de Suresnes", 0, .roundabout, "4e sortie · Route de Suresnes"),
            ("Prenez la sortie 4 sur D 91 vers Versailles-Château", 12, .slightRight, "Sortie 4 · D 91 vers Versailles-Château"),
            ("Restez à gauche sur Avenue Édouard Vaillant vers Pont de Sèvres", 0, .slightLeft, "Avenue Édouard Vaillant vers Pont de Sèvres"),
            ("Continuez sur N 12 vers Rouen", 3, nil, "N 12 vers Rouen"),
            ("Tournez à gauche", 0, .left, ""), ("Vous arriverez à destination", 0, .arrive, ""), ("", 90, nil, ""),
        ]
        for (text, angle, maneuver, road) in cases {
            XCTAssertEqual(Maneuver(instruction: text, angle: angle), maneuver, text)
            XCTAssertEqual(RouteGuide.road(text), road, text)
        }
    }

    // MARK: - Équilibre, récupération, freins, couple, liquide, Autopilot, borne, son, altitude

    func testExtraValuesFromTheCar() {
        var v = VehicleData()
        v.cellMaxVoltage = 2027; v.cellMinVoltage = 2022; v.cellMaxTempC = 33; v.cellMinTempC = 31
        v.regenTotal = 2_000_000; v.dischargeTotal = 10_000_000
        v.brakeTempFrontLeft = 6; v.brakeTempRearRight = 11
        v.tempBatteryInlet = 127; v.tempInletTarget = 120
        v.frontTorque = -100; v.rearTorque = -200; v.rearRightTorque = -100
        v.mediaAudioVolume = 0; v.mediaAudioVolumeMax = 0; v.mediaNowPlayingDurationSec = 0; v.mediaNowPlayingElapsedSec = 0
        var now = Snapshot(); now.state = CarState(v)
        XCTAssertEqual(now.state.cellSpread!, 10, accuracy: 0.01); XCTAssertEqual(now.state.cellTempSpread, 2)
        XCTAssertEqual(Complication.cellBalance.reading(now).value, "10")
        XCTAssertEqual(now.lifetimeRegenShare!, 20, accuracy: 1e-9)
        XCTAssertEqual(now.brakes?.hottest, 11); XCTAssertNil(now.brakes?.frontRight)
        XCTAssertEqual(now.coolantBattery, 31.75); XCTAssertEqual(now.coolantTarget, 30)
        XCTAssertEqual(now.frontShare, 0.25); XCTAssertEqual(Complication.torqueSplit.reading(now).value, "25/75")
        // Des zéros à la place du son : rien reçu, pas « volume 0 ».
        XCTAssertEqual(Complication.volume.reading(now).value, Reading.missing)
        XCTAssertEqual(Complication.songProgress.reading(now).value, Reading.missing)
        for item in Complication.allCases { XCTAssertFalse(item.reading(Snapshot()).value.contains("nan"), item.title) }
    }

    func testScalesAreAdjustableAndSaved() throws {
        var now = Snapshot(); now.state.brakes = Wheels(6, 7, 8, 9); now.state.frontTorque = 10; now.state.rearTorque = 30
        now.config.setScale(.brakes, 5); now.config.setScale(.torque, 2)
        XCTAssertEqual(now.brakes?.rearRight, 45); XCTAssertEqual(now.rearTorque, 60); XCTAssertEqual(now.frontShare, 0.25)
        now.config.regenInPercent = true; now.config.handsOnEarly = true; now.config.compassStyle = .both
        now.config.climbFollowsTrip = false; now.config.notesRawValues = false; now.config.handsOnBanner = false
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(now.config)), now.config)
        now.config.setScale(.brakes, 1); XCTAssertNil(now.config.scales["brakes"])
        now.config.scales["coolant"] = 77; XCTAssertEqual(now.config.scale(.coolant), 0.25)
        now.config.alerts = [AlertRule(.brakes, 8), AlertRule(.brakes, 9, critical: true)]
        XCTAssertEqual([7, 8, 9].map { now.brakeLevel($0) }, [.normal, .warning, .critical])
    }

    func testTripRegen() {
        var trip = Trip(); let start = Date(timeIntervalSince1970: 0)
        for i in 0...360 { trip.add(speed: 50, power: i <= 180 ? 20 : -10, at: start + Double(i)) }
        XCTAssertEqual(trip.regen, 0.5, accuracy: 0.01); XCTAssertEqual(trip.energy, 0.5, accuracy: 0.01)
        var now = Snapshot(); now.trip = trip
        XCTAssertEqual(now.tripRegenShare!, 50, accuracy: 1)
        // Une charge à l'arrêt n'est pas de la récupération.
        for i in 361...400 { trip.add(speed: 0, power: -100, at: start + Double(i)) }
        XCTAssertLessThan(trip.regen, 0.52)
    }

    func testHandsOnOnlyWhileDriving() {
        var now = Snapshot(); now.state.handsOnRaw = 3; now.state.speed = 0
        XCTAssertNil(now.handsOnMessage)
        now.state.speed = 90
        XCTAssertEqual(now.handsOnLevel, .warning); XCTAssertNotNil(now.handsOnMessage)
        now.state.handsOnRaw = 4; XCTAssertEqual(now.level(.handsOn), .critical)
        now.state.handsOnRaw = 2; XCTAssertNil(now.handsOnMessage)
        now.config.handsOnEarly = true; XCTAssertNotNil(now.handsOnMessage)
        for raw in [0, 1, 7, 8, 15] { now.state.handsOnRaw = raw; XCTAssertNil(now.handsOnMessage, "\(raw)") }
        XCTAssertNil(now.state.handsOn)
    }

    func testFastChargeOnlyWhileCharging() {
        var now = Snapshot(); now.state.chargerVolts = 14; now.state.chargerAmps = 14; now.state.gear = "P"; now.state.power = 0.4
        XCTAssertNil(now.chargerVolts)
        now.state.power = -100; now.state.chargerVolts = 400; now.state.chargerAmps = 250
        XCTAssertEqual(Complication.fastCharge.reading(now).value, "400 V · 250 A")
    }

    func testClimbAndHeading() throws {
        var climb = Climb()
        for h in [100.0, 102, 98, 103, 110, 130, 127, 120] { climb.add(h) }
        XCTAssertEqual(climb.up, 30); XCTAssertEqual(climb.down, 10)
        climb.pause(); climb.add(900); XCTAssertEqual(climb.up, 30)
        XCTAssertEqual(try JSONDecoder().decode(Climb.self, from: JSONEncoder().encode(climb)), climb)
        XCTAssertEqual([0, 44, 90, 200, 315, 350, -45].map { Place(heading: $0).direction }, ["N", "NE", "E", "S", "NO", "N", "NO"])
        var config = DashConfig(); XCTAssertFalse(config.usesLocation)
        config.parked.left = Side(.oneWide, [.climb]); XCTAssertTrue(config.usesLocation)
    }

    func testRawNotes() {
        var notes = RawNotes(), s = CarState(); let start = Date(timeIntervalSince1970: 0)
        s.speed = 0; s.gear = "P"; XCTAssertNil(notes.update(s, at: start))
        s.speed = 80; s.gear = "D"; s.power = 12; s.autopilot = 2; s.destination = "Annecy"
        let text = notes.update(s, at: start)!
        XCTAssertTrue(text.contains("Autopilot 2")); XCTAssertFalse(text.contains("Annecy"))
        XCTAssertNil(notes.update(s, at: start + 60))
        s.autopilot = 3; XCTAssertNotNil(notes.update(s, at: start + 61)); XCTAssertNil(notes.update(s, at: start + 62))
        s.power = 120; XCTAssertNotNil(notes.update(s, at: start + 95)); XCTAssertNil(notes.update(s, at: start + 100))
        s.power = 12; XCTAssertNotNil(notes.update(s, at: start + 220))
        var total = 0; for i in 0..<200 where notes.update(s, at: start + 1000 + Double(i) * 200) != nil { total += 1 }
        XCTAssertLessThanOrEqual(total, RawNotes.limit)
    }

    // MARK: Coins, navigation au centre, recherche

    func testCorners() throws {
        var f = Face.daily
        let left = SlotRef(.corner, 0), right = SlotRef(.corner, 1)
        XCTAssertEqual(f.corners, [.blank, .blank])
        f.set(.turnDistance, at: left); f.set(.tilt, at: right)
        XCTAssertEqual(f.corners, [.turnDistance, .tilt])
        f.set(.tilt, at: left)
        XCTAssertEqual(f.corners, [.tilt, .turnDistance], "déjà en face : échange")
        f.set(.car, at: left)
        XCTAssertEqual(f.corners[0], .tilt, "la voiture ne tient pas dans un coin")
        XCTAssertTrue(f.swap(right, SlotRef(.arc, 0)))
        XCTAssertEqual(f.corners[1], .battery); XCTAssertEqual(f.arcs[0], .turnDistance)
        XCTAssertFalse(f.canSwap(left, SlotRef(.arc, 0)), "l'inclinaison n'a pas de forme ronde")
        f.cornerStyle = .round; f.center = .navigation; f.navigation.when = .near; f.navigation.showsRoad = false
        XCTAssertEqual(try JSONDecoder().decode(Face.self, from: JSONEncoder().encode(f)), f)
        var copy = Face.minimal
        copy.apply(f)
        XCTAssertTrue(copy.hasSameContent(as: f))
        for model in Face.models { XCTAssertTrue(model.corners.allSatisfy { $0.sizes.contains(.corner) }, model.name) }
    }

    func testOldTiltBecomesACorner() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Face.daily)) as! [String: Any]
        json["corners"] = nil; json["cornerStyle"] = nil; json["navigation"] = nil
        for (old, expected) in [("left", [Complication.tilt, .blank]), ("right", [.blank, .tilt]), ("hidden", [.blank, .blank])] {
            json["tilt"] = old
            let f = try JSONDecoder().decode(Face.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertEqual(f.corners, expected); XCTAssertEqual(f.navigation, CenterNavigation())
        }
    }

    func testCenterNavigation() {
        var f = Face.daily, now = Snapshot()
        f.center = .navigation
        now.state.gear = "D"; now.state.speed = 90
        XCTAssertEqual(f.center(now), .speed, "pas de virage")
        now.turn = NextTurn(.left, distance: 4000, road: "A7")
        XCTAssertEqual(f.center(now), .navigation, "reste au centre en roulant")
        f.navigation.when = .near
        XCTAssertEqual(f.center(now), .speed, "encore loin")
        now.announced = now.turn
        XCTAssertEqual(f.center(now), .navigation)
        f.center = .trip
        XCTAssertEqual(f.center(now), .speed)
    }

    func testCornerLocation() {
        var f = Face.minimal
        f.set(.altitude, at: SlotRef(.corner, 0))
        XCTAssertTrue(f.usesLocation)
        f.cornerStyle = .hidden
        XCTAssertFalse(f.usesLocation)
    }

    func testSearch() {
        func found(_ query: String) -> [Complication] { Complication.allCases.filter { $0.matches(query) } }
        XCTAssertEqual(found("").count, Complication.allCases.count)
        XCTAssertTrue(found("changement de direction").contains(.turnDistance))
        XCTAssertTrue(found("DISTANCE vir").contains(.turnDistance))
        XCTAssertEqual(found("denivele"), [.climb], "sans accent")
        XCTAssertTrue(found("temperature").contains(.coolant))
        XCTAssertTrue(found("heure d’arrivée").contains(.arrivalTime), "apostrophe du clavier")
        XCTAssertTrue(found("zzz").isEmpty)
    }

    func testOldColoredDigits() throws {
        func effect(_ json: String) throws -> AssistEffect { try JSONDecoder().decode(AssistEffect.self, from: Data(json.utf8)) }
        XCTAssertEqual(try effect(#"{"colorsDigits":true}"#).fill, .colors)
        XCTAssertEqual(try effect(#"{"colorsDigits":false}"#).fill, .none)
        XCTAssertEqual(try effect(#"{"fill":"neon"}"#).fill, .neon)
        XCTAssertTrue(AssistEffect([], .blue, decors: [.aurora]).touchesDigits)
    }

    func testHandsEffect() {
        var c = DashConfig()
        XCTAssertNil(c.hands(.normal))
        XCTAssertEqual(c.hands(.warning), c.handsFirst); XCTAssertEqual(c.hands(.critical), c.handsUrgent)
        c.handsUrgent[.edges] = true
        XCTAssertFalse(c.handsUrgent.draws(.edges), "le plein écran remplace le reste"); XCTAssertTrue(c.handsUrgent.draws(.full))
        c.handsUrgent[.full] = false
        XCTAssertTrue(c.handsUrgent.draws(.edges))
        c.handsFirst = HandsEffect([]); XCTAssertNil(c.hands(.warning))
        for pace in Bento.Step.allCases { XCTAssertLessThan(HandsEffect([.edges], pace: pace).beats, 2.5) }
    }

    func testTheme() throws {
        var c = DashConfig()
        XCTAssertEqual(c.theme.theme, .none); XCTAssertTrue(c.theme.cast.isEmpty)
        c.theme.theme = .elements; c.theme[.drop] = false; c.theme.driving = .hidden; c.theme.size = .large
        XCTAssertEqual(c.theme.cast, [.ember, .moss])
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)).theme, c.theme)
        c.theme[.drop] = true; XCTAssertEqual(c.theme.cast, Theme.elements.cast)
        // Un thème inconnu, venu d'une version plus récente, ne fait pas perdre le reste.
        let odd = DashConfig.decode(Data(#"{"theme":{"theme":"futur","pace":"large"},"chargeTarget":90}"#.utf8))
        XCTAssertEqual(odd.theme.theme, .none); XCTAssertEqual(odd.theme.pace, .large); XCTAssertEqual(odd.chargeTarget, 90)
        XCTAssertEqual(Set(Theme.allCases.flatMap(\.cast)).count, ThemeCharacter.allCases.count, "chacun a un seul thème")
    }

    func testCustomTheme() throws {
        var c = DashConfig()
        c.theme.theme = .custom
        XCTAssertEqual(c.theme.effects, .none, "aucun effet tant qu'il n'est pas choisi")
        c.theme.borrowed = .ink
        XCTAssertEqual(c.theme.effects, .ink)
        c.theme.borrowed = .custom
        XCTAssertEqual(c.theme.effects, .none)
        var one = ThemePicture(id: UUID(), name: "Robot")
        one.gesture = .spin; one.size = .small; one.isMirrored = true
        c.theme.pictures = [one, ThemePicture(id: UUID(), name: "Fusée")]
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)).theme, c.theme)
        // Un geste inconnu, venu d'une version plus récente, ne fait pas perdre l'image.
        let odd = DashConfig.decode(Data(#"{"theme":{"theme":"custom","pictures":[{"id":"AAAAAAAA-0000-4000-8000-000000000001","name":"Robot","gesture":"futur"}]}}"#.utf8))
        XCTAssertEqual(odd.theme.pictures.map(\.name), ["Robot"]); XCTAssertEqual(odd.theme.pictures.first?.gesture, .hop)
        c.theme.theme = .storm; c.theme.showsEffects = false
        XCTAssertEqual(c.theme.effects, .none)
    }

    func testRoundaboutExit() {
        XCTAssertEqual(NextTurn(.roundabout, distance: 80, road: "2e sortie · D 91").exit, 2)
        XCTAssertEqual(NextTurn(.roundabout, distance: 80, road: "1re sortie").title, "1re sortie")
        XCTAssertNil(NextTurn(.roundabout, distance: 80, road: "Avenue Foch").exit)
        XCTAssertEqual(NextTurn(.roundabout, distance: 80, road: "").title, "Rond-point")
        XCTAssertNil(NextTurn(.slightRight, distance: 80, road: "Sortie 14").exit)
        for text in ["prenez la 3e sortie", "prenez la 3ème sortie", "prenez la troisième sortie"] {
            XCTAssertEqual(RouteGuide.road("Au rond-point, \(text) sur D 5"), "3e sortie · D 5", text)
        }
        var now = Snapshot()
        now.turn = NextTurn(.roundabout, distance: 80, road: "2e sortie")
        XCTAssertEqual(Complication.turnDistance.title(now), "2e sortie")
    }

    func testEveryMinMax() {
        // Chaque valeur suivie a sa complication, et une seule.
        let items = Complication.allCases.filter { $0.peak != nil }
        XCTAssertEqual(items.compactMap(\.peak).count, PeakMetric.allCases.count)
        XCTAssertEqual(Set(items.compactMap(\.peak)), Set(PeakMetric.allCases))
        for item in items {
            XCTAssertTrue(item.resetsOnTap); XCTAssertEqual(item.sizes, [.wide, .large])
            XCTAssertTrue(item.matches("max"), item.title)
        }
        XCTAssertTrue(Complication.peakAltitude.usesLocation)

        var now = Snapshot()
        for (soc, altitude, phone) in [(64.0, 600.0, 80.0), (61, 720, 75), (62, 650, 90)] {
            now.state.soc = soc; now.place = Place(altitude: altitude); now.phone = PhoneBattery(level: phone, isPlugged: false)
            now.updatePeaks()
        }
        XCTAssertEqual(now.peaks[.battery], .init(low: 61, high: 64))
        XCTAssertEqual(now.peaks[.altitude], .init(low: 600, high: 720))
        XCTAssertEqual(now.peaks[.phone], .init(low: 75, high: 90))
        XCTAssertNil(now.peaks[.chargePower])
        now.state.gear = "P"; now.state.power = -121; now.updatePeaks()
        XCTAssertEqual(now.peaks[.chargePower]?.high, 121); XCTAssertFalse(PeakMetric.chargePower.hasLow)
    }

    func testPhoneBattery() {
        var now = Snapshot()
        XCTAssertEqual(Complication.phone.reading(now).value, Reading.missing)
        now.phone = PhoneBattery(level: 15, isPlugged: false)
        XCTAssertEqual(Complication.phone.reading(now).value, "15")
        XCTAssertEqual(Complication.phone.title(now), "Batterie iPhone"); XCTAssertEqual(now.phone?.status, "Débranché")
        XCTAssertEqual(now.level(.phone), .normal)
        now.config.alerts.append(AlertRule(.phone, 20))
        XCTAssertEqual(now.level(.phone), .warning); XCTAssertEqual(now.level(.battery), .normal)
        now.phone = PhoneBattery(level: 60, isPlugged: true)
        XCTAssertEqual(Complication.phone.title(now), "iPhone ⚡︎"); XCTAssertEqual(now.level(.phone), .normal)
        XCTAssertEqual(PhoneBattery(level: 100, isPlugged: true).status, "Chargé")
        for size in [ComplicationSize.small, .wide, .large, .text, .corner] { XCTAssertTrue(Complication.fitting(size).contains(.phone)) }
    }

    func testPowerMax() throws {
        var now = Snapshot(), s = CarState()
        XCTAssertEqual(Complication.power.title(now), "Puissance")
        s.power = 135; now.peaks.add(s); s.power = 20; now.peaks.add(s)
        XCTAssertEqual(now.powerMax, 135); XCTAssertEqual(Complication.power.title(now), "Puiss. · max 135")
        now.config.showsPowerMax = false
        XCTAssertNil(now.powerMax)
        XCTAssertFalse(DashConfig.decode(try JSONEncoder().encode(now.config)).showsPowerMax)
    }

    func testWeather() throws {
        XCTAssertEqual(Weather(code: 0, isDay: false, wind: 5)?.title, "Nuit claire")
        XCTAssertEqual(Weather(code: 82, isDay: true, wind: 55)?.title, "Pluie, vent fort")
        XCTAssertNil(Weather(code: 12, isDay: true, wind: 0), "code inconnu")
        let json = Data(#"{"latitude":48.9,"current":{"time":"2026-12-28T21:15","weather_code":73,"is_day":0,"wind_speed_10m":8.6}}"#.utf8)
        XCTAssertEqual(Weather(json: json), Weather(.snow, amount: 0.7, isDay: false, wind: 8.6))
        XCTAssertNil(Weather(json: Data("erreur".utf8)))
        // Seule une position arrondie part.
        XCTAssertEqual(Weather.request(GeoPoint(45.7643, 4.8357)).absoluteString,
                       "https://api.open-meteo.com/v1/forecast?latitude=45.8&longitude=4.8&current=weather_code,is_day,wind_speed_10m")
        var c = DashConfig()
        XCTAssertFalse(c.weather.isOn, "jamais sans accord")
        c.weather.isOn = true; c.weather[.rain] = false
        XCTAssertEqual(c.weather.effects(Weather(.rain, wind: 60)), [.wind])
        XCTAssertEqual(DashConfig.decode(try JSONEncoder().encode(c)).weather, c.weather)
    }
}
