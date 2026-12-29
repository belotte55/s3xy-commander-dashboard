import Foundation
import S3XYCommander

/// Conduite inventée. Elle produit les mêmes données brutes que le Commander,
/// pour passer par le même chemin d'affichage que la vraie voiture.
public enum Simulation {
    public static let cycle = 90.0

    private static let profile: [(t: Double, v: Double)] = [
        (0, 0), (8, 0), (15, 50), (21, 50), (30, 110), (44, 110), (56, 0), (90, 0),
    ]

    public static func speed(at time: Double) -> Double {
        let t = time.truncatingRemainder(dividingBy: cycle)
        for (a, b) in zip(profile, profile.dropFirst()) where t <= b.t {
            let u = (t - a.t) / (b.t - a.t)
            return a.v + (b.v - a.v) * u * u * (3 - 2 * u)
        }
        return 0
    }

    /// kW, positif en consommation, pour une voiture d'environ 1,9 t.
    public static func power(at time: Double) -> Double {
        let t = time.truncatingRemainder(dividingBy: cycle)
        // À la borne : montée rapide, puis baisse progressive.
        if t > 68, t < 88 { return -min(125, 110 + (t - 68) * 15) + max(0, t - 69) * 1.2 }
        let v = speed(at: time) / 3.6
        let a = (speed(at: time + 0.1) - speed(at: time)) / 0.36
        return min(200, max(-72, 1.9 * a * v + 0.15 * v + 0.00042 * v * v * v + 0.4))
    }

    /// Calées sur les clignotants et les ralentissements du profil.
    private static let turns: [(t: Double, maneuver: Maneuver, road: String)] = [
        (21, .left, "Rue de la Gare"), (48, .slightRight, "Sortie 14"),
        (53, .roundabout, "2e sortie"), (56, .arrive, "Borne de recharge"),
    ]

    /// Mètres parcourus entre deux instants du même cycle.
    private static func distance(from a: Double, to b: Double) -> Double {
        let steps = max(1, Int((b - a) * 4)), dt = (b - a) / Double(steps)
        return (0..<steps).reduce(0) { $0 + speed(at: a + (Double($1) + 0.5) * dt) / 3.6 * dt }
    }

    public static func nextTurn(at time: Double) -> NextTurn? {
        let t = time.truncatingRemainder(dividingBy: cycle)
        guard let next = turns.first(where: { t < $0.t }) else { return nil }
        return NextTurn(next.maneuver, distance: distance(from: t, to: next.t), road: next.road)
    }

    /// Tracé inventé, de la même longueur que le parcours, pour passer par le même calcul que Plans.
    private static let guide: RouteGuide? = {
        var here = GeoPoint(45.9, 6.12), heading = 20.0
        func walk(_ length: Double, bend: Double = 0) -> [GeoPoint] {
            let count = max(1, Int(length / 6)), step = length / Double(count)
            return (0..<count).map { _ in
                heading += bend / Double(count)
                let a = heading * .pi / 180, k = 111_195.0
                here = GeoPoint(here.latitude + step * cos(a) / k, here.longitude + step * sin(a) / k / cos(here.latitude * .pi / 180))
                return here
            }
        }
        var last = 0.0
        func leg(_ text: String, to t: Double, turn: Double, bends: [Double]) -> RouteStep {
            let start = here, length = distance(from: last, to: t)
            last = t; heading += turn
            return RouteStep(text, [start] + bends.flatMap { walk(length / Double(bends.count), bend: $0) })
        }
        return RouteGuide([
            leg("Continuez sur Avenue du Lac", to: 21, turn: 0, bends: [0, 14]),
            leg("Tournez à gauche sur Rue de la Gare", to: 48, turn: -80, bends: [0, 35, -20, 0, -30, 25, 10, -15, 0]),
            leg("Prenez la sortie 14", to: 53, turn: 24, bends: [20, 30]),
            leg("Au rond-point, prenez la deuxième sortie", to: 56, turn: 40, bends: [0]),
        ])
    }()

    public static func ahead(at time: Double) -> RouteAhead? {
        let t = time.truncatingRemainder(dividingBy: cycle)
        return t < 56 ? guide?.ahead(at: distance(from: 0, to: t)) : nil
    }

    /// Trajet déjà commencé, pour que l'avancement se voie.
    public static let journey = Journey(destination: "Annecy", start: 52)

