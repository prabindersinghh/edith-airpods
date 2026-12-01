import CoreLocation
import Foundation
import MapKit

/// Spoken walking directions: "walk me to Sector 17 market". EDITH finds the place, plans a
/// walking route and speaks each turn as you reach it, phone in pocket.
final class WalkGuide: NSObject, CLLocationManagerDelegate {
    var onSay: ((String) -> Void)?
    private(set) var active = false

    private let manager = CLLocationManager()
    private var steps: [MKRoute.Step] = []
    private var next = 0
    private var destination = ""
    private var announcedSoon = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = .fitness
    }

    func start(to place: String) async -> String {
        if manager.authorizationStatus == .notDetermined {
            await MainActor.run { manager.requestWhenInUseAuthorization() }
        }
        let search = MKLocalSearch.Request()
        search.naturalLanguageQuery = place
        if let here = manager.location { search.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 20_000, longitudinalMeters: 20_000) }
        guard let item = try? await MKLocalSearch(request: search).start().mapItems.first else {
            return "I couldn't find \(place)."
        }
        let req = MKDirections.Request()
        req.source = MKMapItem.forCurrentLocation()
        req.destination = item
        req.transportType = .walking
        guard let route = try? await MKDirections(request: req).calculate().routes.first else {
            return "I found \(item.name ?? place), but couldn't plan a walking route."
        }
        steps = route.steps.filter { !$0.instructions.isEmpty }
        next = 0
        announcedSoon = false
        destination = item.name ?? place
        active = true
        await MainActor.run {
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
            manager.startUpdatingLocation()
        }
        let mins = Int((route.expectedTravelTime / 60).rounded())
        let first = steps.first?.instructions ?? "Start walking"
        return "\(destination), \(Self.distance(route.distance)), about \(mins) minutes on foot. \(first)."
    }

    func stop() {
        active = false
        steps = []
        manager.stopUpdatingLocation()
    }

    static func distance(_ m: CLLocationDistance) -> String {
        m >= 1000 ? String(format: "%.1f kilometres", m / 1000) : "\(Int((m / 10).rounded() * 10)) metres"
    }

    private func endPoint(_ s: MKRoute.Step) -> CLLocation? {
        let n = s.polyline.pointCount
        guard n > 0 else { return nil }
        let c = s.polyline.points()[0].coordinate
        return CLLocation(latitude: c.latitude, longitude: c.longitude)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard active, let here = locations.last, steps.indices.contains(next) else { return }
        // The step to announce starts where the previous one ends: its polyline's first point.
        let step = steps[next]
        guard let at = endPoint(step) else { next += 1; return }
        let d = here.distance(from: at)
        if d < 60, !announcedSoon, next > 0 {
            announcedSoon = true
            onSay?("In \(Int((d / 10).rounded() * 10)) metres, \(step.instructions.lowercased()).")
        }
        if d < 15 {
            if next > 0 { onSay?(step.instructions + ".") }
            next += 1
            announcedSoon = false
            if next >= steps.count {
                onSay?("You've arrived at \(destination).")
                stop()
            }
        }
    }
}
