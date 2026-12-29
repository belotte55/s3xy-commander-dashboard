import Foundation

/// Famille d'information : décide de la couleur en mode « Couleurs par type ».
public enum Family: Sendable { case energy, power, temperature, trip }

/// Une donnée prête à afficher.
public struct Reading: Equatable, Sendable {
    public var value: String
    public var unit: String
    /// 0 à 1 pour les jauges, `nil` si la donnée manque ou n'a pas d'échelle.
    public var fraction: Double?

    public static let missing = "—"

    init(text: String?) { value = text ?? Self.missing; unit = "" }

    init(_ value: Double?, _ unit: String, digits: Int = 0, scale: ClosedRange<Double>? = nil) {
        self.unit = unit
        guard let value, value.isFinite else { self.value = Self.missing; return }
        self.value = Self.number(value, digits)
        if let scale {
            fraction = min(1, max(0, (value - scale.lowerBound) / (scale.upperBound - scale.lowerBound)))
        }
    }

    public static func number(_ value: Double, _ digits: Int = 0) -> String {
        // Évite « -0 ».
        let factor = pow(10, Double(digits))
        let rounded = (value * factor).rounded() / factor
        return (rounded == 0 ? 0 : rounded).formatted(
            .number.precision(.fractionLength(digits)).grouping(.never).locale(Locale(identifier: "fr_FR")))
    }

    /// « 3:07 »
    public static func clock(_ seconds: Double) -> String {
        "\(Int(seconds) / 60):\(String(format: "%02d", Int(seconds) % 60))"
    }

    public static func minutes(_ seconds: Double) -> String {
        let total = Int(seconds / 60)
        return total < 60 ? "\(total) min" : "\(total / 60) h \(String(format: "%02d", total % 60))"
    }
}

public extension Complication {
    var title: String {
        switch self {
        case .battery: return "Batterie"
        case .range: return "Autonomie"
        case .pedal: return "Pédale"
        case .regenMax: return "Régén. max"
        case .cells: return "Cellules"
        case .rearMotor: return "Moteur arr."
        case .frontMotor: return "Moteur av."
        case .outside: return "Extérieur"
        case .auxVolts: return "Batterie aux."
        case .power: return "Puissance"
        case .packVolts: return "Tension"
        case .consumption: return "Conso moy."
        case .clock: return "Heure"
        case .arrival: return "Arrivée"
        case .trip: return "Trajet"
        case .car: return "Voiture"
        case .batteryDetail: return "Batterie"
        case .powerCurve: return "Puissance"
        case .charge: return "Charge"
        case .chargePower: return "Charge"
        case .chargeTo80: return "Temps restant"
        case .tilt: return "Inclinaison"
        case .per100: return "kWh/100"
        case .nextTurn: return "Prochain virage"
        case .journey: return "Avancement"
        case .trend: return "Conso récente"
        case .chargeAdded: return "Énergie ajoutée"
        case .chargeCurve: return "Courbe de charge"
        case .chargeEnd: return "Heure de fin"
        case .realRange: return "Auton. réelle"
        case .batteryPrep: return "Prépa. charge"
        case .powerAvailable: return "Puiss. dispo"
        case .media: return "Musique"
        case .climate: return "Climatisation"
        case .gforce: return "Accélération"
        case .cost: return "Coût du trajet"
        case .month: return "30 jours"
        case .lamps: return "Feux"
        case .wipers: return "Essuie-glaces"
        case .peakPower, .peakSpeed, .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .peakPackVolts, .peakAuxVolts,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakPowerAvailable, .peakChargePower, .peakPer100, .peakCellSpread, .peakBrakes, .peakCoolant, .peakAltitude, .peakPhone:
            return "\(peak!.title) \(peak!.hasLow ? "min/max" : "max")"
        case .peaks: return "Records min/max"
        case .cellBalance: return "Écart cellules"
        case .regenTrip: return "Récupéré"
        case .regenLifetime: return "Récup. totale"
        case .handsOn: return "Mains volant"
        case .autopilot: return "Autopilot"
        case .brakes: return "Freins"
        case .torqueSplit: return "Couple av./arr."
        case .coolant: return "Liquide batterie"
        case .fastCharge: return "Borne rapide"
        case .fan: return "Ventilation"
        case .volume: return "Volume"
        case .songProgress: return "Morceau"
        case .altitude: return "Altitude"
        case .climb: return "Dénivelé"
        case .compass: return "Boussole"
        case .turnDistance: return "Distance virage"
        case .arrivalTime: return "Heure d'arrivée"
        case .distanceLeft: return "Reste à faire"
        case .phone: return "Batterie iPhone"
        case .blank: return "Vide"
        }
    }

