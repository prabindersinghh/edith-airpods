import CoreLocation
import Foundation

/// "Remember this place: blue door next to the bakery." Notes pinned to where you stood,
/// and read back when you come near again or ask "what did I note here?".
final class PlaceNotes: NSObject, CLLocationManagerDelegate {
    struct Note: Codable {
        var text: String
        var lat: Double
        var lon: Double
        var at: Date
    }

    private let manager = CLLocationManager()
    private var waiting: [(CLLocation?) -> Void] = []
    private let key = "placeNotes"

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    private(set) var notes: [Note] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
            return (try? JSONDecoder().decode([Note].self, from: data)) ?? []
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    func here() async -> CLLocation? {
        await withCheckedContinuation { cont in
            DispatchQueue.main.async {
                self.waiting.append { cont.resume(returning: $0) }
                if self.manager.authorizationStatus == .notDetermined {
                    self.manager.requestWhenInUseAuthorization()
                }
                self.manager.requestLocation()
            }
        }
    }

    func save(_ text: String) async -> String {
        guard let loc = await here() else { return "I couldn't get your location. Allow location for EDITH in Settings." }
        var all = notes
        all.append(Note(text: text, lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, at: Date()))
        notes = Array(all.suffix(500))
        return "Saved to this spot."
    }

    func nearby(radius: Double = 150) async -> String {
        guard let loc = await here() else { return "I couldn't get your location." }
        let close = notes
            .map { ($0, loc.distance(from: CLLocation(latitude: $0.lat, longitude: $0.lon))) }
            .filter { $0.1 < radius }
            .sorted { $0.0.at > $1.0.at }
        guard !close.isEmpty else {
            if let last = notes.last {
                let d = loc.distance(from: CLLocation(latitude: last.lat, longitude: last.lon))
                let away = d > 1000 ? String(format: "%.1f kilometres", d / 1000) : "\(Int(d)) metres"
                return "Nothing noted right here. Your last note, \"\(last.text)\", is \(away) away."
            }
            return "You haven't noted anything here."
        }
        let f = RelativeDateTimeFormatter()
        return close.prefix(3).map { "\($0.0.text), \(f.localizedString(for: $0.0.at, relativeTo: Date())), \(Int($0.1)) metres away" }
            .joined(separator: ". ")
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let w = waiting
        waiting = []
        w.forEach { $0(locations.last) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let w = waiting
        waiting = []
        w.forEach { $0(nil) }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if !waiting.isEmpty { manager.requestLocation() }
    }
}
