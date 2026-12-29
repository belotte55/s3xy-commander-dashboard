import SwiftUI
import DashCore

/// Un emplacement avec tout ce qu'il faut pour le dessiner. Pendant un fondu, l'ancien
/// cadran reste à l'écran : il ne doit pas aller relire le nouveau, qui peut avoir moins de places.
struct Placed: Identifiable {
    let id: SlotRef
    let item: Complication
    let size: ComplicationSize
    /// Sur la grille de 1000 × 463.
    let rect: CGRect
}

/// Place de chaque élément d'un cadran, commune à l'écran et aux aperçus.
enum FaceLayout {
    static let center = CGPoint(x: 500, y: 231)
    static let columnTop: CGFloat = 89, columnHeight: CGFloat = 284, columnWidth: CGFloat = 140
    static let leftX: CGFloat = 68, rightX: CGFloat = 792

    static let gauges: [(start: Double, sweep: Double)] = [
        (183.5, 43.5), (356.5, -43.5), (176.5, -43.5), (3.5, 43.5),
    ]

    static func slots(_ face: Face, _ layout: StyleLayout) -> [Placed] {
        layout.cells.enumerated().compactMap { i, rect in
            face.item(SlotRef(.text, i)).map { Placed(id: SlotRef(.text, i), item: $0, size: .text, rect: rect) }
        }
    }

    static func slots(_ face: Face, _ bento: BentoLayout) -> [Placed] {
        guard face.style == .bento else { return slots(face) }
        let left = face.left.items.indices.map { SlotRef(.left, $0) }, right = face.right.items.indices.map { SlotRef(.right, $0) }
        let strip = face.bento.strip == .infos ? face.arcs.indices.map { SlotRef(.arc, $0) } : []
        return (strip + left + right).compactMap { slot in
            guard let item = face.item(slot), let size = face.size(slot), let rect = bento.rect(slot) else { return nil }
            return Placed(id: slot, item: item, size: size, rect: rect)
        }
    }

    private static func slots(_ face: Face) -> [Placed] {
        let arcs = face.arcStyle == .hidden ? [] : face.arcs.enumerated().map { i, item in
            Placed(id: SlotRef(.arc, i), item: item, size: .small,
                   rect: CGRect(x: i % 2 == 0 ? 164 : 732, y: i < 2 ? 13 : 389, width: 104, height: 58))
        }
        func side(_ side: Side, _ place: SlotRef.Place, x: CGFloat) -> [Placed] {
            zip(zip(side.items, side.layout.slots), frames(side.layout)).enumerated().map { i, slot in
                Placed(id: SlotRef(place, i), item: slot.0.0, size: slot.0.1, rect: slot.1.offsetBy(dx: x, dy: columnTop))
            }
        }
        // Sans les jauges, le coin profite de leur place.
        let width: CGFloat = arcs.isEmpty ? columnWidth : 92
        let corners = face.cornerStyle == .hidden ? [] : face.corners.enumerated().map { i, item in
            Placed(id: SlotRef(.corner, i), item: item, size: .corner,
                   rect: CGRect(x: i == 0 ? leftX : rightX + columnWidth - width, y: 9, width: width, height: 72))
        }
        return arcs + corners + side(face.left, .left, x: leftX) + side(face.right, .right, x: rightX)
    }

    /// Deux colonnes : les rondes vont par paires, les autres prennent toute la largeur. Le tout est centré.
    private static func frames(_ layout: SideLayout) -> [CGRect] {
        var y: CGFloat = 0, second = false
        let all = layout.slots.map { slot in
            let size = slot.size
            defer {
                if slot == .small { if second { y += size.height + 10 }; second.toggle() } else { y += size.height + 10 }
            }
            return CGRect(origin: CGPoint(x: slot == .small && second ? 74 : 0, y: y), size: size)
        }
        let height = all.map(\.maxY).max() ?? 0
        return all.map { $0.offsetBy(dx: 0, dy: (columnHeight - height) / 2) }
    }
}