    /// Titre à l'écran, avec l'objectif de charge choisi.
    func title(_ snapshot: Snapshot) -> String {
        switch self {
        case .chargeTo80: return "\(snapshot.chargeTarget) % dans"
        case .chargeEnd: return "\(snapshot.chargeTarget) % à"
        case .power:
            guard let high = snapshot.powerMax else { return title }
            return "Puiss. · max \(Reading.number(high))"
        // La distance seule ne dit pas quoi faire.
        case .turnDistance: return snapshot.turn?.title ?? title
        case .phone: return snapshot.phone?.isPlugged == true ? "iPhone ⚡︎" : title
        default: return title
        }
    }

    /// Titre assez court pour une complication ronde.
    var shortTitle: String {
        switch self {
        case .battery: return "Batt."
        case .range: return "Auton."
        case .regenMax: return "Régén."
        case .rearMotor: return "Mot. arr."
        case .frontMotor: return "Mot. av."
        case .outside: return "Dehors"
        case .auxVolts: return "Aux."
        case .realRange: return "Réelle"
        case .powerAvailable: return "Dispo"
        case .cellBalance: return "Écart"
        case .coolant: return "Liquide"
        case .fan: return "Ventil."
        case .compass: return "Cap"
        case .turnDistance: return "Virage"
        case .distanceLeft: return "Reste"
        case .phone: return "iPhone"
        case .arrivalTime: return "Arrivée"
        case .cost: return "Coût"
        case .nextTurn: return "Virage"
        default: return title
        }
    }

    var family: Family {
        switch self {
        case .battery, .range, .regenMax, .auxVolts, .packVolts, .batteryDetail,
             .charge, .chargePower, .chargeTo80, .chargeAdded, .chargeCurve, .chargeEnd, .realRange, .peakPackVolts, .peakAuxVolts,
             .cellBalance, .regenTrip, .regenLifetime, .fastCharge, .phone,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakChargePower, .peakCellSpread, .peakPhone: return .energy
        case .pedal, .power, .powerCurve, .per100, .trend, .powerAvailable, .gforce, .peakPower, .peakSpeed, .peaks, .torqueSplit, .peakPowerAvailable, .peakPer100: return .power
        case .cells, .rearMotor, .frontMotor, .outside, .batteryPrep, .climate,
             .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .brakes, .coolant, .fan, .peakBrakes, .peakCoolant: return .temperature
        case .consumption, .clock, .arrival, .trip, .car, .tilt, .nextTurn, .journey, .media, .cost, .month, .lamps, .wipers, .handsOn, .autopilot,
             .volume, .songProgress, .altitude, .climb, .compass, .turnDistance, .arrivalTime, .distanceLeft, .peakAltitude, .blank: return .trip
        }
    }

