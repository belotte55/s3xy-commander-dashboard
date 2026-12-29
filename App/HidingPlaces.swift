import SwiftUI
import DashCore

/// Un point sur le bord d'un bloc d'où un personnage peut sortir.
struct HidingPlace {
    let edge: CGPoint
    /// Vers l'extérieur du bloc.
    let out: CGVector
    let size: CGFloat
    /// Zone visible, ou zone cachée si `hidesInside`.
    let mask: Path
    var hidesInside = false
}

/// Cherche, pour la vue affichée, les bords de blocs à côté desquels il n'y a rien à lire.
enum HidingPlaces {
    /// Une liste par bord, pour qu'un long bord ne soit pas choisi plus souvent qu'un petit.
    static func find(_ face: Face, focused: Bool, turnRight: Bool, isEditing: Bool, isTurning: Bool, largest: CGFloat) -> [[HidingPlace]] {
        var search = Search(sizes: [116, 100, 90, 78, 66, 56, 46].filter { $0 <= largest })
        let island: CGFloat = 66
        search.busy = [CGRect(x: 0, y: 150, width: island, height: 162), CGRect(x: 1000 - island, y: 150, width: island, height: 162)]
        if face.style.isFree { free(face, focused, turnRight, isEditing, isTurning, &search) }
        else if face.style == .bento { bento(face, focused, isEditing, &search) }
        else { classic(face, focused, &search) }
        // Les bords de l'écran, partout où ils sont libres.
        search.add(CGRect(x: 60, y: 463, width: 880, height: 40), .up)
        search.add(CGRect(x: 60, y: -40, width: 880, height: 40), .down)
        search.add(CGRect(x: -40, y: 40, width: 40, height: 383), .right)
        search.add(CGRect(x: 1000, y: 40, width: 40, height: 383), .left)
        return search.found
    }

    private static func classic(_ face: Face, _ focused: Bool, _ search: inout Search) {
        let middle = FaceLayout.center, radius: CGFloat = focused ? 185 : 154
        search.circle = (middle, radius)
        search.busy += [CGRect(x: 430, y: 6, width: 140, height: 54), CGRect(x: 370, y: 396, width: 260, height: 50)]
        if !focused {
            let slots = FaceLayout.slots(face, BentoLayout(face, showsStrip: false)).filter { $0.item != .blank }
            search.busy += slots.map(\.rect)
            for slot in slots where face.tiles != .plain && (slot.size == .wide || slot.size == .large) {
                for side in Side.allCases { search.add(slot.rect, side) }
            }
        }
        // Tout autour du cercle, un quart de tour à la fois.
        for quarter in 0..<4 {
            search.add(around: middle, radius, stride(from: Double(quarter) * 90 + 6, to: Double(quarter) * 90 + 90, by: 6).map { $0 * .pi / 180 })
        }
    }

    private static func bento(_ face: Face, _ focused: Bool, _ isEditing: Bool, _ search: inout Search) {
        let layout = BentoLayout(face, showsStrip: face.bento.strip != .hidden), middle = layout.center.midX
        if focused { search.busy.append(CGRect(x: 250, y: 0, width: 500, height: 463)); return }
        search.busy += [CGRect(x: middle - 134, y: 0, width: 268, height: 300), CGRect(x: layout.center.minX, y: layout.center.maxY - 48, width: layout.center.width, height: 48)]
        if isEditing { search.busy.append(CGRect(x: middle - 146, y: 40, width: 292, height: 320)) }
        let slots = FaceLayout.slots(face, layout).filter { $0.id.place != .arc }
        search.busy += slots.map(\.rect) + [layout.strip].compactMap { $0 }
        for slot in slots { search.add(slot.rect, slot.id.place == .left ? .right : .left) }
    }

