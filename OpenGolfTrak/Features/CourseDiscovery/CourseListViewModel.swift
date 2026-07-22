import Foundation
import CoreLocation
import Observation
import SwiftData

@MainActor
@Observable
final class CourseListViewModel {

    // MARK: - State

    enum LoadState {
        case idle
        case locating
        case loading
        case loaded
        case error(String)
    }

    private(set) var loadState: LoadState = .idle
    private(set) var courses: [GolfCourse] = []
    private(set) var userLocation: CLLocationCoordinate2D?

    var searchText: String = ""

    var filteredCourses: [GolfCourse] {
        guard !searchText.isEmpty else { return courses }
        return courses.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var isLoading: Bool {
        if case .loading = loadState { return true }
        if case .locating = loadState { return true }
        return false
    }

    var errorMessage: String? {
        if case .error(let msg) = loadState { return msg }
        return nil
    }

    // MARK: - Dependencies

    private let repository: CourseRepository
    private let locationService: LocationService
    private var locationTask: Task<Void, Never>?
    private var preloadTask: Task<Void, Never>?
    private var lastBackgroundRefresh: Date?

    /// Minimum time between silent background refreshes.
    private static let backgroundRefreshInterval: TimeInterval = 5 * 60 // 5 minutes

    // MARK: - Init

    init(repository: CourseRepository, locationService: LocationService) {
        self.repository = repository
        self.locationService = locationService
    }

    // MARK: - Actions

    func onAppear() {
        guard case .idle = loadState else { return }
        startLocatingAndLoad()
    }

    func refresh() {
        loadState = .idle
        startLocatingAndLoad()
    }

    /// Called when the app returns to the foreground.
    /// Silently re-fetches nearby courses if we have a known location and
    /// haven't refreshed in the last 5 minutes. No spinner — courses update
    /// in place so the user sees fresh data without any loading disruption.
    func appDidForeground() {
        guard case .loaded = loadState,
              let location = userLocation
        else { return }

        if let last = lastBackgroundRefresh,
           Date().timeIntervalSince(last) < Self.backgroundRefreshInterval {
            return
        }

        lastBackgroundRefresh = .now
        Task {
            if let updated = try? await repository.nearbyCourses(near: location, forceRefresh: false) {
                courses = updated
                preloadHoleData()
            }
        }
    }

    // MARK: - Private

    private func startLocatingAndLoad() {
        loadState = .locating
        locationTask?.cancel()

        locationTask = Task {
            do {
                try locationService.startUpdating()
                guard let stream = locationService.locationStream else {
                    loadState = .error("Could not start location updates.")
                    return
                }
                // Take first good location fix
                for await location in stream {
                    guard !Task.isCancelled else { return }
                    let coord = location.coordinate
                    userLocation = coord
                    locationService.stopUpdating()
                    await loadCourses(near: coord, forceRefresh: false)
                    return
                }
            } catch let error as LocationError {
                loadState = .error(error.localizedDescription)
            } catch {
                loadState = .error(error.localizedDescription)
            }
        }
    }

    private func loadCourses(near location: CLLocationCoordinate2D, forceRefresh: Bool) async {
        loadState = .loading
        do {
            courses = try await repository.nearbyCourses(near: location, forceRefresh: forceRefresh)
            loadState = .loaded
            preloadHoleData()
        } catch let error as OverpassError {
            loadState = .error(error.localizedDescription)
        } catch {
            loadState = .error(error.localizedDescription)
        }
    }

    /// Fetches full hole/feature detail for every listed course that isn't already
    /// loaded (or has gone stale), one course at a time at low priority. This is what
    /// makes the "No hole data" / "Incomplete holes" badges in CourseRowView accurate
    /// from the first launch, rather than only once the user opens each course.
    /// Sequential + low-priority so it never competes with the main thread for UI work —
    /// each course's network fetch yields at its `await`, and SwiftData relationship
    /// updates on the (already-loaded) GolfCourse instances refresh their rows in place.
    private func preloadHoleData() {
        preloadTask?.cancel()
        let toLoad = courses.filter { !$0.isFullyLoaded || $0.isCacheStale }
        guard !toLoad.isEmpty else { return }

        preloadTask = Task(priority: .utility) { [repository] in
            for course in toLoad {
                guard !Task.isCancelled else { return }
                try? await repository.loadCourseDetail(course)
            }
        }
    }

    // MARK: - Helpers

    func distance(to course: GolfCourse) -> String? {
        guard let userLocation else { return nil }
        let metres = LocationService.distanceMetres(from: userLocation, to: course.center)
        if metres < 1000 {
            return "\(Int(metres))m"
        } else {
            return String(format: "%.1f km", metres / 1000)
        }
    }
}
