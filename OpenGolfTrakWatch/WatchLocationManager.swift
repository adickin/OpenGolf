import Foundation
import CoreLocation
import Combine

/// Lightweight GPS wrapper for the Watch target.
/// Exposes location as a Combine publisher for use in SwiftUI views.
final class WatchLocationManager: NSObject, CLLocationManagerDelegate {

    private let manager = CLLocationManager()
    private let subject = PassthroughSubject<CLLocation, Never>()

    var locationPublisher: AnyPublisher<CLLocation, Never> {
        subject.eraseToAnyPublisher()
    }

    private(set) var lastLocation: CLLocation?

    private let smoothingWindow = 5
    private var locationBuffer: [CLLocation] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 2  // 2 m gate; GPS noise fires this regularly anyway
    }

    func start() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
    }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        // Discard readings with poor accuracy (e.g. cold GPS start)
        guard location.horizontalAccuracy > 0, location.horizontalAccuracy < 25 else { return }

        locationBuffer.append(location)
        if locationBuffer.count > smoothingWindow { locationBuffer.removeFirst() }

        let n = Double(locationBuffer.count)
        let avgLat = locationBuffer.map(\.coordinate.latitude).reduce(0, +)  / n
        let avgLon = locationBuffer.map(\.coordinate.longitude).reduce(0, +) / n
        let smoothed = CLLocation(latitude: avgLat, longitude: avgLon)

        lastLocation = smoothed
        subject.send(smoothed)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[WatchLocationManager] error: \(error.localizedDescription)")
    }
}
