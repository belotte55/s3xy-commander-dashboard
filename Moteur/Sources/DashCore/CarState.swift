import Foundation
import S3XYCommander

/// Ce que le tableau de bord affiche, en unités lisibles. `nil` : donnée pas encore reçue.
public struct CarState: Equatable, Sendable {
    public enum Signal: Equatable, Sendable { case off, dark, lit }

    public var speed: Double?
    public var gear: String?
    /// Positif quand la voiture consomme, négatif quand elle récupère.
    public var power: Double?
    public var pedal: Double?
    public var left = Signal.off
    public var right = Signal.off

    /// À confirmer dans la voiture.
    public var blindLeft = false
    public var blindRight = false
    /// km/h, à confirmer dans la voiture.
    public var speedLimit: Int?

    public var soc: Double?
    public var range: Double?
    public var regenMax: Double?
    public var packVolts: Double?
    public var auxVolts: Double?
    public var usableEnergy: Double?
    public var capacity: Double?
    public var health: Double?

    public var cellTemp: Double?
    public var rearMotorTemp: Double?
    public var frontMotorTemp: Double?
    public var outsideTemp: Double?

    public var minutesToArrival: Double?
    public var energyAtArrival: Double?
    public var destination: String?
    public var destinationPoint: GeoPoint?
    /// Faux tant que la voiture n'a envoyé aucune donnée de navigation.
    public var knowsNavigation = false
    /// km
    public var distanceToArrival: Double?
    /// min
    public var trafficDelay: Double?

    public var openings: Set<Opening> = []
    public var knowsOpenings = false
    /// Faux si l'état d'un des deux coffres manque : ne pas annoncer que tout est fermé.
    public var knowsTrunks = false
    /// Vitesse des essuie-glaces, à confirmer dans la voiture. Le Commander ne transmet pas le capteur de pluie.
    public var wiperSpeed: Int?
    public var locked: Bool?

    /// kW que la batterie peut fournir.
    public var maxDischarge: Double?
    /// À confirmer dans la voiture : non nul pendant le chauffage de la batterie.
    public var heating: Bool?
    /// kWh chargés depuis l'origine, sur prise et sur borne rapide.
    public var acTotal: Double?
    public var dcTotal: Double?
    /// Feux allumés ; `nil` tant que la voiture n'a rien transmis.
    public var lamps: Set<Lamp>?
    public var lampSwitch: LampSwitch?
    public var lowBeam: Bool?

    /// Équilibre de la batterie : cellule la plus froide, et tensions extrêmes.
    public var cellTempMin: Double?
    public var cellVoltsMax: Double?
    public var cellVoltsMin: Double?
    /// kWh rendus par la récupération et fournis par la batterie depuis l'origine.
    public var regenTotal: Double?
    public var dischargeTotal: Double?
    public var handsOnRaw: Int?
    public var handsOn: HandsOn? { HandsOn(handsOnRaw.map(UInt32.init)) }
    /// Nombres bruts, échelle à confirmer : l'affichage passe par `Snapshot`, qui applique `CarScale`.
    public var brakes: Wheels?
    public var coolantMotor: Double?
    public var coolantBattery: Double?
    public var coolantTarget: Double?
    public var frontTorque: Double?
    public var rearTorque: Double?
    public var chargerVolts: Double?
    public var chargerAmps: Double?
    public var autopilot: Int?
    public var followDistance: Int?
    public var fan: Int?
    public var volume: Int?
    public var volumeMax: Int?
    /// s
    public var songDuration: Double?
    public var songElapsed: Double?
    public var media: Media?
    public var climate = Climate()

    public struct Media: Equatable, Sendable {
        public var title: String
        public var artist: String
        public var source: String
        public var isPlaying: Bool
    }

    /// Niveaux de 0 à 3. `nil` : pas reçu.
    public struct Climate: Equatable, Sendable {
        public var isOn: Bool?
        public var defrost: Bool?
        public var frontLeft: Int?, frontRight: Int?
        public var rearLeft: Int?, rearCenter: Int?, rearRight: Int?
        public var coolLeft: Int?, coolRight: Int?
        public init() {}
    }

    public init() {}

