import SwiftUI
import DashCore

/// Effets de la météo, mélangés à la vue : les chiffres restent lisibles.
struct WeatherOverlay: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var isStill
    let model: DashModel
    @State private var start = Date()

    private var weather: Weather? {
        guard !model.showsOverview, model.hands == .normal else { return nil }
        if let shown = model.shownWeather { return shown }
        #if DEBUG
        // Pour les vérifications : « -testWeather 73 » (code de la météo), « -testWind 60 ».
        if let code = UserDefaults.standard.string(forKey: "testWeather").flatMap(Int.init) {
            return Weather(code: code, isDay: !look.dark, wind: UserDefaults.standard.double(forKey: "testWind"))
        }
        #endif
        let options = model.config.weather
        guard options.isOn, !model.isMoving || options.driving != .hidden else { return nil }
        return model.weather.now
    }

    var body: some View {
        let options = model.config.weather, shown = weather
        let isCalm = model.isMoving && model.shownWeather == nil && options.driving != .full
        ZStack {
            if let shown {
                let effects = model.shownWeather == nil ? options.effects(shown) : [shown.sky]
                TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { date in
                    Blended(model: model) {
                        WeatherPaint(weather: shown, effects: effects, opacity: options.opacity * (isCalm ? 0.5 : 1),
                                     time: isStill ? 5 : date.date.timeIntervalSince(start) * (isCalm ? 0.6 : 1), isCalm: isCalm)
                    }
                }
                .id(shown.sky)
                .transition(.opacity)
            }
        }
        .frame(width: Look.size.width * look.u, height: Look.size.height * look.u)
        .animation(.easeInOut(duration: 1), value: shown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Pluie et éclairs, communs à la météo et au thème Orage. Grille de 1000 × 463.
enum SkyPaint {
    static func rain(_ context: GraphicsContext, count: Int, slant: Double, time: Double, color: Color) {
        for i in 0..<count {
            let n = Double(i), part = (time * 0.55 * (0.6 + 0.8 * themeSeed(n)) + themeSeed(n + 40)).truncatingRemainder(dividingBy: 1)
            let y = -40 + 550 * part, x = -60 + 1160 * themeSeed(n + 11) - y * slant, length = 16 + 12 * themeSeed(n + 5)
            var drop = context
            drop.opacity *= 0.35 + 0.35 * themeSeed(n + 8)
            drop.stroke(Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x - length * slant, y: y + length)) },
                        with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }

    /// Un éclair à la fois, qui s'éteint doucement : jamais de flash plein écran.
    static func bolt(_ context: GraphicsContext, time: Double, color: Color, halo glow: Color) {
        let slot = floor(time / 4.5), part = time - slot * 4.5
        guard part < 1.1 else { return }
        let far = 90 * themeSeed(slot + 5), x = themeSeed(slot) > 0.5 ? 960 - far : 40 + far
        var layer = context
        layer.opacity *= min(1, part / 0.12) * (1 - max(0, part - 0.2) / 0.9)
        let main = zigzag(from: CGPoint(x: x, y: -20), length: 260, seed: slot)
        for points in [main, zigzag(from: main[4], length: 110, seed: slot + 90)] {
            let path = Path { $0.addLines(points) }
            var soft = layer
            soft.addFilter(.blur(radius: 9))
            soft.stroke(path, with: .color(glow), style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
            layer.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
    }

    private static func zigzag(from start: CGPoint, length: CGFloat, seed: Double) -> [CGPoint] {
        (0...9).map { i in
            let n = Double(i)
            return CGPoint(x: start.x + (i == 0 ? 0 : 46 * (themeSeed(seed * 13 + n) - 0.5) + n * 5 * (themeSeed(seed + 70) - 0.5)), y: start.y + length * n / 9)
        }
    }
}

private struct WeatherPaint: View {
    @Environment(\.look) private var look
    let weather: Weather
    let effects: [Sky]
    let opacity: Double
    let time: Double
    let isCalm: Bool

    private static let bleed: CGFloat = 40

    var body: some View {
        let u = look.u
        Canvas { context, _ in
            context.scaleBy(x: u, y: u)
            context.translateBy(x: Self.bleed, y: Self.bleed)
            context.opacity = opacity
            let slant = min(0.7, 0.05 + weather.wind / 110)
            for effect in effects {
                switch effect {
                case .clear: if weather.isDay { sun(context) } else { stars(context) }
                case .clouds: clouds(context)
                case .fog: fog(context)
                case .rain: SkyPaint.rain(context, count: Int(30 + 90 * weather.amount), slant: slant, time: time * (1 + 0.5 * weather.amount), color: tint(0x8FB8E8, 0x2F6299))
                case .snow: snow(context, slant)
                case .storm:
                    SkyPaint.rain(context, count: Int(40 + 80 * weather.amount), slant: slant, time: time * 1.4, color: tint(0x8FB8E8, 0x2F6299))
                    if !isCalm { SkyPaint.bolt(context, time: time, color: tint(0xFFF1B8, 0x8A6A00), halo: tint(0xB9A4FF, 0x6A54B8)) }
                case .wind: wind(context)
                }
            }
        }
        .padding(-Self.bleed * u)
    }

    private func tint(_ night: UInt32, _ day: UInt32) -> Color { Color(hex: look.dark ? night : day) }
    private func cycle(_ n: Double, _ speed: Double) -> Double {
        (time * speed * (0.6 + 0.8 * themeSeed(n)) + themeSeed(n + 40)).truncatingRemainder(dividingBy: 1)
    }

    /// Dans l'angle en haut à droite, avec des rayons qui tournent lentement.
    private func sun(_ context: GraphicsContext) {
        let middle = CGPoint(x: 985, y: -5), color = tint(0xFFC24D, 0xE59A00)
        let glow = Gradient(colors: [color.opacity(0.75), color.opacity(0.22), color.opacity(0)])
        context.fill(Path(ellipseIn: CGRect(x: middle.x - 330, y: middle.y - 330, width: 660, height: 660)),
                     with: .radialGradient(glow, center: middle, startRadius: 30, endRadius: 330))
        for i in 0..<18 {
            let a = Double(i) / 18 * 2 * .pi + time * 0.05, wide = 0.05, far = 300 + 50 * sin(time * 0.7 + Double(i) * 1.9)
            var ray = context
            ray.opacity *= 0.28
            ray.fill(Path { path in
                path.move(to: CGPoint(x: middle.x + 62 * cos(a), y: middle.y + 62 * sin(a)))
                path.addLine(to: CGPoint(x: middle.x + far * cos(a - wide), y: middle.y + far * sin(a - wide)))
                path.addLine(to: CGPoint(x: middle.x + far * cos(a + wide), y: middle.y + far * sin(a + wide)))
                path.closeSubpath()
            }, with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: middle, startRadius: 62, endRadius: far))
        }
        context.fill(Path(ellipseIn: CGRect(x: middle.x - 52, y: middle.y - 52, width: 104, height: 104)), with: .color(color))
    }

    private func stars(_ context: GraphicsContext) {
        let color = tint(0xDCE6FF, 0x4A5A8C)
        for i in 0..<80 {
            let n = Double(i), r = 0.8 + 1.5 * themeSeed(n + 3)
            var star = context
            star.opacity *= 0.3 + 0.7 * pow(sin(time * (0.5 + themeSeed(n)) + n), 2)
            star.fill(Path(ellipseIn: CGRect(x: 1000 * themeSeed(n + 21) - r, y: 463 * themeSeed(n + 61) - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }
        // Une étoile filante de temps en temps.
        let slot = floor(time / 7), part = (time - slot * 7 - 2) / 0.9
        guard part > 0, part < 1, !isCalm else { return }
        let from = CGPoint(x: 150 + 600 * themeSeed(slot + 3), y: 20 + 90 * themeSeed(slot + 8)), head = CGPoint(x: from.x + 230 * part, y: from.y + 90 * part)
        let tail = CGPoint(x: head.x - 90, y: head.y - 35)
        var streak = context
        streak.opacity *= sin(part * .pi)
        streak.stroke(Path { $0.move(to: tail); $0.addLine(to: head) },
                      with: .linearGradient(Gradient(colors: [color.opacity(0), color]), startPoint: tail, endPoint: head), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
    }

    private func clouds(_ context: GraphicsContext) {
        let color = tint(0x7F92AC, 0x8FA3BC)
        for i in 0..<Int(3 + 4 * weather.amount) {
            let n = Double(i), scale = 0.8 + 0.7 * themeSeed(n + 2)
            let x = -220 + 1440 * (time * (0.006 + weather.wind / 6000) + themeSeed(n * 2 + 9)).truncatingRemainder(dividingBy: 1)
            var cloud = context
            cloud.translateBy(x: x, y: 6 + 60 * themeSeed(n + 5))
            cloud.scaleBy(x: scale, y: scale)
            cloud.opacity *= 0.6
            // Des bouffées qui s'effacent vers leur bord : pas de contour net.
            for (x, y, r) in [(-88.0, 14.0, 44.0), (-44, -6, 58), (10, -14, 68), (62, 0, 54), (100, 16, 40), (-10, 20, 56), (40, 22, 52)] {
                cloud.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                           with: .radialGradient(Gradient(colors: [color.opacity(0.75), color.opacity(0.4), color.opacity(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
            }
        }
    }

    /// Reste pâle : une nappe épaisse mangerait le contraste des petits libellés.
    private func fog(_ context: GraphicsContext) {
        let color = tint(0x8B95A3, 0x9AA6B5)
        var soft = context
        soft.addFilter(.blur(radius: 26))
        for i in 0..<6 {
            let n = Double(i), x = 500 + 330 * sin(time * (0.05 + 0.05 * themeSeed(n)) + n * 1.9), y = 40 + 78 * n + 10 * sin(time * 0.3 + n)
            var band = soft
            band.opacity *= 0.3
            band.fill(Path(ellipseIn: CGRect(x: x - 420, y: y - 26, width: 840, height: 52)), with: .color(color))
        }
    }

    private func snow(_ context: GraphicsContext, _ slant: Double) {
        let color = tint(0xE4EEFF, 0x7C9CC4)
        for i in 0..<Int(40 + 80 * weather.amount) {
            let n = Double(i), part = cycle(n, 0.09), r = 1.6 + 3 * themeSeed(n + 2), y = -20 + 505 * part
            let x = -40 + 1200 * themeSeed(n + 11) - y * slant * 0.8 + 16 * sin(time * (0.6 + themeSeed(n)) + n)
            var flake = context
            flake.opacity *= 0.4 + 0.6 * themeSeed(n + 6)
            flake.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }
    }

    private func wind(_ context: GraphicsContext) {
        let color = tint(0xA9C4D8, 0x5D7F97)
        for i in 0..<9 {
            let n = Double(i), part = cycle(n, 0.35), x = 1150 - 1400 * part, y = 30 + 400 * themeSeed(n + 17), length = 110 + 110 * themeSeed(n + 4)
            var gust = context
            gust.opacity *= 0.7 * sin(part * .pi)
            let path = Path { path in
                path.move(to: CGPoint(x: x + length, y: y))
                path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x + length * 0.7, y: y - 14), control2: CGPoint(x: x + length * 0.35, y: y + 14))
                // La boucle au bout du souffle.
                path.addArc(center: CGPoint(x: x, y: y - 11), radius: 11, startAngle: .degrees(90), endAngle: .degrees(330), clockwise: false)
            }
            gust.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
    }
}

struct WeatherSettings: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var model: DashModel
    let close: () -> Void

    var body: some View {
        Form {
            Section {
                Toggle("Effets selon la météo réelle", isOn: $model.usesWeather)
                if model.usesWeather { WeatherRow(source: model.weather) }
                Link("Données météo : Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!)
            } footer: {
                Text("L'app envoie ta position, arrondie à une dizaine de kilomètres, à Open-Meteo, un service gratuit et sans compte, au plus une fois tous les quarts d'heure. Rien ne part tant que l'option est coupée.")
            }
            Section("Effets à montrer") {
                ForEach(Sky.allCases) { sky in
                    HStack {
                        Toggle(sky.title, isOn: $model.config.weather[sky])
                        Button("Voir") { close(); model.previewWeather(Weather(sky, amount: 0.7, isDay: scheme == .light, wind: sky == .wind ? 60 : 14)) }
                            .buttonStyle(.bordered).accessibilityLabel("Voir : \(sky.title)")
                    }
                }
            }
            Section {
                Picker("Intensité", selection: $model.config.weather.strength) {
                    ForEach(Bento.Step.allCases) { Text(Bento.Step.title(["Légère", "Moyenne", "Forte"])($0)).tag($0) }
                }
                Picker("En roulant", selection: $model.config.weather.driving) {
                    ForEach(ThemeOptions.Driving.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text("Se cumule avec le thème. « Calme » : en roulant, effets plus discrets et sans éclair. Ils s'effacent quand la voiture demande les mains sur le volant.")
            }
        }
        .navigationTitle("Météo")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// État en direct, à part pour ne pas reconstruire les menus de la page.
private struct WeatherRow: View {
    let source: WeatherSource

    var body: some View {
        LabeledContent("En ce moment", value: source.detail)
        if source.status == .needsPermission { Button("Autoriser la position") { source.askPermission() } }
    }
}