    /// Régulateur sur la montée en vitesse, puis conduite auto.
    public static func assist(at time: Double) -> Assist? {
        let t = time.truncatingRemainder(dividingBy: cycle)
        return t > 22 && t <= 31 ? .cruise : t > 31 && t < 46 ? .auto : nil
    }

    public static func tilt(at time: Double) -> Tilt {
        Tilt(pitch: 6 * sin(time / 9), roll: 3 * sin(time / 5))
    }

    /// Accélération cohérente avec le profil de vitesse, et des virages inventés.
    public static func g(at time: Double) -> GForce {
        let v = speed(at: time) / 3.6, a = (speed(at: time + 0.1) - speed(at: time)) / 0.36
        return GForce(forward: a / 9.81, right: v < 1 ? 0 : 0.18 * sin(time / 2.3) * min(1, v / 12))
    }

    /// Altitude et cap inventés ; ils ne bougent que si la voiture roule.
    /// Là où l'iPhone ne donne pas sa batterie, comme dans le simulateur. Branché pendant la recharge.
    public static func phone(at time: Double) -> PhoneBattery {
        let t = time.truncatingRemainder(dividingBy: cycle)
        return PhoneBattery(level: 78, isPlugged: t > 68 && t < 88)
    }

    public static func place(at time: Double) -> Place {
        let part = distance(from: 0, to: time.truncatingRemainder(dividingBy: cycle)) / lap * 2 * .pi
        return Place(altitude: 640 + 45 * sin(part), heading: 300 + 40 * sin(part))
    }
    private static let lap = distance(from: 0, to: cycle)

    /// Historique inventé, pour voir à quoi ressemblent les écrans.
    public static func log(now: Date) -> Logbook {
        let day = 86_400.0
        func trip(_ ago: Double, _ km: Double, _ per100: Double, _ min: Double, _ soc: Double) -> TripRecord {
            let end = now - ago * day
            return TripRecord(start: end - min * 60, end: end, distance: km, energy: km * per100 / 100, duration: min * 60,
                              startSoc: soc, endSoc: (soc - km * per100 / 70).rounded(), outside: 7)
        }
        func charge(_ ago: Double, _ kWh: Double, _ hours: Double, _ soc: Double, _ peak: Double) -> ChargeRecord {
            let end = now - ago * day
            return ChargeRecord(start: end - hours * 3600, end: end, energy: kWh, startSoc: soc,
                                endSoc: (soc + kWh / 0.7).rounded(), peak: peak, isFast: peak > 25)
        }
        return Logbook(trips: [trip(40, 210, 17.8, 135, 90), trip(12, 86.4, 16.9, 62, 80), trip(5, 14.2, 18.3, 21, 71),
                               trip(2, 32.5, 15.1, 38, 66), trip(0.4, 18.6, 15.6, 21, 68)],
                       charges: [charge(39.5, 38.2, 0.5, 38, 148), charge(11.5, 22.4, 3.2, 58, 7.2), charge(1.5, 12.1, 1.8, 61, 7.3)])
    }