    public init(_ v: VehicleData) {
        speed = v.speedKmh.map(Double.init)
        switch v.gear {
        case .park: gear = "P"
        case .reverse: gear = "R"
        case .neutral: gear = "N"
        case .drive: gear = "D"
        case nil: gear = nil
        }
        power = v.batteryPowerKw.map { -$0 }
        pedal = v.accelPedalPercent.map(Double.init)
        left = Self.signal(v.turnSignalLeft, raw: v.turnSignalLeftRaw)
        right = Self.signal(v.turnSignalRight, raw: v.turnSignalRightRaw)

        blindLeft = v.autopilotBlindSpotRearLeft == .warning
        blindRight = v.autopilotBlindSpotRearRight == .warning
        // Une limite plausible est un multiple de 5 ; le reste veut dire « inconnue ».
        speedLimit = v.autopilotSpeedLimit.map(Int.init).flatMap { (5...150).contains($0) && $0 % 5 == 0 ? $0 : nil }

        soc = v.socPercent.map(Double.init)
        range = v.rangeKm
        regenMax = v.maxRegenPowerKw
        packVolts = v.batteryVolts
        auxVolts = v.lowBusVolts
        usableEnergy = v.usableEnergyKwh
        capacity = v.nominalFullPackNowKwh
        if let now = v.nominalFullPackNowKwh, let new = v.nominalFullPackNewKwh, new > 0 {
            health = now / new * 100
        }

        cellTemp = v.cellMaxTempC.map(Double.init)
        rearMotorTemp = v.tempRearStatorC.map(Double.init)
        frontMotorTemp = v.tempFrontStatorC.map(Double.init)
        outsideTemp = v.outsideTempC.map(Double.init)

        // Sans navigation active, la voiture envoie 0.
        minutesToArrival = v.navMinutesToArrival.map(Double.init).flatMap { $0 > 0 ? $0 : nil }
        let miles = v.navDistanceInMiles.map(Double.init), place = v.navDestinationLocationName ?? ""
        let point = GeoPoint(known: v.navDestinationLatitude, v.navDestinationLongitude)
        knowsNavigation = v.navMinutesToArrival != nil || miles != nil || v.navDestinationLocationName != nil || v.navDestinationLatitude != nil
        // Le temps peut arriver après le reste, ou manquer : la distance suffit. Sans aucun des deux, la destination seule.
        let hasTrip = minutesToArrival != nil || (miles ?? 0) > 0
            || (v.navMinutesToArrival == nil && miles == nil && (point != nil || !place.isEmpty))
        if hasTrip {
            energyAtArrival = v.navEnergyAtArrival.map(Double.init)
            destinationPoint = point
            destination = place.isEmpty ? nil : place
            distanceToArrival = miles.map { $0 * 1.609344 }
            trafficDelay = v.navTrafficMinutesDelay.map(Double.init)
        }

        maxDischarge = v.maxDischargePowerKw
        heating = v.batteryHeatingState.map { $0 != 0 }
        acTotal = v.acChargeTotalKwh
        dcTotal = v.dcChargeTotalKwh
        lowBeam = v.lightsLowBeam.map { $0 != 0 }
        let lights: [(Lamp, UInt32?)] = [
            (.daytime, v.lightsDrl), (.parking, v.lightsPark), (.low, v.lightsLowBeam), (.high, v.lightsHighBeam),
            (.fogFront, v.lightsFogFront), (.fogRear, v.lightsFogRear),
        ]
        if lights.contains(where: { $0.1 != nil }) {
            lamps = Set(lights.compactMap { ($0.1 ?? 0) != 0 ? $0.0 : nil })
        }
        wiperSpeed = v.wiperSpeed.map(Int.init)
        if (wiperSpeed ?? 0) > 0 { lamps = (lamps ?? []).union([.rain]) }
        switch v.autoLights {
        case 0: lampSwitch = .auto
        case 1: lampSwitch = .on
        case 3: lampSwitch = .off
        default: break
        }

        func text(_ values: String?...) -> String { values.compactMap { $0 }.first { !$0.isEmpty } ?? "" }
        let title = text(v.mediaNowPlayingTitle, v.mediaNowPlayingStation)
        let artist = text(v.mediaNowPlayingArtist, v.mediaNowPlayingAlbum)
        if v.mediaPlaybackStatus != .stopped, !(title + artist).isEmpty {
            media = Media(title: title.isEmpty ? artist : title, artist: title.isEmpty ? "" : artist,
                          source: text(v.mediaNowPlayingSourceString, v.mediaNowPlayingStation, v.mediaA2dpSourceName),
                          isPlaying: v.mediaPlaybackStatus == .playing)
        }

        cellTempMin = v.cellMinTempC.map(Double.init)
        cellVoltsMax = v.cellMaxVolts; cellVoltsMin = v.cellMinVolts
        regenTotal = v.regenTotalKwh; dischargeTotal = v.dischargeTotalKwh
        handsOnRaw = v.autopilotHandsOnState.map(Int.init)
        let wheels = [v.brakeTempFrontLeft, v.brakeTempFrontRight, v.brakeTempRearLeft, v.brakeTempRearRight].map { $0.map(Double.init) }
        if wheels.contains(where: { $0 != nil }) { brakes = Wheels(wheels[0], wheels[1], wheels[2], wheels[3]) }
        coolantMotor = v.tempPtInlet.map(Double.init); coolantBattery = v.tempBatteryInlet.map(Double.init)
        coolantTarget = v.tempInletTarget.map(Double.init)
        frontTorque = v.frontTorque.map(Double.init)
        // Deux moteurs à l'arrière sur les Plaid.
        rearTorque = v.rearTorque.map { Double($0) + Double(v.rearRightTorque ?? 0) }
        chargerVolts = v.chargingDcVoltage.map(Double.init); chargerAmps = v.chargingDcCurrent.map(Double.init)
        autopilot = v.autopilotCurrentState.map(Int.init); followDistance = v.autopilotFollowDistance.map(Int.init)
        fan = v.climateFanSpeed.map(Int.init)
        // La voiture envoie 0 quand elle ne transmet pas ces valeurs : ne pas l'afficher comme une mesure.
        if let top = v.mediaAudioVolumeMax, top > 0 { volumeMax = Int(top); volume = v.mediaAudioVolume.map(Int.init) }
        if let length = v.mediaNowPlayingDurationSec, length > 0 {
            songDuration = Double(length)
            songElapsed = v.mediaNowPlayingElapsedSec.map { min(Double(length), max(0, Double($0))) }
        }

        climate.isOn = v.climateHvacOn.map { $0 != 0 }
        climate.defrost = v.climateDefogDefrost.map { $0 != 0 }
        func level(_ v: UInt32?) -> Int? { v.flatMap { $0 <= 3 ? Int($0) : nil } }
        climate.frontLeft = level(v.climateHeatedSeatsFL); climate.frontRight = level(v.climateHeatedSeatsFR)
        climate.rearLeft = level(v.climateHeatedSeatsRL); climate.rearCenter = level(v.climateHeatedSeatsRC)
        climate.rearRight = level(v.climateHeatedSeatsRR)
        climate.coolLeft = level(v.climateSeatCoolingFL); climate.coolRight = level(v.climateSeatCoolingFR)

        let latches: [(Opening, LatchStatus?)] = [
            (.frontLeft, v.doorFrontLeft), (.frontRight, v.doorFrontRight),
            (.rearLeft, v.doorRearLeft), (.rearRight, v.doorRearRight),
            (.frunk, v.frunk), (.trunk, v.trunk),
        ]
        knowsOpenings = latches.contains { $0.1 != nil }
        knowsTrunks = v.frunk != nil && v.trunk != nil
        openings = Set(latches.compactMap { $0.1 == .open || $0.1 == .ajar ? $0.0 : nil })
        locked = v.carLocked.map { $0 == 1 }
    }

