import Foundation

/// The four silent commands EDITH reads from the AirPods' head motion.
public enum HeadGesture: String, Codable, CaseIterable {
    /// Tilt the head towards the right shoulder and hold it briefly.
    case tiltRight
    /// Tilt the head towards the left shoulder and hold it briefly.
    case tiltLeft
    /// Two quick nods.
    case doubleNod
    /// A quick "no" shake: left, right, left (or the mirror).
    case shake

    public var label: String {
        switch self {
        case .tiltRight: return "Tilt right"
        case .tiltLeft: return "Tilt left"
        case .doubleNod: return "Double nod"
        case .shake: return "Shake"
        }
    }
}

public struct GestureConfig: Equatable {
    /// Side tilt, degrees, away from the resting head position.
    public var tiltDegrees: Double = 20
    /// How long the tilt must be held, seconds.
    public var tiltHold: Double = 0.45
    /// Up/down swing for one nod, degrees.
    public var nodDegrees: Double = 11
    /// A nod longer than this is a slow look down, not a nod, seconds.
    public var nodMaxDuration: Double = 0.7
    /// Two nods must both fall inside this window, seconds.
    public var doubleNodWindow: Double = 1.3
    /// Left/right swing for a shake, degrees.
    public var shakeDegrees: Double = 13
    /// Three alternating swings must fall inside this window, seconds.
    public var shakeWindow: Double = 1.4
    /// After a gesture fires, nothing else fires for this long, seconds.
    public var refractory: Double = 1.0
    /// How quickly the resting position follows the head, seconds.
    public var baselineTau: Double = 2.5
    /// Swap left and right if the AirPods report roll the other way round.
    public var swapTilt: Bool = false

    public init() {}

    /// Scales every angle threshold. Above 1 is less sensitive, below 1 more sensitive.
    public func scaled(_ factor: Double) -> GestureConfig {
        var c = self
        c.tiltDegrees *= factor
        c.nodDegrees *= factor
        c.shakeDegrees *= factor
        return c
    }
}

/// Turns a stream of head attitude samples into discrete gestures.
///
/// Angles are compared with a slowly moving "resting" position, so the detector works
/// however the head happens to sit. Feed every sample in time order; the return value is
/// the gesture that completed on that sample, if any.
public final class GestureDetector {
    public var config: GestureConfig

    private var baseRoll = 0.0, basePitch = 0.0, baseYaw = 0.0
    private var lastT: Double?
    private var lockedUntil = -Double.infinity

    // Tilt
    private var tiltSign = 0
    private var tiltSince = 0.0
    private var tiltLatched = false

    // Nod
    private var nodActive = false
    private var nodBlocked = false
    private var nodStart = 0.0
    private var nodTimes: [Double] = []

    // Shake
    private var shakeSide = 0
    private var shakeTimes: [Double] = []

    public init(config: GestureConfig = GestureConfig()) {
        self.config = config
    }

    public func reset() {
        lastT = nil
        tiltSign = 0
        tiltLatched = false
        nodActive = false
        nodBlocked = false
        nodTimes.removeAll()
        shakeSide = 0
        shakeTimes.removeAll()
        lockedUntil = -Double.infinity
    }

    /// Smallest signed difference between two angles, radians.
    public static func wrap(_ a: Double) -> Double {
        var x = a.truncatingRemainder(dividingBy: 2 * .pi)
        if x > .pi { x -= 2 * .pi }
        if x < -.pi { x += 2 * .pi }
        return x
    }

    /// - Parameters: t in seconds; roll, pitch, yaw in radians.
    @discardableResult
    public func process(t: Double, roll: Double, pitch: Double, yaw: Double) -> HeadGesture? {
        let deg = 180.0 / Double.pi
        guard let previous = lastT else {
            lastT = t
            baseRoll = roll
            basePitch = pitch
            baseYaw = yaw
            return nil
        }
        let dt = max(0, min(0.5, t - previous))
        lastT = t

        let dRoll = Self.wrap(roll - baseRoll) * deg
        let dPitch = Self.wrap(pitch - basePitch) * deg
        let dYaw = Self.wrap(yaw - baseYaw) * deg

        // The resting position follows slowly, and freezes during a big movement so a
        // held tilt is not absorbed into it.
        let alpha = dt / (config.baselineTau + dt)
        if abs(dRoll) < config.tiltDegrees * 0.5 { baseRoll += Self.wrap(roll - baseRoll) * alpha }
        if abs(dPitch) < config.nodDegrees * 0.5 { basePitch += Self.wrap(pitch - basePitch) * alpha }
        // Yaw follows faster: turning to look at someone is not a gesture.
        let yawAlpha = dt / (config.baselineTau * 0.6 + dt)
        if abs(dYaw) < config.shakeDegrees * 0.5 || shakeTimes.count < 2 {
            baseYaw += Self.wrap(yaw - baseYaw) * yawAlpha
        }

        let locked = t < lockedUntil

        // --- Tilt and hold
        var tiltFired: HeadGesture?
        let sign = dRoll > config.tiltDegrees ? 1 : (dRoll < -config.tiltDegrees ? -1 : 0)
        if sign != 0 {
            if sign != tiltSign {
                tiltSign = sign
                tiltSince = t
            } else if !tiltLatched && t - tiltSince >= config.tiltHold && abs(dPitch) < 25 {
                tiltLatched = true
                var right = sign > 0
                if config.swapTilt { right.toggle() }
                tiltFired = right ? .tiltRight : .tiltLeft
            }
        } else if abs(dRoll) < config.tiltDegrees * 0.4 {
            tiltSign = 0
            tiltLatched = false
        }

        // --- Nods: short excursions of pitch away from rest and back
        var nodFired: HeadGesture?
        if nodBlocked {
            // A long look down was abandoned: wait for the head to come back first.
            if abs(dPitch) < config.nodDegrees * 0.4 { nodBlocked = false }
        } else if !nodActive && abs(dPitch) > config.nodDegrees {
            nodActive = true
            nodStart = t
        } else if nodActive && abs(dPitch) < config.nodDegrees * 0.4 {
            nodActive = false
            if t - nodStart <= config.nodMaxDuration {
                nodTimes.append(t)
                nodTimes.removeAll { t - $0 > config.doubleNodWindow }
                if nodTimes.count >= 2 {
                    nodTimes.removeAll()
                    nodFired = .doubleNod
                }
            }
        } else if nodActive && t - nodStart > config.nodMaxDuration * 2 {
            // A long look down: forget it.
            nodActive = false
            nodBlocked = true
        }

        // --- Shake: alternating yaw swings
        var shakeFired: HeadGesture?
        let side = dYaw > config.shakeDegrees ? 1 : (dYaw < -config.shakeDegrees ? -1 : 0)
        if side != 0 && side != shakeSide {
            shakeSide = side
            shakeTimes.append(t)
            shakeTimes.removeAll { t - $0 > config.shakeWindow }
            if shakeTimes.count >= 3 {
                shakeTimes.removeAll()
                shakeSide = 0
                shakeFired = .shake
            }
        }
        if let first = shakeTimes.first, t - first > config.shakeWindow {
            shakeTimes.removeAll()
            shakeSide = 0
        }

        guard !locked else { return nil }
        // A shake also swings pitch a little; prefer the shake.
        if let g = shakeFired ?? tiltFired ?? nodFired {
            lockedUntil = t + config.refractory
            nodTimes.removeAll()
            return g
        }
        return nil
    }
}
