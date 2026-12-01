import AVFoundation
import CoreMedia
import Foundation
import SoundAnalysis

/// Listens to the microphone stream for sounds you should not miss (doorbell, knock, alarms,
/// sirens, a baby crying, a car horn) and tells you about them. Uses Apple's built-in
/// on-device sound classifier; nothing leaves the phone.
final class SoundAlerts: NSObject, SNResultsObserving {
    var enabled = false
    var onAlert: ((String) -> Void)?

    /// Classifier label -> what EDITH says.
    static let watched: [String: String] = [
        "door_bell": "Doorbell.", "doorbell": "Doorbell.", "knock": "Someone's knocking.",
        "smoke_detector": "Smoke alarm!", "fire_alarm": "Fire alarm!", "alarm_clock": "An alarm is going off.",
        "siren": "Siren nearby.", "emergency_vehicle": "Emergency vehicle nearby.", "police_siren": "Police siren nearby.",
        "ambulance_siren": "Ambulance siren nearby.", "fire_engine_siren": "Fire engine nearby.",
        "baby_crying": "A baby is crying.", "car_horn": "Car horn.", "dog_bark": "A dog is barking.",
        "telephone_bell_ringing": "A phone is ringing.", "glass_breaking": "Something just broke."
    ]

    private var analyzer: SNAudioStreamAnalyzer?
    private var format: AVAudioFormat?
    private let queue = DispatchQueue(label: "edith.sounds")
    private var lastSaid: [String: Date] = [:]

    /// Called from the microphone tap (audio thread).
    func feed(_ buffer: AVAudioPCMBuffer, at time: AVAudioFramePosition) {
        guard enabled else { return }
        queue.async { [weak self] in
            guard let self = self else { return }
            if self.analyzer == nil || self.format != buffer.format {
                self.setUp(buffer.format)
            }
            self.analyzer?.analyze(buffer, atAudioFramePosition: time)
        }
    }

    private func setUp(_ f: AVAudioFormat) {
        format = f
        let a = SNAudioStreamAnalyzer(format: f)
        do {
            let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
            request.windowDuration = CMTime(seconds: 1.5, preferredTimescale: 48_000)
            request.overlapFactor = 0.5
            try a.add(request, withObserver: self)
            analyzer = a
        } catch {
            analyzer = nil
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.analyzer?.removeAllRequests()
            self?.analyzer = nil
        }
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let r = result as? SNClassificationResult else { return }
        for c in r.classifications.prefix(3) where c.confidence > 0.75 {
            guard let line = Self.watched[c.identifier] else { continue }
            let now = Date()
            if let last = lastSaid[c.identifier], now.timeIntervalSince(last) < 45 { continue }
            lastSaid[c.identifier] = now
            DispatchQueue.main.async { self.onAlert?(line) }
            return
        }
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {
        analyzer = nil
    }
}
