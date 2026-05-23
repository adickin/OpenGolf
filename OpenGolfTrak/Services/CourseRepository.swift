import Foundation
import SwiftData
import CoreLocation

/// Single source of truth for course data.
/// Checks the local SwiftData cache first; falls back to Overpass if missing or stale.
@MainActor
final class CourseRepository {

    private let context: ModelContext
    private let overpass: OverpassService

    init(context: ModelContext, overpass: OverpassService = OverpassService()) {
        self.context = context
        self.overpass = overpass
    }

    // MARK: - Nearby courses

    /// Returns courses near the given location. Hits cache first; fetches from
    /// Overpass only if the cache is empty or older than 24 hours.
    func nearbyCourses(
        near location: CLLocationCoordinate2D,
        forceRefresh: Bool = false
    ) async throws -> [GolfCourse] {
        let cached = try cachedCourses()

        if !cached.isEmpty && !forceRefresh && !isCourseListStale() {
            return cached.sorted { distanceTo($0, from: location) < distanceTo($1, from: location) }
        }

        // Fetch from Overpass
        let elements = try await overpass.nearbyCourses(near: location)
        let courses = try upsertCourses(from: elements)
        return courses.sorted { distanceTo($0, from: location) < distanceTo($1, from: location) }
    }

    // MARK: - Full course detail

    /// Fetches full hole and feature data for a course.
    /// Uses cache if available and not stale; otherwise fetches from Overpass.
    func loadCourseDetail(_ course: GolfCourse, forceRefresh: Bool = false) async throws {
        guard !course.isFullyLoaded || course.isCacheStale || forceRefresh else { return }

        // Need boundary to do spatial containment query
        guard !course.boundaryCoords.isEmpty else {
            // Boundary not yet loaded — fetch the course way first
            // TODO: fetch boundary in a lightweight pre-pass
            return
        }

        let elements = try await overpass.courseDetail(
            osmWayId: course.osmWayId,
            boundary: course.boundaryCoords
        )
        try parseHoles(from: elements, into: course)
        course.lastFetchedAt = .now
        try context.save()
    }

    // MARK: - Search

    func searchCourses(
        named query: String,
        near location: CLLocationCoordinate2D
    ) async throws -> [GolfCourse] {
        let elements = try await overpass.searchCourses(named: query, near: location)
        return try upsertCourses(from: elements)
    }

    // MARK: - Private helpers

    private func cachedCourses() throws -> [GolfCourse] {
        let descriptor = FetchDescriptor<GolfCourse>(
            sortBy: [SortDescriptor(\.name)]
        )
        return try context.fetch(descriptor)
    }

    private func isCourseListStale() -> Bool {
        // Consider the list stale if the oldest entry is > 24 hours
        let cutoff = Calendar.current.date(byAdding: .hour, value: -24, to: .now)!
        let descriptor = FetchDescriptor<GolfCourse>(
            predicate: #Predicate { $0.lastFetchedAt < cutoff }
        )
        return (try? context.fetchCount(descriptor)).map { $0 > 0 } ?? false
    }

    @discardableResult
    private func upsertCourses(from elements: [OverpassElement]) throws -> [GolfCourse] {
        var results: [GolfCourse] = []

        for element in elements {
            guard element.type == "way" || element.type == "relation",
                  let tags = element.tags,
                  let name = tags["name"]
            else { continue }

            let center = element.center
            let centerLat = center?.lat ?? element.geometry?.first?.lat ?? 0
            let centerLon = center?.lon ?? element.geometry?.first?.lon ?? 0

            // Check if already cached
            let id = element.id
            let existing = try context.fetch(
                FetchDescriptor<GolfCourse>(predicate: #Predicate { $0.osmWayId == id })
            ).first

            if let course = existing {
                // Update metadata in case OSM data changed
                course.name = name
                course.address = tags["addr:full"] ?? tags["addr:street"]
                course.phone = tags["phone"] ?? tags["contact:phone"]
                course.website = tags["website"] ?? tags["contact:website"]
                course.courseOperator = tags["operator"]
                course.centerLat = centerLat
                course.centerLon = centerLon
                course.lastFetchedAt = .now
                results.append(course)
            } else {
                let course = GolfCourse(
                    osmWayId: element.id,
                    name: name,
                    address: tags["addr:full"] ?? tags["addr:street"],
                    phone: tags["phone"] ?? tags["contact:phone"],
                    website: tags["website"] ?? tags["contact:website"],
                    courseOperator: tags["operator"],
                    centerLat: centerLat,
                    centerLon: centerLon,
                    boundaryLats: element.geometry?.map(\.lat) ?? [],
                    boundaryLons: element.geometry?.map(\.lon) ?? []
                )
                context.insert(course)
                results.append(course)
            }
        }

        try context.save()
        return results
    }

    private func parseHoles(from elements: [OverpassElement], into course: GolfCourse) throws {
        let holeElements = elements.filter { $0.tags?["golf"] == "hole" }

        for element in holeElements {
            guard let tags = element.tags,
                  let geometry = element.geometry, geometry.count >= 2,
                  let refStr = tags["ref"], let ref = Int(refStr)
            else { continue }

            let tee   = geometry.first!
            let green = geometry.last!
            let par   = tags["par"].flatMap(Int.init)
            let handicap = tags["handicap"].flatMap(Int.init)

            // Upsert
            let osmId = element.id
            if let existing = course.holes.first(where: { $0.osmWayId == osmId }) {
                existing.ref      = ref
                existing.par      = par
                existing.handicap = handicap
                existing.teeLat   = tee.lat
                existing.teeLon   = tee.lon
                existing.greenLat = green.lat
                existing.greenLon = green.lon
            } else {
                let hole = GolfHole(
                    osmWayId: osmId,
                    ref: ref,
                    par: par,
                    handicap: handicap,
                    teeLat: tee.lat,
                    teeLon: tee.lon,
                    greenLat: green.lat,
                    greenLon: green.lon
                )
                hole.course = course
                context.insert(hole)
                course.holes.append(hole)
            }
        }
    }

    private func distanceTo(_ course: GolfCourse, from location: CLLocationCoordinate2D) -> Double {
        LocationService.distanceMetres(from: location, to: course.center)
    }
}
