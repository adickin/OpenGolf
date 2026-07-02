import Foundation
import CoreLocation

// MARK: - Errors

enum LocationError: Error, LocalizedError {
    case denied
    case restricted
    case unavailable

    var errorDescription: String? {
        switch self {
        case .denied:      return "Location access was denied. Enable it in Settings."
        case .restricted:  return "Location access is restricted on this device."
        case .unavailable: return "Location is currently unavailable."
        }
    }
}

// MARK: - Service

/// Wraps `CLLocationManager` and exposes location as an `AsyncStream`.
/// Must be used on the `@MainActor` since `CLLocationManager` requires it.
@MainActor
final class LocationService: NSObject {

    // MARK: - Properties

    private let manager = CLLocationManager()
    private var continuation: AsyncStream<CLLocation>.Continuation?

    /// Live stream of location updates. Begins when `startUpdating()` is called.
    private(set) var locationStream: AsyncStream<CLLocation>?

    var authorizationStatus: CLAuthorizationStatus {
        manager.authorizationStatus
    }

    // MARK: - Init

    private let smoothingWindow = 5
    private var locationBuffer: [CLLocation] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 2  // 2 m gate; GPS noise fires this regularly anyway
    }

    // MARK: - Public

    /// Requests `whenInUse` location permission and starts the update stream.
    func startUpdating() throws {
        switch manager.authorizationStatus {
        case .denied:     throw LocationError.denied
        case .restricted: throw LocationError.restricted
        default: break
        }

        // makeStream avoids Sendable issues with weak self in onTermination closures.
        // Cleanup is handled explicitly in stopUpdating().
        let (stream, continuation) = AsyncStream.makeStream(of: CLLocation.self)
        self.continuation = continuation
        locationStream = stream

        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.startUpdatingLocation()
        }
    }

    func stopUpdating() {
        manager.stopUpdatingLocation()
        continuation?.finish()
        continuation = nil
        locationStream = nil
    }

    // MARK: - Distance helpers

    /// Distance in metres from a coordinate to another.
    static func distanceMetres(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let origin = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let target = CLLocation(latitude: to.latitude, longitude: to.longitude)
        return origin.distance(from: target)
    }

    /// Distance in yards from a coordinate to another.
    static func distanceYards(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        distanceMetres(from: from, to: to) * 1.09361
    }
}

// MARK: - CLLocationManagerDelegate
// @preconcurrency suppresses Swift 6 isolation warnings for delegate methods,
// which CLLocationManager calls on the main thread by default.

extension LocationService: @preconcurrency CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        guard location.horizontalAccuracy > 0, location.horizontalAccuracy < 25 else { return }

        locationBuffer.append(location)
        if locationBuffer.count > smoothingWindow { locationBuffer.removeFirst() }

        let n = Double(locationBuffer.count)
        let avgLat = locationBuffer.map(\.coordinate.latitude).reduce(0, +)  / n
        let avgLon = locationBuffer.map(\.coordinate.longitude).reduce(0, +) / n
        let smoothed = CLLocation(latitude: avgLat, longitude: avgLon)

        _ = continuation?.yield(smoothed)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        case .denied:
            continuation?.finish()
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[LocationService] error: \(error.localizedDescription)")
    }
}
