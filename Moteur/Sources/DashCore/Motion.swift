import Foundation
import simd

/// Axes de la voiture dans le repère de l'iPhone, connus une fois la tare faite.
public struct CarAxes: Sendable {
    public let up, right, forward: SIMD3<Double>

    /// - Parameters:
    ///   - flat: gravité mesurée voiture à plat (la tare).
    ///   - screenRight: la droite de l'écran, face au conducteur : c'est la droite de la voiture.
    public init?(flat: SIMD3<Double>, screenRight: SIMD3<Double>) {
        guard simd_length(flat) > 0.1 else { return nil }
        let up = -simd_normalize(flat)
        let flatRight = screenRight - simd_dot(screenRight, up) * up
        guard simd_length(flatRight) > 0.3 else { return nil }
        self.up = up
        right = simd_normalize(flatRight)
        forward = simd_cross(up, right)
    }
}

/// Accélération de la voiture, en g.
public struct GForce: Equatable, Sendable {
    /// Positive en accélération, négative au freinage.
    public var forward: Double
    /// Positive quand la voiture tourne à droite.
    public var right: Double

    public init(forward: Double, right: Double) { self.forward = forward; self.right = right }

    /// `measured` : la valeur « userAcceleration » d'iOS. iOS mesure à l'envers de l'accélération :
    /// au repos il indique la gravité vers le bas, et zéro en chute libre.
    public init(measured: SIMD3<Double>, axes: CarAxes) {
        forward = -simd_dot(measured, axes.forward)
        right = -simd_dot(measured, axes.right)
    }

    public var total: Double { (forward * forward + right * right).squareRoot() }
}

public struct GPeaks: Equatable, Sendable {
    public private(set) var acceleration = 0.0, braking = 0.0, cornering = 0.0
    public init() {}
    public mutating func add(_ g: GForce) {
        acceleration = max(acceleration, g.forward)
        braking = max(braking, -g.forward)
        cornering = max(cornering, abs(g.right))
    }
}

/// Jour ou nuit, d'après les phares ou l'heure.
public struct NightDetector: Sendable {
    /// Un pont ou un appel de phares ne doit pas faire clignoter l'écran.
    static let delay: TimeInterval = 4
    public private(set) var lights = false
    private var changed: Date?

    public init() {}

    public mutating func update(_ s: CarState, at date: Date) {
        guard let on = s.lowBeam, on != lights else { changed = nil; return }
        let start = changed ?? date
        changed = start
        if date.timeIntervalSince(start) >= Self.delay { lights = on; changed = nil }
    }

    /// Heures entières ; la plage peut passer minuit.
    public static func isNight(hour: Int, from start: Int, to end: Int) -> Bool {
        start <= end ? hour >= start && hour < end : hour >= start || hour < end
    }

    public func isDimmed(_ config: DashConfig, hour: Int) -> Bool {
        switch config.dimming {
        case .never: return false
        case .lights: return lights
        case .hours: return Self.isNight(hour: hour, from: config.dimStart, to: config.dimEnd)
        }
    }
}
