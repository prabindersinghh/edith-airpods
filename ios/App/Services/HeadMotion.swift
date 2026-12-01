import CoreMotion
import EdithCore
import Foundation

/// AirPods head motion (public API: CMHeadphoneMotionManager) turned into silent commands,
/// plus the numbers for the AirPods tab: wear time, posture, which bud is sending.
final class HeadMotion: NSObject, ObservableObject, CMHeadphoneMotionManagerDelegate {
    @Published private(set) var isStreaming = false
    @Published private(set) var rateHz: Double = 0
    @Published private(set) var rollDeg: Double = 0
    @Published private(set) var pitchDeg: Double = 0
    @Published private(set) var yawDeg: Double = 0
    @Published private(set) var lastGesture = "-"
    @Published private(set) var lastError = ""
    @Published private(set) var sensorBud = "-"
    @Published private(set) var gestureCount = 0
    /// Seconds with motion streaming from the AirPods (in the ears) since the app started.
    @Published private(set) var wearSeconds: Double = 0
    @Published private(set) var uprightSeconds: Double = 0
    @Published private(set) var tiltedSeconds: Double = 0

    var onGesture: ((HeadGesture) -> Void)?
    /// Once a second while streaming: how far the head has dropped from upright, in degrees
    /// (nil until upright is known). Drives the posture coach.
    var onPostureSecond: ((Double?) -> Void)?
    /// Every sample (about 25 Hz): yaw and pitch in radians, for the laptop head mouse.
    var onAngles: ((Double, Double) -> Void)?
    /// Every raw attitude sample, for the 3D view. Not published: the 3D view draws itself.
    var onAttitude: ((CMAttitude) -> Void)?

    private let manager = CMHeadphoneMotionManager()
    private let detector = GestureDetector()
    private var lastSampleAt: Date?
    private var lastTimestamp: TimeInterval?
    private var count = 0
    private var countStart = Date()
    private var watchdog: Timer?

    // Posture, accumulated privately and published once a second.
    private var uprightPitch: Double?
    private var wear = 0.0, upright = 0.0, tilted = 0.0
    private var latestRoll = 0.0, latestPitch = 0.0, latestYaw = 0.0
    private var latestBud = "-"

    override init() {
        super.init()
        manager.delegate = self
    }

    func configure(sensitivity: Double, swapTilt: Bool) {
        var c = GestureConfig().scaled(max(0.5, min(2.0, sensitivity)))
        c.swapTilt = swapTilt
        detector.config = c
    }

    var isRunning: Bool { manager.isDeviceMotionActive }

    func start() {
        guard manager.isDeviceMotionAvailable else {
            lastError = "Head motion is not available on this iPhone."
            return
        }
        guard !manager.isDeviceMotionActive else { return }
        detector.reset()
        lastTimestamp = nil
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self = self else { return }
            if let error = error {
                self.lastError = error.localizedDescription
                return
            }
            guard let m = motion else { return }
            self.handle(m)
        }
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.publishSecond()
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        watchdog?.invalidate()
        watchdog = nil
        isStreaming = false
        rateHz = 0
    }

    /// "This is me sitting straight": posture is measured from here.
    func setUpright() {
        uprightPitch = latestPitch
    }

    private func publishSecond() {
        let elapsed = Date().timeIntervalSince(countStart)
        rateHz = elapsed > 0 ? Double(count) / elapsed : 0
        count = 0
        countStart = Date()
        if let last = lastSampleAt, Date().timeIntervalSince(last) > 1.5, isStreaming {
            isStreaming = false
            detector.reset()
        }
        let deg = 180.0 / Double.pi
        rollDeg = latestRoll * deg
        pitchDeg = latestPitch * deg
        yawDeg = latestYaw * deg
        if sensorBud != latestBud { sensorBud = latestBud }
        wearSeconds = wear
        uprightSeconds = upright
        tiltedSeconds = tilted
        if isStreaming {
            let dev = uprightPitch.map { abs(GestureDetector.wrap(latestPitch - $0)) * deg }
            onPostureSecond?(dev)
        }
    }

    private func handle(_ m: CMDeviceMotion) {
        count += 1
        lastSampleAt = Date()
        if !isStreaming {
            isStreaming = true
            lastError = ""
        }
        let a = m.attitude
        latestRoll = a.roll
        latestPitch = a.pitch
        latestYaw = a.yaw
        switch m.sensorLocation {
        case .headphoneLeft: latestBud = "Left"
        case .headphoneRight: latestBud = "Right"
        default: latestBud = "Default"
        }

        // Wear time and posture.
        if let previous = lastTimestamp {
            let dt = m.timestamp - previous
            if dt > 0 && dt < 0.5 {
                wear += dt
                if uprightPitch == nil && wear > 3 { uprightPitch = a.pitch }
                if let base = uprightPitch {
                    if abs(GestureDetector.wrap(a.pitch - base)) * 180 / .pi > 15 {
                        tilted += dt
                    } else {
                        upright += dt
                    }
                }
            }
        }
        lastTimestamp = m.timestamp

        onAttitude?(a)
        onAngles?(a.yaw, a.pitch)

        if let g = detector.process(t: m.timestamp, roll: a.roll, pitch: a.pitch, yaw: a.yaw) {
            lastGesture = g.label
            gestureCount += 1
            onGesture?(g)
        }
    }

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {}

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async {
            self.isStreaming = false
            self.detector.reset()
            self.lastTimestamp = nil
        }
    }
}
