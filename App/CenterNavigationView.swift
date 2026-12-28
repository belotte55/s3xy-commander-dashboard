import SwiftUI
import DashCore

/// Prochain virage dans le cercle central, avec la vitesse dessous. De −124 à +84 sur la grille : le rapport vient après.
struct CenterNavigationView: View {
    @Environment(\.look) private var look
    let options: CenterNavigation
    let now: Snapshot
    let config: DashConfig
    let speedLevel: Level

    private var u: CGFloat { look.u }
    private var state: CarState { now.state }
    private var following: NextTurn? {
        guard options.showsFollowing, let turns = now.ahead?.turns, turns.count > 1 else { return nil }
        return turns[1]
    }

    var body: some View {
        ZStack {
            HStack(spacing: 132 * u) {
                SignalArrow(left: true, signal: state.left)
                SignalArrow(left: false, signal: state.right)
            }
            .offset(y: -88 * u)
            // Sans la vitesse, le virage prend sa place.
            turn(scale: options.showsSpeed ? 1 : 1.3).offset(y: (options.showsSpeed ? -62 : -32) * u)
            if options.showsSpeed {
                Rectangle().fill(look.line).frame(width: 190 * u, height: 1.5 * u).offset(y: 7 * u)
                SpeedDigits(speed: state.speed, size: 60 * u, kerning: -1.5 * u, level: speedLevel).offset(y: 37 * u)
                Caption("km/h").offset(y: 71 * u).accessibilityHidden(true)
                if config.showsSpeedLimit, let limit = state.speedLimit { LimitSign(limit: limit).offset(x: 88 * u, y: 40 * u) }
            }
            if let following { next(following).offset(x: (options.showsSpeed ? -88 : 0) * u, y: (options.showsSpeed ? 40 : 66) * u) }
        }
    }

    private func turn(scale: CGFloat) -> some View {
        let s = u * scale, turn = now.turn
        return VStack(spacing: 0) {
            if let turn {
                Image(systemName: turn.maneuver.symbol).font(.system(size: 50 * s, weight: .semibold))
                    .foregroundStyle(look.onColor ? look.text : look.color(.trip))
                    .frame(height: 62 * s)
                Text(turn.distanceText).font(.system(size: 38 * s, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.6)
                if options.showsRoad {
                    Text(turn.road.isEmpty ? turn.maneuver.title : turn.road).font(.system(size: 19 * u))
                        .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.65)
                }
            } else {
                Caption(now.turnStatus)
            }
        }
        .frame(width: 236 * u)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prochain virage")
        .accessibilityValue(turn.map { "\($0.maneuver.title), \($0.distanceText), \($0.road)" } ?? now.turnStatus)
    }

    private func next(_ turn: NextTurn) -> some View {
        let icon = Image(systemName: turn.maneuver.symbol).font(.system(size: 22 * u, weight: .semibold)).foregroundStyle(look.text)
        return Group {
            if options.showsSpeed {
                VStack(spacing: 1 * u) { Caption("Puis"); icon.frame(height: 28 * u) }
            } else {
                HStack(spacing: 8 * u) { Caption("Puis"); icon }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Puis \(turn.maneuver.title)")
    }
}
