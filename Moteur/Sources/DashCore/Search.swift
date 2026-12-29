import Foundation

public extension Complication {
    /// Mots qu'on peut taper sans qu'ils soient dans le titre.
    var keywords: String {
        switch self {
        case .battery, .batteryDetail: return "charge niveau pourcentage soc énergie"
        case .range: return "km restants batterie distance"
        case .realRange: return "autonomie km restants batterie distance"
        case .pedal: return "accélérateur"
        case .regenMax: return "régénération récupération freinage"
        case .cells: return "batterie température"
        case .rearMotor: return "arrière température"
        case .frontMotor: return "avant température"
        case .outside: return "température dehors météo"
        case .auxVolts: return "auxiliaire 12 V volts tension"
        case .power, .powerCurve: return "kW courbe"
        case .packVolts: return "volts batterie"
        case .consumption, .trend, .per100: return "consommation énergie moyenne kWh/100"
        case .clock: return "horloge montre"
        case .arrival, .arrivalTime: return "navigation trajet temps ETA destination"
        case .journey: return "navigation trajet arrivée destination"
        case .distanceLeft: return "navigation trajet distance arrivée destination km"
        case .nextTurn: return "navigation changement de direction flèche rue sortie distance route"
        case .turnDistance: return "navigation avant prochain changement de direction flèche sortie"
        case .trip: return "distance durée énergie"
        case .car: return "portes coffre ouvertures"
        case .charge, .chargePower, .chargeCurve: return "kW recharge borne"
        case .chargeTo80, .chargeEnd: return "charge recharge fin durée"
        case .chargeAdded: return "charge recharge kWh"
        case .batteryPrep: return "batterie préparation préchauffage température borne"
        case .powerAvailable: return "puissance disponible kW"
        case .fastCharge: return "charge supercharger volts ampères"
        case .tilt: return "pente roulis tangage niveau"
        case .media, .songProgress: return "musique média chanson titre artiste"
        case .volume: return "musique son média"
        case .climate: return "température intérieure habitacle chauffage"
        case .fan: return "climatisation"
        case .gforce: return "force G"
        case .cost: return "prix argent euros"
        case .month: return "historique mois"
        case .lamps: return "phares éclairage clignotants"
        case .wipers: return "pluie"
        case .peakPower, .peakSpeed, .peakRearMotor, .peakFrontMotor, .peakCells, .peakOutside, .peakPackVolts, .peakAuxVolts,
             .peakBattery, .peakRange, .peakRealRange, .peakRegenMax, .peakPowerAvailable, .peakChargePower, .peakPer100, .peakCellSpread, .peakBrakes, .peakCoolant, .peakAltitude, .peakPhone, .peaks:
            return "record extrême maximum minimum"
        case .cellBalance: return "batterie équilibre millivolts"
        case .regenTrip, .regenLifetime: return "récupération régénération freinage énergie"
        case .handsOn: return "conduite auto autopilot"
        case .autopilot: return "conduite auto régulateur FSD"
        case .brakes: return "température disques"
        case .torqueSplit: return "avant arrière moteur transmission"
        case .coolant: return "température refroidissement"
        case .phone: return "téléphone charge niveau pourcentage portable"
        case .altitude: return "GPS montagne hauteur"
        case .climb: return "GPS montagne altitude montée"
        case .compass: return "GPS cap nord direction"
        case .blank: return "aucune rien"
        }
    }

    /// Chaque mot tapé doit se trouver dans le titre, l'unité ou les mots associés. Sans accents ni majuscules.
    func matches(_ query: String) -> Bool {
        func plain(_ text: String) -> String {
            text.replacingOccurrences(of: "’", with: "'").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
        }
        let text = plain("\(title) \(shortTitle) \(keywords)")
        return plain(query).split(separator: " ").allSatisfy { text.contains($0) }
    }
}
