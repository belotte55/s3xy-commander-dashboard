import SwiftUI
import DashCore

/// Accélération dans un cercle : le point part du côté où la voiture accélère.
struct GForceView: View {
    @Environment(\.look) private var look
    let now: Snapshot
    var large = false

    var body: some View {
        let u = look.u, scale = now.config.gScale
        if !now.tiltReady {
            VStack(alignment: .leading, spacing: 4 * u) { Caption("Accélération"); Caption("À calibrer") }
        } else if large {
            VStack(spacing: 6 * u) {
                dial(scale).frame(width: 104 * u, height: 104 * u)
                HStack(spacing: 0) {
                    peak("Accél.", now.gPeaks.acceleration); peak("Frein", now.gPeaks.braking); peak("Virage", now.gPeaks.cornering)
                }
            }
        } else {
            HStack(spacing: 6 * u) {
                dial(scale).frame(width: 56 * u, height: 56 * u)
                VStack(alignment: .leading, spacing: 0) {
                    ValueText(reading: Complication.gforce.reading(now), size: 20)
                    small("max \(Reading.number(max(now.gPeaks.acceleration, now.gPeaks.braking, now.gPeaks.cornering), 2))")
                }
            }
        }
    }

    private func dial(_ scale: Double) -> some View {
        GeometryReader { geo in
            let r = geo.size.width / 2, line = 2 * look.u
            Circle().stroke(look.line, lineWidth: line)
            Circle().stroke(look.line, lineWidth: line / 2).frame(width: r, height: r).position(x: r, y: r)
            if let g = now.g {
                let reach = min(1, g.total / scale), k = g.total > 0 ? reach / g.total : 0
                Circle().fill(look.color(.power)).frame(width: 12 * look.u, height: 12 * look.u)
                    .position(x: r + g.right * k * r, y: r - g.forward * k * r)
                    .animation(.linear(duration: 0.12), value: g)
            }
        }
        .accessibilityHidden(true)
    }

    private func small(_ text: String) -> some View {
        Text(text).font(.system(size: 13 * look.u)).foregroundStyle(look.muted).lineLimit(1).fixedSize()
    }

    private func peak(_ title: String, _ value: Double) -> some View {
        VStack(spacing: 0) {
            Text(Reading.number(value, 2)).font(.system(size: 16 * look.u, weight: .medium)).monospacedDigit().foregroundStyle(look.text).fixedSize()
            small(title)
        }
        .frame(maxWidth: .infinity)
    }
}

extension Lamp {
    var symbol: String {
        switch self {
        case .daytime: return "headlight.daytime.fill"
        case .parking: return "parkinglight.fill"
        case .low: return "headlight.low.beam.fill"
        case .high: return "headlight.high.beam.fill"
        case .fogFront: return "headlight.fog.fill"
        case .fogRear: return "taillight.fog.fill"
        case .rain: return "cloud.rain.fill"
        }
    }

    func color(_ look: Look, _ config: DashConfig) -> Color {
        guard config.colorsLamps, !look.hidesLevels else { return look.text }
        switch self {
        case .high, .rain: return look.color(.blue as Accent)
        case .fogRear: return look.warning
        default: return look.color(.teal as Accent)
        }
    }
}

/// Témoins des feux choisis, allumés seulement ou tous.
struct LampRow: View {
    @Environment(\.look) private var look
    let lit: Set<Lamp>?
    let config: DashConfig
    var width: CGFloat = 300
    /// Dans une case : titre, et deux rangées au-delà de trois témoins.
    var isTile = false

    var body: some View {
        let lit = lit ?? []
        let shown = Lamp.allCases.filter { config.lamps.contains($0) && (config.showsLampsOff || lit.contains($0)) }
        VStack(alignment: .leading, spacing: 8 * look.u) {
            if isTile {
                if shown.count <= 3 { Caption("Feux") }
                if shown.isEmpty { Caption(self.lit == nil ? Reading.missing : lit.isEmpty ? "Éteints" : "Rien à afficher") }
                row(Array(shown.prefix(3)), lit)
                if shown.count > 3 { row(Array(shown.dropFirst(3)), lit) }
            } else {
                row(shown, lit)
            }
        }
        .animation(.easeOut(duration: 0.2), value: shown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Feux allumés")
        .accessibilityValue(Lamp.allCases.filter(lit.contains).map(\.title).joined(separator: ", "))
        .accessibilityHidden(lit.isEmpty && !isTile)
    }

    /// Un témoin est environ 1,7 fois plus large que haut.
    private func row(_ lamps: [Lamp], _ lit: Set<Lamp>) -> some View {
        let size = min(19, width / (CGFloat(max(1, lamps.count)) * 2))
        return HStack(spacing: size * 0.3 * look.u) {
            ForEach(lamps) { lamp in
                Image(systemName: lamp.symbol).font(.system(size: size * look.u))
                    .foregroundStyle(lit.contains(lamp) ? lamp.color(look, config) : look.line)
                    .frame(width: size * 1.7 * look.u)
            }
        }
    }
}

/// Feux allumés, nommés ; trois lignes au plus.
struct LampList: View {
    @Environment(\.look) private var look
    let lit: Set<Lamp>?
    let config: DashConfig

    var body: some View {
        let on = Lamp.allCases.filter { config.lamps.contains($0) && lit?.contains($0) == true }
        VStack(alignment: .leading, spacing: 5 * look.u) {
            // Au-delà de trois, les veilleuses, toujours allumées avec le reste, cèdent la place.
            ForEach(on.count > 3 ? Array(on.filter { $0 != .parking && $0 != .daytime }.suffix(4)) : on) { lamp in
                HStack(spacing: 6 * look.u) {
                    Image(systemName: lamp.symbol).font(.system(size: 16 * look.u)).foregroundStyle(lamp.color(look, config))
                        .frame(width: 26 * look.u)
                    Caption(lamp.short)
                }
            }
            if on.isEmpty { Caption(lit.map { $0.isEmpty ? "Aucun feu allumé" : "Rien à afficher" } ?? Reading.missing) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct MediaView: View {
    @Environment(\.look) private var look
    let media: CarState.Media?
    var large = false
    /// `nil` : la voiture n'envoie pas la durée.
    var progress: Double?

    var body: some View {
        let u = look.u
        if let media {
            VStack(alignment: .leading, spacing: (large ? 6 : 2) * u) {
                if large {
                    Image(systemName: media.isPlaying ? "music.note" : "pause.fill").font(.system(size: 30 * u))
                        .foregroundStyle(look.color(.trip)).frame(height: 40 * u)
                }
                Text(media.title).font(.system(size: (large ? 23 : 20) * u, weight: .medium)).foregroundStyle(look.text)
                    .lineLimit(large ? 2 : 1).minimumScaleFactor(0.7)
                Caption(media.artist)
                if large { Spacer(minLength: 0); Caption(media.source) } else if !media.isPlaying { Caption("En pause") }
                if let progress, large || media.isPlaying { Bar(fraction: progress, tint: look.color(.trip)).padding(.top, 2 * u) }
            }
            .frame(maxWidth: .infinity, maxHeight: large ? .infinity : nil, alignment: .topLeading)
        } else {
            Caption("Pas de musique").frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