    func reading(_ snapshot: Snapshot) -> Reading {
        let s = snapshot.state, trip = snapshot.trip
        switch self {
        case .battery, .batteryDetail: return Reading(s.soc, "%", scale: 0...100)
        case .range: return Reading(s.range, "km", scale: 0...500)
        case .pedal: return Reading(s.pedal, "%", scale: 0...100)
        case .regenMax: return Reading(s.regenMax, "kW", scale: 0...100)
        case .cells: return Reading(s.cellTemp, "°C", scale: -10...60)
        case .rearMotor: return Reading(s.rearMotorTemp, "°C", scale: -10...150)
        case .frontMotor: return Reading(s.frontMotorTemp, "°C", scale: -10...150)
        case .outside: return Reading(s.outsideTemp, "°C", scale: -20...45)
        case .auxVolts: return Reading(s.auxVolts, "V", digits: 1, scale: 10...16)
        case .power, .powerCurve: return Reading(s.power, "kW")
        case .packVolts: return Reading(s.packVolts, "V", scale: 250...420)
        case .consumption: return Reading(trip.consumption, "kWh/100", digits: 1)
        case .trend: return Reading(snapshot.trend.average(minutes: snapshot.trendMinutes), "kWh/100", digits: 1)
        case .realRange: return Reading(snapshot.realRange, "km", scale: 0...500)
        case .batteryPrep: return Reading(s.cellTemp, "°C", scale: 0...Double(snapshot.config.prepTemp))
        case .powerAvailable: return Reading(s.maxDischarge, "kW", scale: 0...400)
        case .gforce: return Reading(snapshot.g?.total, "g", digits: 2)
        case .cost: return Reading(snapshot.tripCost, snapshot.config.currency.rawValue, digits: 2)
        case .month: return Reading(snapshot.month.distance, "km")
        case .arrival, .journey: return Reading(s.minutesToArrival, "min")
        case .trip: return Reading(trip.distance, "km", digits: 1)
        case .chargeAdded: return Reading(snapshot.charge.energy, "kWh", digits: 1)
        case .charge, .chargePower, .chargeCurve: return Reading(s.power.map { max(0, -$0) }, "kW", scale: 0...150)
        case .chargeTo80: return Reading(ChargeSession.minutes(to: Double(snapshot.chargeTarget), s), "min")
        case .per100: return Reading(snapshot.recent.kWhPer100km, "", digits: 1, scale: 0...40)
        case .cellBalance: return Reading(s.cellSpread, "mV", scale: 0...100)
        case .regenTrip:
            return snapshot.config.regenInPercent ? Reading(snapshot.tripRegenShare, "%") : Reading(trip.regen, "kWh", digits: 1)
        case .regenLifetime:
            return snapshot.config.regenInPercent ? Reading(snapshot.lifetimeRegenShare, "%") : Reading(s.regenTotal, "kWh")
        case .handsOn: return Reading(text: s.handsOn?.title)
        case .autopilot: return Reading(text: s.autopilotTitle)
        case .brakes: return Reading(snapshot.brakes?.hottest, "°C", scale: 0...600)
        case .torqueSplit:
            return Reading(text: snapshot.frontShare.map { "\(Reading.number($0 * 100))/\(Reading.number(100 - ($0 * 100).rounded()))" })
        case .coolant: return Reading(snapshot.coolantBattery, "°C", scale: 0...70)
        case .fastCharge:
            return Reading(text: snapshot.chargerVolts.map { "\(Reading.number($0)) V · \(snapshot.chargerAmps.map { Reading.number($0) } ?? Reading.missing) A" })
        case .fan: return Reading(s.fan.map(Double.init), "", scale: 0...10)
        case .volume:
            guard let volume = s.volume, let top = s.volumeMax else { return Reading(nil, "") }
            return Reading(Double(volume) / Double(top) * 100, "%", scale: 0...100)
        case .songProgress: return Reading(text: s.songElapsed.map(Reading.clock))
        case .altitude: return Reading(snapshot.place?.altitude, "m", scale: 0...3000)
        case .climb: return Reading(snapshot.climb.up, "m")
        case .compass: return Reading(text: snapshot.compassText)
        case .turnDistance:
            guard let turn = snapshot.turn else { return Reading(nil, "") }
            var r = Reading(text: turn.figure.value)
            r.unit = turn.figure.unit
            // Se vide à l'approche.
            r.fraction = min(1, max(0, turn.distance / Double(snapshot.config.turnGauge)))
            return r
        case .arrivalTime:
            return Reading(text: s.minutesToArrival.map { Date().addingTimeInterval($0 * 60).formatted(.dateTime.hour().minute()) })
        case .distanceLeft:
            var r = Reading(s.distanceToArrival, "km", digits: (s.distanceToArrival ?? 100) < 10 ? 1 : 0)
            // Pleine au départ, vide à l'arrivée.
            if r.value != Reading.missing { r.fraction = snapshot.journey.fraction.map { 1 - $0 } }
            return r
        case .phone: return Reading(snapshot.phone?.level, "%", scale: 0...100)
        case .clock, .car, .tilt, .nextTurn, .chargeEnd, .media, .climate, .lamps, .wipers, .peaks, .blank: return Reading(nil, "")
        case .peakPower, .peakSpeed, .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .peakPackVolts, .peakAuxVolts,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakPowerAvailable, .peakChargePower, .peakPer100, .peakCellSpread, .peakBrakes, .peakCoolant, .peakAltitude, .peakPhone:
            return Reading(peak!.value(snapshot), peak!.unit, digits: peak!.digits)
        }
    }
}

public enum Level: Sendable { case normal, warning, critical }

/// Échelle progressive de l'anneau : les faibles puissances y prennent plus de place.
public enum PowerScale {
    public static let maxUse = 250.0
    public static let maxRegen = 90.0
    public static func fraction(_ power: Double) -> Double {
        min(1, abs(power) / (power < 0 ? maxRegen : maxUse)).squareRoot()
    }
}
