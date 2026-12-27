import SwiftUI
import DashCore

/// Couleurs et échelle communes. Les vues sont dessinées sur une grille de 1000 × 463.
struct Look: Equatable {
    static let size = CGSize(width: 1000, height: 463)

    var u: CGFloat = 0.85
    var dark = true
    var mode = ColorMode.mono
    var accent = Accent.blue
    /// Sur une carte pleine de couleur : gris remplacés par des transparences du texte.
    var onColor = false
    /// Fond déjà à la couleur de l'alerte : le texte reste neutre.
    var hidesLevels = false

    var background: Color { dark ? .black : .white }
    var text: Color { dark ? .white : Color(hex: 0x111111) }
    var muted: Color { onColor ? text.opacity(0.78) : Color(hex: dark ? 0x9A9A9A : 0x5E5E5E) }
    var line: Color { onColor ? text.opacity(0.24) : Color(hex: dark ? 0x383838 : 0xCFCFCF) }
    var tile: Color { Color(hex: dark ? 0x161616 : 0xF1F1F1) }
    /// Les alertes gardent leur couleur, même en noir et blanc.
    var warning: Color { Color(hex: dark ? 0xEF9F27 : 0x854F0B) }

    var critical: Color { Color(hex: dark ? 0xFF453A : 0xC01818) }

    /// Couleur d'alerte, prioritaire sur le mode de couleur.
    func color(_ level: Level) -> Color? {
        guard !hidesLevels else { return nil }
        switch level {
        case .normal: return nil
        case .warning: return warning
        case .critical: return critical
        }
    }

    func color(_ family: Family) -> Color {
        switch mode {
        case .mono: return text
        case .single: return color(accent)
        case .byType:
            switch family {
            case .energy: return color(.teal)
            case .power: return color(.blue)
            case .temperature: return color(.coral)
            case .trip: return color(.purple)
            }
        }
    }

    func color(_ accent: Accent) -> Color {
        switch accent {
        case .blue: return Color(hex: dark ? 0x85B7EB : 0x185FA5)
        case .teal: return Color(hex: dark ? 0x5DCAA5 : 0x0F6E56)
        case .purple: return Color(hex: dark ? 0xAFA9EC : 0x534AB7)
        case .pink: return Color(hex: dark ? 0xED93B1 : 0x993556)
        case .coral: return Color(hex: dark ? 0xF0997B : 0x993C1D)
        }
    }
}

extension Accent {
    var title: String {
        switch self {
        case .blue: return "Bleu"
        case .teal: return "Turquoise"
        case .purple: return "Violet"
        case .pink: return "Rose"
        case .coral: return "Corail"
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look() }
extension EnvironmentValues {
    var look: Look {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

/// Arc dont la longueur s'anime. Angles en degrés, sens horaire à l'écran.
struct Arc: Shape {
    var start: Double
    var sweep: Double
    var animatableData: Double {
        get { sweep }
        set { sweep = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path { p in
            p.addRelativeArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
                             startAngle: .degrees(start), delta: .degrees(sweep))
        }
    }
}

/// Texte de valeur avec son unité.
struct ValueText: View {
    @Environment(\.look) private var look
    let reading: Reading
    var size: CGFloat = 28
    var level = Level.normal

    var body: some View {
        (Text(reading.value).font(.system(size: size * look.u, weight: .medium))
         + Text(reading.unit.isEmpty ? "" : " \(reading.unit)").font(.system(size: size * 0.68 * look.u)))
            .monospacedDigit()
            .foregroundStyle(look.color(level) ?? look.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

struct Caption: View {
    @Environment(\.look) private var look
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 17 * look.u)).foregroundStyle(look.muted)
            .lineLimit(1).minimumScaleFactor(0.7)
    }
}
