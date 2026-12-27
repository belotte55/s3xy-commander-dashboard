import SwiftUI
import DashCore

extension Bento.Step {
    static func title(_ names: [String]) -> (Bento.Step) -> String { { names[allCases.firstIndex(of: $0)!] } }
}

/// Fond d'une carte, et couleurs à employer dessus.
struct BentoPaint {
    let fill: Color
    let look: Look

    init(_ look: Look, family: Family, vivid: Bool, tinted: Bool) {
        // En noir et blanc, une carte colorée prend la couleur d'accent.
        let hue = look.mode == .mono ? look.color(look.accent) : look.color(family)
        var inner = look
        if vivid {
            inner.dark.toggle(); inner.mode = .mono; inner.onColor = true
            fill = hue
        } else {
            fill = tinted ? hue.opacity(look.dark ? 0.2 : 0.14) : look.tile
        }
        self.look = inner
    }
}

struct BentoBackground: View {
    @Environment(\.look) private var look
    let face: Face
    var fill: Color?
    /// Une carte colorée garde son fond, quel que soit le réglage.
    var isColored = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: face.bento.cornerRadius * look.u, style: .continuous)
        if isColored || face.tiles == .filled {
            shape.fill(fill ?? look.tile)
        } else if face.tiles == .outline {
            shape.strokeBorder(look.line, lineWidth: 1.5 * look.u)
        }
    }
}

/// Une info dans sa carte ; celles de la bande partagent le même fond.
struct BentoCard: View {
    @Environment(\.look) private var look
    let placed: Placed
    let now: Snapshot
    let face: Face
    var isEditing = false

    var body: some View {
        let u = look.u, item = placed.item, rect = placed.rect
        let side = placed.id.place == .right ? face.right : face.left
        let vivid = face.bento.isVivid(placed.id, last: side.items.count - 1)
        let paint = BentoPaint(look, family: item.family, vivid: vivid, tinted: face.bento.color == .tinted)
        ZStack {
            if item == .blank {
                if isEditing { Caption("Vide") }
            } else if placed.id.place == .arc {
                VStack(spacing: 0) {
                    ValueText(reading: item.reading(now), size: 26, level: now.level(item))
                    Caption(item.title(now))
                }
                .padding(.horizontal, 6 * u)
                .accessibilityElement(children: .combine)
            } else {
                let size = placed.size.size
                let scale = min(rect.width / (size.width + (placed.size == .small ? 6 : 0)), (rect.height - 8) / size.height)
                BentoBackground(face: face, fill: paint.fill, isColored: vivid || face.bento.color == .tinted)
                ComplicationView(item: item, size: placed.size, now: now, tiles: .plain)
                    .environment(\.look, scaled(paint.look, scale))
            }
        }
        .frame(width: rect.width * u, height: rect.height * u)
    }

    private func scaled(_ look: Look, _ scale: CGFloat) -> Look {
        var look = look
        look.u *= scale
        return look
    }
}

/// La vitesse, ou le contenu choisi, avec la jauge en ligne.
struct BentoCenter: View {
    @Environment(\.look) private var look
    let face: Face
    let now: Snapshot
    let config: DashConfig
    let item: CenterItem
    let size: CGSize
    var showsContent = true
    var showsLamps = false

    var body: some View {
        let u = look.u, bar: CGFloat = face.ring == .none ? 0 : 34
        // Le contenu va de −124 à +110, ou +142 avec les feux.
        let scale = min((size.height - bar - 20) / (showsLamps ? 266 : 234), size.width / 330)
        var inner = look
        inner.u = u * scale
        return ZStack {
            CenterView(face: face, now: now, config: config, item: item, showsContent: showsContent, showsLamps: showsLamps)
                .environment(\.look, inner)
                .offset(y: ((showsLamps ? -9 : 7) * scale - bar / 2) * u)
            if face.ring != .none, showsContent {
                LineGauge(face: face, now: now, target: config.chargeTarget, thickness: face.bento.gaugeThickness)
                    .frame(width: (size.width - 56) * u, height: 24 * u)
                    .offset(y: (size.height / 2 - 26) * u)
            }
        }
        .frame(width: size.width * u, height: size.height * u)
    }
}

/// Puissance ou batterie, en ligne.
struct LineGauge: View {
    @Environment(\.look) private var look
    let face: Face
    let now: Snapshot
    let target: Int
    let thickness: Double

    /// Place du zéro : la récupération prend moins de place que l'accélération.
    private static let zero = 0.3

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, u = look.u, thick = thickness * u
            ZStack {
                Capsule().fill(look.line).frame(width: w, height: max(3 * u, thick * 0.5))
                if face.ring == .battery {
                    let fraction = Complication.battery.reading(now).fraction
                    bar(0, w * (fraction ?? 0), w, thick, look.color(now.level(.battery)) ?? look.color(.energy))
                        .opacity(fraction == nil ? 0 : 1)
                    mark(w * CGFloat(target) / 100, w)
                } else {
                    let power = now.state.power ?? 0, part = PowerScale.fraction(power), zero = w * Self.zero
                    bar(power < 0 ? zero * (1 - part) : zero, power < 0 ? zero : zero + (w - zero) * part, w, thick,
                        look.color(power < 0 ? .energy : .power))
                        .opacity(now.state.power == nil ? 0 : 1)
                        .animation(.linear(duration: 0.12), value: power)
                    mark(zero, w)
                }
            }
            .frame(width: w, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func bar(_ from: CGFloat, _ to: CGFloat, _ width: CGFloat, _ thick: CGFloat, _ color: Color) -> some View {
        Capsule().fill(color).frame(width: max(thick, to - from), height: thick)
            .offset(x: (from + to) / 2 - width / 2)
    }

    private func mark(_ x: CGFloat, _ width: CGFloat) -> some View {
        Capsule().fill(look.text).frame(width: 3 * look.u, height: 22 * look.u).offset(x: x - width / 2)
    }
}

/// Une phrase dans la bande : trajet ou alerte.
struct BentoMessage: View {
    @Environment(\.look) private var look
    let text: String
    let color: Color

    var body: some View {
        Text(text).font(.system(size: 22 * look.u)).monospacedDigit().foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 14 * look.u)
    }
}
