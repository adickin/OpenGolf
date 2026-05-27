import Foundation
import CoreLocation
import Observation

/// Manages the state of an active round of golf.
///
/// The iOS app creates a `RoundSession` when the user taps "Start Round".
/// It tracks the current hole, live GPS updates, and handles auto-advancing
/// to the next hole when the player moves away from a green.
@MainActor
@Observable
final class RoundSession {

    // MARK: - State

    enum Status {
        case idle
        case active
        case finished
    }

    private(set) var status: Status = .idle
    private(set) var round: Round?
    private(set) var currentHole: GolfHole?
    private(set) var currentLocation: CLLocation?
    private(set) var distanceToGreenMetres: Double?

    var distanceToGreenYards: Double? {
        distanceToGreenMetres.map { $0 * 1.09361 }
    }

    // MARK: - Settings (injected from user preferences)

    var autoAdvanceEnabled: Bool = true

    // MARK: - Debug GPS override (DEBUG builds only)

#if DEBUG
    /// Override the player's real GPS position for testing without hardware.
    /// Set to nil to revert to real GPS. Immediately re-evaluates distance.
    var debugFakeLocation: CLLocation? {
        didSet { updateDistance() }
    }
#endif

    /// The location used for all distance calculations.
    /// In DEBUG builds, `debugFakeLocation` takes priority when set.
    var effectiveLocation: CLLocation? {
#if DEBUG
        return debugFakeLocation ?? currentLocation
#else
        return currentLocation
#endif
    }

    // MARK: - Private

    private var locationTask: Task<Void, Never>?
    private let locationService: LocationService
    private var nearGreen = false
    private let nearGreenThreshold: Double = 30   // metres
    private let leftGreenThreshold: Double = 30   // metres from green before advancing

    // MARK: - Init

    init(locationService: LocationService) {
        self.locationService = locationService
    }

    // MARK: - Round lifecycle

    func startRound(round: Round) throws {
        guard status == .idle else { return }
        self.round = round
        self.status = .active

        // Set starting hole — closest tee to current location, or hole 1 fallback
        if let location = currentLocation {
            self.currentHole = nearestHole(to: location, in: round.course?.sortedHoles ?? [])
        } else {
            self.currentHole = round.course?.sortedHoles.first
        }

        try startLocationUpdates()
    }

    func finishRound() {
        guard status == .active else { return }
        round?.completedAt = .now
        status = .finished
        stopLocationUpdates()
    }

    /// Resets the session back to idle so a new round can be started.
    /// Call this after the active round UI has been dismissed.
    func reset() {
        status = .idle
        round = nil
        currentHole = nil
        currentLocation = nil
        distanceToGreenMetres = nil
        nearGreen = false
    }

    // MARK: - Hole navigation

    func advanceToNextHole() {
        guard let course = round?.course,
              let current = currentHole
        else { return }

        let sorted = course.sortedHoles
        if let idx = sorted.firstIndex(where: { $0.osmWayId == current.osmWayId }),
           idx + 1 < sorted.count {
            currentHole = sorted[idx + 1]
            nearGreen = false
            updateDistance()
        }
    }

    func goToPreviousHole() {
        guard let course = round?.course,
              let current = currentHole
        else { return }

        let sorted = course.sortedHoles
        if let idx = sorted.firstIndex(where: { $0.osmWayId == current.osmWayId }),
           idx > 0 {
            currentHole = sorted[idx - 1]
            nearGreen = false
            updateDistance()
        }
    }

    func selectHole(_ hole: GolfHole) {
        currentHole = hole
        nearGreen = false
        updateDistance()
    }

    /// Jump to the hole matching the given ref number — used for Watch-initiated hole changes.
    func setCurrentHoleByRef(_ ref: Int) {
        guard let hole = round?.course?.sortedHoles.first(where: { $0.ref == ref }) else { return }
        selectHole(hole)
    }

    // MARK: - Private

    private func startLocationUpdates() throws {
        try locationService.startUpdating()

        locationTask = Task { [weak self] in
            guard let stream = self?.locationService.locationStream else { return }
            for await location in stream {
                self?.handleLocationUpdate(location)
            }
        }
    }

    private func stopLocationUpdates() {
        locationTask?.cancel()
        locationTask = nil
        locationService.stopUpdating()
    }

    private func handleLocationUpdate(_ location: CLLocation) {
        currentLocation = location
        updateDistance()

        guard autoAdvanceEnabled, let hole = currentHole else { return }

        let distToGreen = hole.distanceToGreen(from: location)

        if distToGreen < nearGreenThreshold {
            nearGreen = true
        } else if nearGreen && distToGreen > leftGreenThreshold {
            // Was near green, now moved away — auto-advance
            nearGreen = false
            advanceToNextHole()
        }
    }

    private func updateDistance() {
        guard let location = effectiveLocation, let hole = currentHole else {
            distanceToGreenMetres = nil
            return
        }
        distanceToGreenMetres = hole.distanceToGreen(from: location)
    }

    private func nearestHole(to location: CLLocation, in holes: [GolfHole]) -> GolfHole? {
        holes.min(by: {
            let a = CLLocation(latitude: $0.teeLat, longitude: $0.teeLon)
            let b = CLLocation(latitude: $1.teeLat, longitude: $1.teeLon)
            return location.distance(from: a) < location.distance(from: b)
        })
    }
}