    public static func vehicleData(at time: Double) -> VehicleData {
        let t = time.truncatingRemainder(dividingBy: cycle)
        let v = speed(at: time), p = power(at: time)
        let soc = max(5, 64 - time / 90)
        let volts = 365 - p / 12

        var d = VehicleData()
        d.speedKmh = UInt32(v.rounded())
        d.gear = t < 6 || t > 57 ? .park : .drive
        d.accelPedalPercent = v < 0.5 ? 0 : UInt32(min(100, max(0, p * 0.9 + 4)))
        d.batteryVoltage = UInt32(volts * 100)
        d.batteryCurrent = Int32((-p * 1000 / volts * 10).rounded())
        d.socPercent = UInt32(soc.rounded())
        d.rangeMiles = UInt32(soc * 3.1)
        d.maxRegenPower = 7_700
        d.nominalFullPackNew = 788
        d.nominalFullPackNow = 3_713
        d.energyBuffer = 334
        d.nominalRemaining = UInt32((soc / 100 * (74.26 - 3.34) + 3.34) / 0.02)
        d.lowBusVoltage = 1_560
        d.cellMaxTempC = 25; d.cellMinTempC = 24
        d.tempRearStatorC = Int32(48 + max(0, p) / 10)
        d.tempFrontStatorC = 41
        d.outsideTempC = 7
        d.navMinutesToArrival = Float(max(1, 24 - time / 60))
        d.navEnergyAtArrival = 41
        d.navDestinationLocationName = "Annecy"
        d.navDistanceInMiles = Float(max(1, 21 - time / 80))
        d.navTrafficMinutesDelay = 3
        d.carLocked = 0
        d.maxDischargePower = 28_800
        d.batteryHeatingState = t > 58 && t < 72 ? 1 : 0
        d.lightsLowBeam = t > 30 && t < 57 ? 17 : 0
        d.lightsPark = d.lightsLowBeam
        d.lightsDrl = d.lightsLowBeam == 0 && t < 57 ? 17 : 0
        d.lightsHighBeam = t > 40 && t < 47 ? 17 : 0
        d.lightsFogFront = t > 49 && t < 55 ? 17 : 0
        d.lightsFogRear = t > 51 && t < 55 ? 1 : 0
        d.autoLights = 0
        let songs = [("Ligne d'horizon", "Les Exemples"), ("Route de nuit", "Trio Fictif")]
        let song = songs[Int(time / 45) % songs.count]
        d.mediaPlaybackStatus = .playing
        d.mediaNowPlayingTitle = song.0; d.mediaNowPlayingArtist = song.1
        d.mediaNowPlayingSourceString = "Simulation"
        d.climateHvacOn = 1; d.climateDefogDefrost = 0
        d.climateHeatedSeatsFL = 2; d.climateHeatedSeatsFR = 1
        d.climateHeatedSeatsRL = 0; d.climateHeatedSeatsRC = 0; d.climateHeatedSeatsRR = 0
        d.doorFrontLeft = t > 1 && t < 5 ? .open : .closed
        d.doorFrontRight = .closed; d.doorRearLeft = .closed; d.doorRearRight = .closed
        // À la borne : le coffre arrière, puis les deux.
        d.frunk = t > 63 && t < 67 ? .open : .closed; d.trunk = t > 60 && t < 67 ? .open : .closed
        d.cellMaxVoltage = 1_934; d.cellMinVoltage = 1_928
        d.regenTotal = 3_412_000; d.dischargeTotal = 15_870_000
        // Freins qui chauffent dans les ralentissements, puis refroidissent.
        let heat = t < 44 ? 0 : t < 56 ? (t - 44) / 12 : max(0, 1 - (t - 56) / 60)
        d.brakeTempFrontLeft = Int32(95 + 210 * heat); d.brakeTempFrontRight = Int32(98 + 215 * heat)
        d.brakeTempRearLeft = Int32(70 + 120 * heat); d.brakeTempRearRight = Int32(72 + 118 * heat)
        d.tempBatteryInlet = 112; d.tempPtInlet = 138; d.tempInletTarget = t > 58 && t < 72 ? 180 : 120
        let torque = v < 1 ? 0 : p * 1000 / (v / 3.6) * 0.33
        let front = p > 40 ? 0.38 : 0.12
        d.frontTorque = Int32(torque * front); d.rearTorque = Int32(torque * (1 - front))
        d.chargingDcVoltage = t > 68 && t < 88 ? Int32(volts + 4) : 14
        d.chargingDcCurrent = t > 68 && t < 88 ? Int32(-p * 1000 / volts) : 14
        // Autopilot sur la voie rapide, avec un rappel « mains sur le volant ».
        let assisted = t > 31 && t < 46
        d.autopilotCurrentState = assisted ? 3 : t > 15 && t < 56 ? 2 : 1
        d.autopilotFollowDistance = 4
        d.autopilotHandsOnState = !assisted ? 0 : t > 38 && t < 41 ? 3 : t >= 41 && t < 43 ? 4 : 1
        d.climateFanSpeed = 4
        d.mediaAudioVolumeMax = 10; d.mediaAudioVolume = 4
        d.mediaNowPlayingDurationSec = 214; d.mediaNowPlayingElapsedSec = Int32(60 + time.truncatingRemainder(dividingBy: 45))
        d.wiperSpeed = t > 24 && t < 40 ? 2 : 0
        d.autopilotBlindSpotRearLeft = t > 18 && t < 21 ? .warning : .clear
        d.autopilotBlindSpotRearRight = t > 36 && t < 39 ? .warning : .clear
        d.autopilotSpeedLimit = t > 6 && t < 57 ? (t < 22 || t > 48 ? 50 : 110) : 0
        let lit: UInt32 = Int(time * 2.8) % 2 == 0 ? 2 : 1
        let left = t > 17 && t < 21, right = t > 45 && t < 50
        d.turnSignalLeft = left ? .on : .off; d.turnSignalLeftRaw = left ? lit : 0
        d.turnSignalRight = right ? .on : .off; d.turnSignalRightRaw = right ? lit : 0
        return d
    }
}