    /// Le Commander alterne 2 (allumé) et 1 (éteint) au rythme du clignotant.
    private static func signal(_ value: TurnSignalStatus?, raw: UInt32?) -> Signal {
        guard value == .on else { return .off }
        return raw == 1 ? .dark : .lit
    }

    /// Les valeurs qui n'ont plus de sens une fois la liaison muette ou coupée.
    public var withoutLiveValues: CarState {
        var s = self
        s.speed = nil; s.power = nil; s.pedal = nil; s.gear = nil
        s.left = .off; s.right = .off
        s.blindLeft = false; s.blindRight = false; s.speedLimit = nil
        s.handsOnRaw = nil; s.autopilot = nil; s.frontTorque = nil; s.rearTorque = nil; s.chargerVolts = nil; s.chargerAmps = nil
        return s
    }

    public var alert: String? {
        guard let first = Opening.allCases.first(where: openings.contains) else { return nil }
        return openings.count == 1 ? first.alert : "\(openings.count) ouvrants ouverts"
    }
}

public enum Opening: CaseIterable, Sendable {
    case frontLeft, frontRight, rearLeft, rearRight, frunk, trunk

    /// Tient sous le dessin de la voiture.
    public var short: String {
        switch self {
        case .frontLeft: return "Porte av. gauche"
        case .frontRight: return "Porte av. droite"
        case .rearLeft: return "Porte arr. gauche"
        case .rearRight: return "Porte arr. droite"
        case .frunk: return "Coffre av. ouvert"
        case .trunk: return "Coffre arr. ouvert"
        }
    }

    var alert: String {
        switch self {
        case .frontLeft: return "Porte avant gauche ouverte"
        case .frontRight: return "Porte avant droite ouverte"
        case .rearLeft: return "Porte arrière gauche ouverte"
        case .rearRight: return "Porte arrière droite ouverte"
        case .frunk: return "Coffre avant ouvert"
        case .trunk: return "Coffre arrière ouvert"
        }
    }
}