    private static func free(_ face: Face, _ focused: Bool, _ turnRight: Bool, _ isEditing: Bool, _ isTurning: Bool, _ search: inout Search) {
        let layout = StyleLayout(face, focused: focused, turnRight: turnRight), center = layout.center
        /// Demi-largeur de trois chiffres et hauteur de leur bas.
        let (half, bottom): (CGFloat, CGFloat)
        switch face.style {
        case .poster: (half, bottom) = (focused ? 270 : 240, 304)
        case .duo: (half, bottom) = (focused ? 260 : 178, 398)
        case .city: (half, bottom) = (focused ? 230 : 102, focused ? 410 : 284)
        case .ribbon: (half, bottom) = (focused ? 230 : 222, 228)
        default: (half, bottom) = (focused ? 230 : 172, 400)
        }
        search.busy.append(CGRect(x: center.midX - half, y: 0, width: 2 * half, height: bottom))
        search.busy += layout.cells
        search.busy.append(CGRect(x: layout.footer.x - layout.footerWidth / 2, y: layout.footer.y - 16, width: layout.footerWidth, height: 40))
        search.busy += [layout.map, layout.guide].compactMap { $0 }
        if isTurning, let turn = layout.turn { search.busy.append(turn) }
        if isEditing { search.busy.append(CGRect(x: layout.edit.x - 146, y: layout.edit.y - 170, width: 292, height: 340)) }
        switch face.style {
        case .ribbon:
            // Au-dessus du ruban ; ses graduations sont dessous.
            search.busy += [CGRect(x: 68, y: 238, width: 864, height: 112), CGRect(x: 420, y: 350, width: 160, height: 60)]
            search.add(CGRect(x: 100, y: 233, width: 800, height: 8), .up)
        case .poster:
            search.busy.append(CGRect(x: center.minX, y: 384, width: center.width, height: 36))
            if let gauge = layout.gauge {
                // Le panneau de limitation est au-dessus de la jauge.
                search.busy += [gauge, CGRect(x: gauge.midX - 32, y: 0, width: 64, height: gauge.minY)]
                search.add(CGRect(x: gauge.midX - 3, y: gauge.minY, width: 6, height: gauge.height), .left)
                search.add(CGRect(x: gauge.midX - 3, y: gauge.minY, width: 6, height: gauge.height), .right)
            }
        case .duo:
            if let gauge = layout.gauge { search.busy.append(gauge) }
            if !focused, let panel = layout.panel { search.add(panel.insetBy(dx: 0, dy: 20), panel.minX > 0 ? .left : .right) }
        case .city:
            if let map = layout.map { search.add(map, map.midX > center.midX ? .left : .right) }
            for cell in layout.cells.prefix(1) { search.add(CGRect(x: center.minX, y: cell.minY - 6, width: center.width, height: 10), .up) }
        default: break
        }
    }

    enum Side: CaseIterable { case up, down, left, right }

    private struct Search {
        let sizes: [CGFloat]
        var busy: [CGRect] = []
        var circle: (CGPoint, CGFloat)?
        private(set) var found: [[HidingPlace]] = []

        init(sizes: [CGFloat]) { self.sizes = sizes }

        /// La partie qui dépasse tient-elle dans un endroit vide ?
        private func isFree(_ edge: CGPoint, _ out: CGVector, _ size: CGFloat, ignoring block: CGRect?, onCircle: Bool) -> Bool {
            let half = size * 0.4, x = edge.x + out.dx * (half + 1), y = edge.y + out.dy * (half + 1)
            let box = CGRect(x: x - half, y: y - half, width: 2 * half, height: 2 * half)
            guard box.minX >= -2, box.maxX <= 1002, box.minY >= -2, box.maxY <= 465 else { return false }
            if !onCircle, let circle, hypot(x - circle.0.x, y - circle.0.y) < circle.1 + half { return false }
            return !busy.contains { $0 != block && $0.intersects(box) }
        }

        mutating func add(_ block: CGRect, _ side: Side) {
            let out: CGVector, mask: CGRect, isFlat = side == .up || side == .down
            switch side {
            case .up: out = CGVector(dx: 0, dy: -1); mask = CGRect(x: -100, y: -200, width: 1200, height: block.minY + 200)
            case .down: out = CGVector(dx: 0, dy: 1); mask = CGRect(x: -100, y: block.maxY, width: 1200, height: 800)
            case .left: out = CGVector(dx: -1, dy: 0); mask = CGRect(x: -200, y: -100, width: block.minX + 200, height: 700)
            case .right: out = CGVector(dx: 1, dy: 0); mask = CGRect(x: block.maxX, y: -100, width: 1400, height: 700)
            }
            let length = isFlat ? block.width : block.height
            for size in sizes {
                // Reste dans la longueur du bord, pour que le corps soit bien caché derrière.
                let inset = min(size * 0.42, length / 2)
                let spots = stride(from: inset, through: length - inset, by: 14).compactMap { at -> HidingPlace? in
                    let edge: CGPoint
                    switch side {
                    case .up: edge = CGPoint(x: block.minX + at, y: block.minY)
                    case .down: edge = CGPoint(x: block.minX + at, y: block.maxY)
                    case .left: edge = CGPoint(x: block.minX, y: block.minY + at)
                    case .right: edge = CGPoint(x: block.maxX, y: block.minY + at)
                    }
                    guard length >= size * 0.6, isFree(edge, out, size, ignoring: block, onCircle: false) else { return nil }
                    return HidingPlace(edge: edge, out: out, size: size, mask: Path(mask))
                }
                if !spots.isEmpty { found.append(spots); return }
            }
        }

        mutating func add(around middle: CGPoint, _ radius: CGFloat, _ angles: [Double]) {
            let mask = Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
            for size in sizes {
                let spots = angles.compactMap { a -> HidingPlace? in
                    let out = CGVector(dx: cos(a), dy: sin(a)), edge = CGPoint(x: middle.x + radius * out.dx, y: middle.y + radius * out.dy)
                    return isFree(edge, out, size, ignoring: nil, onCircle: true) ? HidingPlace(edge: edge, out: out, size: size, mask: mask, hidesInside: true) : nil
                }
                if !spots.isEmpty { found.append(spots); return }
            }
        }
    }
}
