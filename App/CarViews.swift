import SwiftUI
import DashCore

/// Voiture vue de dessus avec ses quatre roues, avant en haut.
struct WheelCar: View {
    @Environment(\.look) private var look
    /// Avant gauche, avant droite, arrière gauche, arrière droite.
    let wheels: [Color]
    /// Épaisseur des essieux, de 0 à 1 ; `nil` : pas dessinés.
    var axles: (front: Double, rear: Double)?
    var axleColor = Color.clear

    var body: some View {
        Canvas { context, size in
            let h = min(size.height, size.width / 0.56), w = h * 0.42, u = look.u
            let x = (size.width - w) / 2, y = (size.height - h) / 2, line = 2.2 * u
            let front = y + h * 0.22, rear = y + h * 0.78
            for (at, share) in [(front, axles?.front), (rear, axles?.rear)] {
                guard let share else { continue }
                var axle = Path()
                axle.move(to: CGPoint(x: x, y: at)); axle.addLine(to: CGPoint(x: x + w, y: at))
                context.stroke(axle, with: .color(axleColor), lineWidth: (2 + 14 * share) * u)
            }
            let body = Path(roundedRect: CGRect(x: x, y: y + line, width: w, height: h - 2 * line), cornerRadius: w * 0.36)
            context.stroke(body, with: .color(look.muted), lineWidth: line)
            let tire = CGSize(width: 9 * u, height: h * 0.2)
            for (i, color) in wheels.enumerated() {
                let center = CGPoint(x: i % 2 == 0 ? x : x + w, y: i < 2 ? front : rear)
                let rect = CGRect(x: center.x - tire.width / 2, y: center.y - tire.height / 2, width: tire.width, height: tire.height)
                context.fill(Path(roundedRect: rect.insetBy(dx: -2.5 * u, dy: -2.5 * u), cornerRadius: 5 * u), with: .color(look.tile))
                context.fill(Path(roundedRect: rect, cornerRadius: 3 * u), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Température de chaque frein, dans le coin de sa roue.
struct BrakesView: View {
    @Environment(\.look) private var look
    let now: Snapshot
    let tint: Color

    var body: some View {
        let b = now.brakes, temps = [b?.frontLeft, b?.frontRight, b?.rearLeft, b?.rearRight]
        VStack(spacing: 3 * look.u) {
            row(temps[0], temps[1])
            WheelCar(wheels: temps.map { $0 == nil ? look.line : look.color(now.brakeLevel($0)) ?? tint })
            row(temps[2], temps[3])
        }
    }

    private func row(_ left: Double?, _ right: Double?) -> some View {
        HStack { value(left); Spacer(minLength: 0); value(right) }
    }

    private func value(_ temp: Double?) -> some View {
        Text(temp.map { "\(Reading.number($0))°" } ?? Reading.missing)
            .font(.system(size: 19 * look.u, weight: .medium)).monospacedDigit()
            .foregroundStyle(look.color(now.brakeLevel(temp)) ?? look.text).fixedSize()
    }
}

/// Répartition du couple entre l'avant et l'arrière.
struct TorqueView: View {
    @Environment(\.look) private var look
    let now: Snapshot
    let tint: Color
    var large = false

    var body: some View {
        let u = look.u, front = now.frontShare, rear = front.map { 1 - $0 }
        if large {
            HStack(spacing: 6 * u) {
                WheelCar(wheels: Array(repeating: look.muted, count: 4), axles: front.map { ($0, 1 - $0) }, axleColor: tint)
                    .frame(width: 58 * u)
                GeometryReader { geo in
                    label(front, now.frontTorque).position(x: geo.size.width / 2, y: geo.size.height * 0.22)
                    label(rear, now.rearTorque).position(x: geo.size.width / 2, y: geo.size.height * 0.78)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6 * u) {
                HStack { Caption("Avant"); Spacer(minLength: 0); Caption("Arrière") }
                GeometryReader { geo in
                    HStack(spacing: 3 * u) {
                        Capsule().fill(front == nil ? look.line : tint)
                            .frame(width: max(6 * u, (geo.size.width - 3 * u) * (front ?? 0.5)))
                        Capsule().fill(front == nil ? look.line : look.muted)
                    }
                }
                .frame(height: 7 * u)
                HStack { share(front, 21); Spacer(minLength: 0); share(rear, 21) }
            }
        }
    }

    private func share(_ value: Double?, _ size: CGFloat) -> some View {
        Text(value.map { "\(Reading.number($0 * 100)) %" } ?? Reading.missing)
            .font(.system(size: size * look.u, weight: .medium)).monospacedDigit().foregroundStyle(look.text).fixedSize()
    }

    private func label(_ part: Double?, _ torque: Double?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            share(part, 20)
            Caption(torque.map { "\(Reading.number($0)) Nm" } ?? Reading.missing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Rose des vents : la flèche montre le sens de la route, le nord reste en haut.
struct CompassDial: View {
    @Environment(\.look) private var look
    let heading: Double?
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2, u = look.u, font = max(11 * u, r * 0.26)
            ZStack {
                Circle().stroke(look.line, lineWidth: 2 * u)
                ForEach(Array(["N", "E", "S", "O"].enumerated()), id: \.offset) { i, letter in
                    let a = Double(i) * .pi / 2
                    Text(letter).font(.system(size: font, weight: i == 0 ? .bold : .regular))
                        .foregroundStyle(i == 0 ? look.text : look.muted)
                        .offset(x: sin(a) * (r - font * 0.8), y: -cos(a) * (r - font * 0.8))
                }
                if let heading {
                    Image(systemName: "location.north.fill").font(.system(size: r * 0.62)).foregroundStyle(tint)
                        .rotationEffect(.degrees(heading))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityHidden(true)
    }
}

/// Distance de suivi en traits, comme sur l'écran de la voiture.
struct FollowBars: View {
    @Environment(\.look) private var look
    let distance: Int?
    let tint: Color

    var body: some View {
        HStack(spacing: 3 * look.u) {
            ForEach(1...7, id: \.self) { i in
                Capsule().fill(i <= distance ?? 0 ? tint : look.line).frame(width: 9 * look.u, height: 6 * look.u)
            }
        }
        .accessibilityLabel("Distance \(distance.map(String.init) ?? "inconnue")")
    }
}
