import SwiftUI
import DashCore

/// Prochaine manœuvre : flèche, distance et rue.
struct TurnView: View {
    @Environment(\.look) private var look
    let turn: NextTurn?
    /// Affiché quand il n'y a pas de virage.
    var status = "Pas de virage"
    var stacked = false
    var banner = false

    private var u: CGFloat { look.u }

    var body: some View {
        Group {
            if let turn {
                if stacked {
                    VStack(spacing: 6 * u) { icon(turn, 54); texts(turn, 28, .center) }
                } else if banner {
                    HStack(spacing: 14 * u) { icon(turn, 42); texts(turn, 28, .leading) }
                } else {
                    VStack(alignment: .leading, spacing: 4 * u) {
                        HStack(spacing: 6 * u) { icon(turn, 26); distance(turn, 24) }
                        road(turn)
                    }
                }
            } else {
                Caption(status)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prochain virage")
        .accessibilityValue(turn.map { "\($0.maneuver.title), \($0.distanceText), \($0.road)" } ?? "aucun")
    }

    private func icon(_ turn: NextTurn, _ size: CGFloat) -> some View {
        TurnIcon(turn: turn, size: size)
            .foregroundStyle(look.color(.trip))
            .frame(width: size * 1.15 * u)
    }

    private func texts(_ turn: NextTurn, _ size: CGFloat, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            distance(turn, size)
            road(turn)
        }
    }

    private func distance(_ turn: NextTurn, _ size: CGFloat) -> some View {
        Text(turn.distanceText).font(.system(size: size * u, weight: .semibold)).monospacedDigit()
            .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.6)
    }

    private func road(_ turn: NextTurn) -> some View {
        Caption(turn.road.isEmpty ? turn.maneuver.title : turn.road)
    }
}

/// Approche d'un virage : prend toute une colonne, avec des barres comme avant une sortie d'autoroute.
struct TurnColumn: View {
    @Environment(\.look) private var look
    let turn: NextTurn

    var body: some View {
        let u = look.u
        VStack(spacing: 8 * u) {
            TurnIcon(turn: turn, size: 84)
                .foregroundStyle(look.color(.trip))
                .frame(height: 104 * u)
            Text(turn.distanceText).font(.system(size: 42 * u, weight: .semibold)).monospacedDigit()
                .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.5)
            Text(turn.road.isEmpty ? turn.maneuver.title : turn.road).font(.system(size: 21 * u))
                .foregroundStyle(look.text).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.7)
            HStack(spacing: 14 * u) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(i < turn.bars ? look.color(.trip) : look.line)
                        .frame(width: 9 * u, height: 34 * u)
                        .rotationEffect(.degrees(38))
                }
            }
            .padding(.top, 6 * u)
        }
        .frame(width: FaceLayout.columnWidth * u, height: FaceLayout.columnHeight * u)
        .animation(.easeOut(duration: 0.2), value: turn.bars)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prochain virage")
        .accessibilityValue("\(turn.maneuver.title), \(turn.distanceText), \(turn.road)")
    }
}

/// Flèche de la manœuvre ; dans un rond-point, le numéro de la sortie est au milieu.
struct TurnIcon: View {
    @Environment(\.look) private var look
    let turn: NextTurn
    let size: CGFloat
    var weight = Font.Weight.semibold

    var body: some View {
        if let exit = turn.exit {
            // Plus grande que les flèches : le numéro doit se lire d'un coup d'œil.
            let side = size * 1.25 * look.u
            Canvas { context, _ in
                let middle = CGPoint(x: side / 2, y: side / 2), r = side * 0.42, end = -115 * Double.pi / 180
                // On tourne dans le sens d'un rond-point en France ; la pointe laisse le centre libre.
                context.stroke(Path { $0.addArc(center: middle, radius: r, startAngle: .degrees(185), endAngle: .degrees(-108), clockwise: true) },
                               with: .foreground, style: StrokeStyle(lineWidth: side * 0.1, lineCap: .round))
                let tip = CGPoint(x: middle.x + r * cos(end), y: middle.y + r * sin(end))
                let along = CGVector(dx: sin(end), dy: -cos(end)), across = CGVector(dx: cos(end), dy: sin(end))
                context.fill(Path { path in
                    path.move(to: CGPoint(x: tip.x + along.dx * side * 0.2, y: tip.y + along.dy * side * 0.2))
                    for k in [-0.14, 0.14] {
                        path.addLine(to: CGPoint(x: tip.x + across.dx * side * k - along.dx * side * 0.04, y: tip.y + across.dy * side * k - along.dy * side * 0.04))
                    }
                    path.closeSubpath()
                }, with: .foreground)
            }
            .frame(width: side, height: side)
            .overlay { Text("\(exit)").font(.system(size: side * 0.52, weight: .bold, design: .rounded)) }
        } else {
            Image(systemName: turn.maneuver.symbol).font(.system(size: size * look.u, weight: weight))
        }
    }
}

extension Maneuver {
    var symbol: String {
        switch self {
        case .straight: return "arrow.up"
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .slightLeft: return "arrow.up.left"
        case .slightRight: return "arrow.up.right"
        case .uTurn: return "arrow.uturn.down"
        // Sens de circulation dans un rond-point en France.
        case .roundabout: return "arrow.counterclockwise"
        case .arrive: return "flag.checkered"
        }
    }
}