struct GaugeView: View {
    @Environment(\.look) private var look
    let index: Int
    let item: Complication
    let now: Snapshot

    var body: some View {
        let u = look.u, gauge = FaceLayout.gauges[index]
        let fraction = item.reading(now).fraction
        ZStack {
            if item != .blank { Arc(start: gauge.start, sweep: gauge.sweep).stroke(look.line, lineWidth: 2 * u) }
            if let fraction {
                Arc(start: gauge.start, sweep: gauge.sweep * max(0.01, fraction))
                    .stroke(look.color(now.level(item)) ?? look.color(item.family),
                            style: StrokeStyle(lineWidth: 5 * u, lineCap: .round))
                    .animation(.linear(duration: 0.12), value: fraction)
            }
        }
        .frame(width: 548 * u, height: 548 * u)
    }
}

struct SlotContent: View {
    @Environment(\.look) private var look
    let placed: Placed
    let now: Snapshot
    let tiles: TileStyle
    var corners = CornerStyle.text
    var isEditing = false

    var body: some View {
        let u = look.u, item = placed.item
        if item == .blank {
            ZStack { if isEditing { Caption("Vide") } }
                .frame(width: placed.rect.width * u, height: placed.rect.height * u)
                .accessibilityHidden(!isEditing)
        } else if placed.id.place == .arc {
            let alignment: HorizontalAlignment = placed.id.index % 2 == 0 ? .trailing : .leading
            VStack(alignment: alignment, spacing: 0) {
                ValueText(reading: item.reading(now), level: now.level(item))
                Caption(item.title(now))
            }
            .frame(width: placed.rect.width * u, height: placed.rect.height * u,
                   alignment: Alignment(horizontal: alignment, vertical: .center))
            .accessibilityElement(children: .combine)
        } else if placed.id.place == .corner {
            corner
        } else {
            ComplicationView(item: item, size: placed.size, now: now, tiles: tiles)
        }
    }

    /// Calé sur le bord de l'écran. Une info qui n'a pas de forme ronde reste en valeur.
    private var corner: some View {
        let u = look.u, item = placed.item, isLeft = placed.id.index == 0
        return Group {
            if item == .tilt {
                TiltView(now: now)
            } else if corners == .round, item.sizes.contains(.small) {
                let full = ComplicationSize.small.size, scale = placed.rect.height / full.height
                var small = look
                let _ = small.u *= scale
                ComplicationView(item: item, size: .small, now: now).environment(\.look, small)
            } else {
                TextCell(placed: placed, now: now, face: .minimal)
            }
        }
        .frame(width: placed.rect.width * u, height: placed.rect.height * u, alignment: isLeft ? .leading : .trailing)
    }
}

/// Miniature fidèle d'un cadran, avec des valeurs figées.
struct FacePreview: View {
    @Environment(\.look) private var look
    let face: Face
    let config: DashConfig
    let width: CGFloat

