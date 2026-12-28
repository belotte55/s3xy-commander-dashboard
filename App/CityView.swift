import SwiftUI
import DashCore

/// Style Ville : ce qu'il faut faire, puis ce qui vient après.
struct CityGuide: View {
    @Environment(\.look) private var look
    let now: Snapshot
    let options: StyleOptions
    let size: CGSize

    private var u: CGFloat { look.u }

    var body: some View {
        Group {
            if let turn = now.turn { guide(turn) } else { waiting }
        }
        .frame(width: size.width * u, height: size.height * u, alignment: .leading)
    }

    private func guide(_ turn: NextTurn) -> some View {
        // Annoncé : la flèche passe sur fond plein, visible du coin de l'œil.
        let near = now.announced != nil, tint = look.color(.trip)
        return VStack(alignment: .leading, spacing: 9 * u) {
            HStack(spacing: 18 * u) {
                Image(systemName: turn.maneuver.symbol).font(.system(size: 74 * u, weight: .semibold))
                    .foregroundStyle(near ? look.background : tint)
                    .frame(width: 118 * u, height: 118 * u)
                    .background(near ? tint : look.tile, in: RoundedRectangle(cornerRadius: 28 * u, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(turn.distanceText).font(.system(size: 60 * u, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(turn.maneuver.title).font(.system(size: 22 * u)).foregroundStyle(look.muted).lineLimit(1)
                }
            }
            if !turn.road.isEmpty {
                Text(turn.road).font(.system(size: 30 * u, weight: .medium)).foregroundStyle(look.text)
                    .lineLimit(2).minimumScaleFactor(0.7)
            }
            Bar(fraction: Complication.turnDistance.reading(now).fraction ?? 0, tint: tint)
            ForEach(Array(following(turn).enumerated()), id: \.offset) { _, next in
                HStack(spacing: 10 * u) {
                    Image(systemName: next.turn.maneuver.symbol).font(.system(size: 21 * u, weight: .semibold))
                        .foregroundStyle(look.muted).frame(width: 30 * u)
                    Text(next.turn.road.isEmpty ? next.turn.maneuver.title : next.turn.road).font(.system(size: 21 * u))
                        .foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(next.gap.value == "0" ? "aussitôt" : "+ \(next.gap.value) \(next.gap.unit)").font(.system(size: 20 * u)).monospacedDigit()
                        .foregroundStyle(look.muted).fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
            if options.showsRoad, let road = now.ahead?.road, !road.isEmpty {
                HStack(spacing: 10 * u) {
                    Image(systemName: "location.fill").font(.system(size: 15 * u)).foregroundStyle(look.muted).frame(width: 30 * u)
                    Text(road).font(.system(size: 19 * u)).foregroundStyle(look.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rue actuelle").accessibilityValue(road)
            }
        }
        .animation(.easeOut(duration: 0.2), value: near)
    }

    /// Les manœuvres d'après, avec la distance qui les sépare de la précédente.
    private func following(_ turn: NextTurn) -> [(turn: NextTurn, gap: (value: String, unit: String))] {
        let all = now.ahead?.turns ?? []
        return zip(all, all.dropFirst()).prefix(options.following).map { before, next in
            (next, NextTurn(next.maneuver, distance: max(0, next.distance - before.distance), road: "").figure)
        }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 10 * u) {
            Text(now.turnStatus).font(.system(size: 38 * u, weight: .medium)).foregroundStyle(look.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(now.turnHint).font(.system(size: 21 * u)).foregroundStyle(look.muted).lineLimit(4)
        }
    }
}

/// Le tracé à venir, avant de la voiture vers le haut. Sans itinéraire, la boussole prend sa place.
struct CityMap: View {
    @Environment(\.look) private var look
    let now: Snapshot
    let options: StyleOptions
    let tiles: TileStyle
    let size: CGSize

    var body: some View {
        let u = look.u, shape = RoundedRectangle(cornerRadius: 28 * u, style: .continuous)
        ZStack {
            switch tiles {
            case .filled: shape.fill(look.tile)
            case .outline: shape.strokeBorder(look.line, lineWidth: 1.5 * u)
            case .plain: EmptyView()
            }
            if let ahead = now.ahead, now.turn != nil {
                let meters = options.reach.meters(next: now.turn?.distance)
                RouteDrawing(meters: meters, ahead: ahead, look: look).animation(.easeInOut(duration: 0.6), value: meters)
                    .clipShape(shape)
            } else {
                VStack(spacing: 12 * u) {
                    CompassDial(heading: now.place?.heading, tint: look.color(.trip)).frame(width: 150 * u, height: 150 * u)
                    if let text = now.compassText {
                        Text(text).font(.system(size: 26 * u, weight: .medium)).monospacedDigit().foregroundStyle(look.text)
                    } else { Caption(now.place == nil ? now.placeStatus : "En roulant") }
                }
            }
        }
        .frame(width: size.width * u, height: size.height * u)
        .accessibilityHidden(true)
    }
}

/// `Animatable` : le changement d'échelle se fait en douceur, pas le reste, déjà redessiné en continu.
private struct RouteDrawing: View, Animatable {
    var meters: Double
    let ahead: RouteAhead
    let look: Look

    var animatableData: Double {
        get { meters }
        set { meters = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let u = look.u, car = CGPoint(x: size.width / 2, y: size.height * 0.8), scale = size.height * 0.72 / meters
            func at(_ s: RouteAhead.Spot) -> CGPoint { CGPoint(x: car.x + s.x * scale, y: car.y - s.y * scale) }
            func line(_ spots: [RouteAhead.Spot], _ color: Color, _ width: CGFloat) {
                guard let first = spots.first else { return }
                var path = Path()
                path.move(to: at(first))
                spots.dropFirst().forEach { path.addLine(to: at($0)) }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * u, lineCap: .round, lineJoin: .round))
            }
            line(ahead.travelled, look.line, 12)
            line(ahead.path, look.color(.trip), 12)
            for (i, spot) in ahead.spots.enumerated() {
                let r = (i == 0 ? 12.0 : 8) * u, p = at(spot)
                let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                context.fill(dot, with: .color(look.background))
                context.stroke(dot, with: .color(look.text), lineWidth: (i == 0 ? 5 : 3) * u)
            }
            let r = 21 * u
            context.fill(Path(ellipseIn: CGRect(x: car.x - r, y: car.y - r, width: 2 * r, height: 2 * r)), with: .color(look.text))
            var arrow = context.resolve(Image(systemName: "location.north.fill"))
            arrow.shading = .color(look.background)
            context.draw(arrow, in: CGRect(x: car.x - 10 * u, y: car.y - 13 * u, width: 20 * u, height: 23 * u))
        }
    }
}

private extension Snapshot {
    /// Que faire quand il n'y a rien à suivre.
    var turnHint: String {
        switch turnStatus {
        case "Virages coupés": return "Active « Calculer les virages avec Plans » dans Réglages, partie Navigation."
        case "Position refusée": return "Autorise la position pour cette app dans les réglages de l'iPhone."
        case "Position…", "Calcul…": return "Les indications arrivent dans un instant."
        case "Plans indisponible": return "Nouvel essai automatique dans quelques secondes."
        default: return "Lance un itinéraire sur l'écran de la voiture pour voir la route ici."
        }
    }
}
