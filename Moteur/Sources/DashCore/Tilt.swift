import Foundation
import simd

/// Inclinaison de la voiture par rapport à la position « à plat » mémorisée.
public struct Tilt: Equatable, Sendable {
    /// Degrés, positif quand l'avant monte.
    public var pitch: Double
    /// Degrés, positif quand la voiture penche à droite.
    public var roll: Double

    public init(pitch: Double, roll: Double) { self.pitch = pitch; self.roll = roll }

    /// - Parameters:
    ///   - gravity: gravité mesurée, dans le repère de l'iPhone.
    ///   - flat: la même, mesurée voiture à plat (la tare).
    ///   - screenRight: la droite de l'écran dans le repère de l'iPhone. L'écran étant face
    ///     au conducteur, c'est aussi la droite de la voiture.
    /// - Returns: `nil` si l'iPhone a manifestement bougé depuis la tare.
    public init?(gravity: SIMD3<Double>, flat: SIMD3<Double>, screenRight: SIMD3<Double>) {
        guard simd_length(gravity) > 0.1, let axes = CarAxes(flat: flat, screenRight: screenRight) else { return nil }
        let (up, right, forward) = (axes.up, axes.right, axes.forward)
        let sky = -simd_normalize(gravity)
        guard simd_dot(sky, up) > cos(40 * .pi / 180) else { return nil }
        pitch = asin(max(-1, min(1, simd_dot(forward, sky)))) * 180 / .pi
        roll = atan2(-simd_dot(right, sky), simd_dot(up, sky)) * 180 / .pi
    }
}