    var body: some View {
        var small = look
        small.u = width / Look.size.width
        let u = small.u, now = Self.sample(for: face, config)
        return ZStack {
            small.background
            if face.style.isFree { free(u, now) } else if face.style == .bento { bento(u, now) } else { classic(u, now) }
        }
        .frame(width: width, height: Look.size.height * u)
        .clipped()
        .environment(\.look, small)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func free(_ u: CGFloat, _ now: Snapshot) -> some View {
        let layout = StyleLayout(face)
        return ZStack {
            StyleCanvas(face: face, layout: layout, now: now, config: config, item: face.center)
            ForEach(FaceLayout.slots(face, layout)) { slot in
                TextCell(placed: slot, now: now, face: face).position(x: slot.rect.midX * u, y: slot.rect.midY * u)
            }
            if face.options.showsTrip {
                BentoMessage(text: now.trip.summary, color: look.text)
                    .frame(width: layout.footerWidth * u).position(x: layout.footer.x * u, y: layout.footer.y * u)
            }
        }
    }

    private func bento(_ u: CGFloat, _ now: Snapshot) -> some View {
        let layout = BentoLayout(face, showsStrip: face.bento.strip != .hidden), center = layout.center
        return ZStack {
            BentoBackground(face: face).frame(width: center.width * u, height: center.height * u)
                .position(x: center.midX * u, y: center.midY * u)
            BentoCenter(face: face, now: now, config: config, item: face.center, size: center.size)
                .position(x: center.midX * u, y: center.midY * u)
            if let strip = layout.strip {
                ZStack {
                    BentoBackground(face: face)
                    if face.bento.strip == .trip { BentoMessage(text: now.trip.summary, color: look.text) }
                }
                .frame(width: strip.width * u, height: strip.height * u)
                .position(x: strip.midX * u, y: strip.midY * u)
            }
            ForEach(FaceLayout.slots(face, layout)) { slot in
                BentoCard(placed: slot, now: now, face: face).position(x: slot.rect.midX * u, y: slot.rect.midY * u)
            }
        }
    }

    private func classic(_ u: CGFloat, _ now: Snapshot) -> some View {
        ZStack {
            if face.arcStyle == .full {
                ForEach(0..<4, id: \.self) { i in
                    GaugeView(index: i, item: face.arcs[i], now: now)
                        .position(x: FaceLayout.center.x * u, y: FaceLayout.center.y * u)
                }
            }
            ForEach(FaceLayout.slots(face, BentoLayout(face, showsStrip: false))) { slot in
                SlotContent(placed: slot, now: now, tiles: face.tiles, corners: face.cornerStyle)
                    .position(x: slot.rect.midX * u, y: slot.rect.midY * u)
            }
            // L'aperçu montre le contenu choisi, même quand la vitesse passera devant en roulant.
            CenterView(face: face, now: now, config: config, item: face.center)
                .position(x: FaceLayout.center.x * u, y: FaceLayout.center.y * u)
        }
    }

    private static let driving = sample(from: 0, to: 35)
    private static let charging = sample(from: 58, to: 82)

    static func sample(for face: Face, _ config: DashConfig) -> Snapshot {
        var s = face.center == .speed ? driving : charging
        s.config = config
        return s
    }

    private static func sample(from: Double, to: Double) -> Snapshot {
        var s = Snapshot()
        s.journey = Simulation.journey
        s.trip = Trip(distance: 18.6, energy: 2.9, duration: 1260, regen: 0.6)
        s.tiltReady = true
        // Cinq minutes de route inventées, pour que la tendance ait une forme.
        for i in 0..<300 {
            s.trend.add(speed: 90, power: 14 + 4 * sin(Double(i) / 22) + 2 * sin(Double(i) / 9),
                        at: Date(timeIntervalSince1970: from - 300 + Double(i)))
        }
        for i in Int(from * 5)...Int(to * 5) {
            let time = Double(i) / 5, date = Date(timeIntervalSince1970: time)
            s.state = CarState(Simulation.vehicleData(at: time))
            s.recent.add(speed: s.state.speed, power: s.state.power, at: date)
            s.trend.add(speed: s.state.speed, power: s.state.power, at: date)
            if (s.state.power ?? 0) < -100, s.state.gear == "P" { s.charge.add(s.state, at: date) }
            s.history.append(s.state.power ?? 0)
            s.turn = Simulation.nextTurn(at: time); s.ahead = Simulation.ahead(at: time); s.tilt = Simulation.tilt(at: time)
            s.g = Simulation.g(at: time)
            s.phone = Simulation.phone(at: time)
            s.place = Simulation.place(at: time); s.climb.add(s.place?.altitude)
            s.trip.add(speed: s.state.speed, power: s.state.power, at: date)
            s.peaks.add(s.state)
            s.gPeaks.add(Simulation.g(at: time))
        }
        s.journey.update(s.state)
        s.history = s.history.suffix(DashModel.historyCount)
        return s
    }
}
