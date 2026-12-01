import Foundation
import HealthKit

/// Heart rate from Apple Health. AirPods Pro 3 write heart rate to Health during workouts,
/// so does an Apple Watch; EDITH reads the latest sample and the trend.
enum Pulse {
    private static let store = HKHealthStore()

    static func latest() async -> String {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKObjectType.quantityType(forIdentifier: .heartRate) else {
            return "Heart rate isn't available on this iPhone."
        }
        do {
            try await store.requestAuthorization(toShare: [], read: [type])
        } catch {
            return "I couldn't get access to Apple Health. Allow EDITH to read heart rate in the Health app."
        }
        let since = Date().addingTimeInterval(-6 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: since, end: Date())
        let samples: [HKQuantitySample] = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: predicate, limit: 200,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, s, _ in
                cont.resume(returning: (s as? [HKQuantitySample]) ?? [])
            }
            store.execute(q)
        }
        let unit = HKUnit.count().unitDivided(by: .minute())
        guard let last = samples.first else {
            return "No heart rate in the last six hours. AirPods Pro 3 measure it during a workout: start one in the Fitness app, or wear your Watch."
        }
        let bpm = Int(last.quantity.doubleValue(for: unit).rounded())
        let mins = Int(Date().timeIntervalSince(last.endDate) / 60)
        let when = mins < 2 ? "just now" : "\(mins) minutes ago"
        let source = last.sourceRevision.source.name
        let values = samples.map { $0.quantity.doubleValue(for: unit) }
        var line = "\(bpm) beats per minute, \(when), from \(source)."
        if values.count >= 5, let lo = values.min(), let hi = values.max() {
            line += " Over the last six hours it ranged from \(Int(lo)) to \(Int(hi))."
        }
        return line
    }
}
