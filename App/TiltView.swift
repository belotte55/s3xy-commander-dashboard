import SwiftUI
import DashCore

/// Inclinaison de la voiture : tangage de profil, roulis vue de l'arrière.
struct TiltView: View {
    @Environment(\.look) private var look
    let now: Snapshot

    private var u: CGFloat { look.u }

    var body: some View {
        Group {
            if !now.tiltReady {
                VStack(alignment: .leading, spacing: 2 * u) {
                    Image(systemName: "level").font(.system(size: 24 * u)).foregroundStyle(look.muted)
                    Caption("À calibrer")
                }
            } else {
                VStack(alignment: .leading, spacing: 5 * u) { rows }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Inclinaison")
        .accessibilityValue(spoken)
    }

    @ViewBuilder private var rows: some View {
        // La silhouette de profil regarde vers la gauche : avant levé = sens horaire.
        row("car.side.fill", now.tilt?.pitch, angle: now.tilt?.pitch, "↑", "↓")
        row("car.rear.fill", now.tilt?.roll, angle: now.tilt?.roll, "→", "←")
    }

    private func row(_ icon: String, _ value: Double?, angle: Double?, _ plus: String, _ minus: String) -> some View {
        let rounded = value.map { Int($0.rounded()) }
        return HStack(spacing: 6 * u) {
            Image(systemName: icon).font(.system(size: 21 * u))
                .foregroundStyle(look.color(.trip))
                .frame(width: 34 * u)
                .rotationEffect(.degrees(angle ?? 0))
                .animation(.linear(duration: 0.15), value: angle)
            Text(rounded.map { "\(abs($0))°\($0 == 0 ? "" : $0 > 0 ? plus : minus)" } ?? Reading.missing)
                .font(.system(size: 22 * u, weight: .medium)).monospacedDigit()
                .foregroundStyle(look.text).lineLimit(1).fixedSize()
        }
    }

    private var spoken: String {
        guard now.tiltReady else { return "à calibrer dans les réglages" }
        guard let t = now.tilt else { return "inconnue" }
        let pitch = Int(t.pitch.rounded()), roll = Int(t.roll.rounded())
        return "\(abs(pitch)) degrés vers \(pitch < 0 ? "le bas" : "le haut"), \(abs(roll)) degrés à \(roll < 0 ? "gauche" : "droite")"
    }
}
