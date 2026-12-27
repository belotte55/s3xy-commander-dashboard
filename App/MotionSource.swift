import CoreMotion
import UIKit
import DashCore

/// Gravité mesurée par l'iPhone, lissée pour ignorer les vibrations.
@MainActor
final class MotionSource {
    private let manager = CMMotionManager()
    private var smoothed: SIMD3<Double>?
    private var push: SIMD3<Double>?
    private static let key = "flatGravity"

    var isAvailable: Bool { manager.isDeviceMotionAvailable }
    private(set) var flat: SIMD3<Double>? = {
        guard let v = UserDefaults.standard.array(forKey: key) as? [Double], v.count == 3 else { return nil }
        return SIMD3(v[0], v[1], v[2])
    }()

    func start() {
        guard isAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 0.1
        manager.startDeviceMotionUpdates()
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        smoothed = nil; push = nil
    }

    func update() {
        guard let motion = manager.deviceMotion else { return }
        let g = motion.gravity, a = motion.userAcceleration
        let pushed = SIMD3(a.x, a.y, a.z)
        push = push.map { $0 + (pushed - $0) * 0.35 } ?? pushed
        let new = SIMD3(g.x, g.y, g.z)
        smoothed = smoothed.map { $0 + (new - $0) * 0.15 } ?? new
    }

    var tilt: Tilt? {
        guard let smoothed, let flat else { return nil }
        return Tilt(gravity: smoothed, flat: flat, screenRight: screenRight)
    }

    /// `nil` si l'iPhone a bougé depuis la tare : les axes ne seraient plus ceux de la voiture.
    var g: GForce? {
        guard tilt != nil, let push, let flat, let axes = CarAxes(flat: flat, screenRight: screenRight) else { return nil }
        return GForce(measured: push, axes: axes)
    }

    /// Axe y de l'iPhone : vers le haut en portrait, donc vers un côté en paysage.
    private var screenRight: SIMD3<Double> {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        return SIMD3(0, scene?.interfaceOrientation == .landscapeLeft ? 1 : -1, 0)
    }

    var canTare: Bool { smoothed != nil }

    func tare() {
        guard let smoothed else { return }
        flat = smoothed
        UserDefaults.standard.set([smoothed.x, smoothed.y, smoothed.z], forKey: Self.key)
    }

    func clearTare() {
        flat = nil
        UserDefaults.standard.removeObject(forKey: Self.key)
    }
}
