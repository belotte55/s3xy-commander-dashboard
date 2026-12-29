import Foundation

/// Ce qu'on peut dessiner d'après la météo.
public enum Sky: String, Codable, CaseIterable, Sendable, Identifiable {
    case clear, clouds, fog, rain, snow, storm, wind
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .clear: return "Soleil ou étoiles"
        case .clouds: return "Nuages"
        case .fog: return "Brouillard"
        case .rain: return "Pluie"
        case .snow: return "Neige"
        case .storm: return "Orage"
        case .wind: return "Vent fort"
        }
    }
}

public struct Weather: Equatable, Sendable {
    public var sky: Sky
    /// 0 à 1 : bruine ou forte averse, ciel voilé ou couvert.
    public var amount: Double
    public var isDay: Bool
    /// km/h
    public var wind: Double

    public init(_ sky: Sky, amount: Double = 0.6, isDay: Bool = true, wind: Double = 10) {
        self.sky = sky; self.amount = amount; self.isDay = isDay; self.wind = wind
    }

    /// Code de l'Organisation météorologique mondiale, tel que le donne Open-Meteo.
    public init?(code: Int, isDay: Bool, wind: Double) {
        let (sky, amount): (Sky, Double)
        switch code {
        case 0, 1: (sky, amount) = (.clear, 1)
        case 2: (sky, amount) = (.clouds, 0.4)
        case 3: (sky, amount) = (.clouds, 1)
        case 45, 48: (sky, amount) = (.fog, 1)
        case 51, 56: (sky, amount) = (.rain, 0.2)
        case 53, 57, 61, 66, 80: (sky, amount) = (.rain, 0.4)
        case 55, 63, 81: (sky, amount) = (.rain, 0.7)
        case 65, 67, 82: (sky, amount) = (.rain, 1)
        case 71, 77, 85: (sky, amount) = (.snow, 0.4)
        case 73: (sky, amount) = (.snow, 0.7)
        case 75, 86: (sky, amount) = (.snow, 1)
        case 95: (sky, amount) = (.storm, 0.7)
        case 96, 99: (sky, amount) = (.storm, 1)
        default: return nil
        }
        self.init(sky, amount: amount, isDay: isDay, wind: wind)
    }

    /// Réponse d'Open-Meteo.
    public init?(json: Data) {
        struct Answer: Decodable {
            struct Current: Decodable { let weather_code: Int; let is_day: Int?; let wind_speed_10m: Double? }
            let current: Current
        }
        guard let now = try? JSONDecoder().decode(Answer.self, from: json).current else { return nil }
        self.init(code: now.weather_code, isDay: now.is_day != 0, wind: now.wind_speed_10m ?? 0)
    }

    /// La position est arrondie au dixième de degré, une dizaine de kilomètres : c'est assez pour la météo.
    public static func request(_ point: GeoPoint) -> URL {
        func round(_ x: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), x) }
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        url.queryItems = [.init(name: "latitude", value: round(point.latitude)), .init(name: "longitude", value: round(point.longitude)),
                          .init(name: "current", value: "weather_code,is_day,wind_speed_10m")]
        return url.url!
    }

    public static let strongWind = 40.0
    public var title: String {
        let name = sky == .clear ? (isDay ? "Soleil" : "Nuit claire") : sky.title
        return wind >= Self.strongWind && sky != .wind ? "\(name), vent fort" : name
    }
}

public struct WeatherOptions: Codable, Equatable, Sendable {
    /// Désactivée au départ : elle envoie une position approchée à un service.
    public var isOn = false
    public private(set) var hidden: [Sky] = []
    public var strength = Bento.Step.medium
    public var driving = ThemeOptions.Driving.calm

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: key)) ?? fallback }
        isOn = read(.isOn, isOn); hidden = read(.hidden, hidden); strength = read(.strength, strength); driving = read(.driving, driving)
    }

    public subscript(_ sky: Sky) -> Bool {
        get { !hidden.contains(sky) }
        set { hidden = Sky.allCases.filter { $0 == sky ? !newValue : hidden.contains($0) } }
    }

    /// Ce qui se dessine pour cette météo.
    public func effects(_ weather: Weather) -> [Sky] {
        let windy = weather.wind >= Weather.strongWind && weather.sky != .wind
        return ([weather.sky] + (windy ? [.wind] : [])).filter { self[$0] }
    }
    public var opacity: Double { strength == .small ? 0.35 : strength == .medium ? 0.6 : 0.9 }
}
