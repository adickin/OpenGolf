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

    /// Returns courses near the given location, sorted by distance.
    /// Uses cache only if fresh AND the cached courses are actually near this location.
    /// If the cache contains courses from a different area (e.g. simulator default location),
    /// they are ignored and a fresh Overpass fetch is made.
    func nearbyCourses(
        near location: CLLocationCoordinate2D,
        radiusMetres: Double = 75_000,
        forceRefresh: Bool = false
    ) async throws -> [GolfCourse] {
        let nearby: (GolfCourse) -> Bool = {
            LocationService.distanceMetres(from: location, to: $0.center) <= radiusMetres
        }

        if !forceRefresh {
            let local = try cachedCourses().filter(nearby)
            if !local.isEmpty && !isCourseListStale() {
                return sorted(local, from: location)
            }
        }

        // Cache miss, stale, force-refresh, or wrong area — fetch from Overpass
        let elements = try await overpass.nearbyCourses(
            near: location,
            radiusMetres: Int(radiusMetres)
        )
        let courses = try upsertCourses(from: elements)
        return sorted(courses.filter(nearby), from: location)
    }

    // MARK: - Full course detail

    /// Fetches full hole and feature data for a course.
    /// Stores the boundary polygon, all holes, and all map features (fairways, greens, bunkers).
    func loadCourseDetail(_ course: GolfCourse, forceRefresh: Bool = false) async throws {
        guard !course.isFullyLoaded || course.isCacheStale || forceRefresh else { return }

        let elements = try await overpass.courseDetail(
            osmWayId: course.osmWayId,
            centerLat: course.centerLat,
            centerLon: course.centerLon
        )

        // The way(osmWayId) element gives us the course boundary polygon
        if let boundaryElement = elements.first(where: { $0.id == course.osmWayId }),
           let geometry = boundaryElement.geometry, !geometry.isEmpty {
            course.boundaryLats = geometry.map(\.lat)
            course.boundaryLons = geometry.map(\.lon)
        }

        // Spatially filter to this course's boundary to avoid adjacent course bleed
        let filteredElements: [OverpassElement]
        if !course.boundaryCoords.isEmpty {
            filteredElements = elements.filter { isInsideCourse($0, course: course) }
        } else {
            filteredElements = elements
        }

        try parseHoles(from: filteredElements, into: course)
        try parseFeatures(from: filteredElements, into: course)

        course.lastFetchedAt = .now
        try context.save()
    }

    // MARK: - Search

    func searchCourses(named query: String, near location: CLLocationCoordinate2D) async throws -> [GolfCourse] {
        let elements = try await overpass.searchCourses(named: query, near: location)
        return try upsertCourses(from: elements)
    }

    // MARK: - Private: upsert

    @discardableResult
    private func upsertCourses(from elements: [OverpassElement]) throws -> [GolfCourse] {
        var results: [GolfCourse] = []

        for element in elements {
            guard element.type == "way" || element.type == "relation",
                  let tags = element.tags,
                  let name = tags["name"]
            else { continue }

            let centerLat = element.center?.lat ?? element.geometry?.first?.lat ?? 0
            let centerLon = element.center?.lon ?? element.geometry?.first?.lon ?? 0

            let id = element.id
            let existing = try context.fetch(
                FetchDescriptor<GolfCourse>(predicate: #Predicate { $0.osmWayId == id })
            ).first

            if let course = existing {
                course.name            = name
                course.address         = tags["addr:full"] ?? tags["addr:street"]
                course.phone           = tags["phone"] ?? tags["contact:phone"]
                course.website         = tags["website"] ?? tags["contact:website"]
                course.courseOperator  = tags["operator"]
                course.centerLat       = centerLat
                course.centerLon       = centerLon
                // Store boundary if the query returned geometry (detail query)
                if let geom = element.geometry, !geom.isEmpty {
                    course.boundaryLats = geom.map(\.lat)
                    course.boundaryLons = geom.map(\.lon)
                }
                course.lastFetchedAt   = .now
                results.append(course)
            } else {
                let course = GolfCourse(
                    osmWayId:       element.id,
                    name:           name,
                    address:        tags["addr:full"] ?? tags["addr:street"],
                    phone:          tags["phone"] ?? tags["contact:phone"],
                    website:        tags["website"] ?? tags["contact:website"],
                    courseOperator: tags["operator"],
                    centerLat:      centerLat,
                    centerLon:      centerLon,
                    boundaryLats:   element.geometry?.map(\.lat) ?? [],
                    boundaryLons:   element.geometry?.map(\.lon) ?? []
                )
                context.insert(course)
                results.append(course)
            }
        }

        try context.save()
        return results
    }

    // MARK: - Private: parse holes

    private func parseHoles(from elements: [OverpassElement], into course: GolfCourse) throws {
        for element in elements where element.tags?["golf"] == "hole" {
            guard let tags = element.tags,
                  let geometry = element.geometry, geometry.count >= 2,
                  let refStr = tags["ref"], let ref = Int(refStr)
            else { continue }

            let tee   = geometry.first!
            let green = geometry.last!
            let par      = tags["par"].flatMap(Int.init)
            let handicap = tags["handicap"].flatMap(Int.init)
            let osmId    = element.id

            let wayLats = geometry.map(\.lat)
            let wayLons = geometry.map(\.lon)

            if let existing = course.holes.first(where: { $0.osmWayId == osmId }) {
                existing.ref      = ref
                existing.par      = par
                existing.handicap = handicap
                existing.teeLat   = tee.lat;   existing.teeLon   = tee.lon
                existing.greenLat = green.lat;  existing.greenLon = green.lon
                existing.wayLats  = wayLats;    existing.wayLons  = wayLons
            } else {
                let hole = GolfHole(
                    osmWayId: osmId, ref: ref, par: par, handicap: handicap,
                    teeLat: tee.lat, teeLon: tee.lon,
                    greenLat: green.lat, greenLon: green.lon,
                    wayLats: wayLats, wayLons: wayLons
                )
                hole.course = course
                context.insert(hole)
                course.holes.append(hole)
            }
        }
    }

    // MARK: - Private: parse map features

    private func parseFeatures(from elements: [OverpassElement], into course: GolfCourse) throws {
        let polygonTags: Set<String> = ["green", "fairway", "bunker", "tee",
                                         "water_hazard", "lateral_water_hazard",
                                         "driving_range"]
        let polylineTags: Set<String> = ["cartpath"]
        let renderableGolfTags = polygonTags.union(polylineTags)

        // Parse clubhouse — may be a node (point) or a way (building polygon)
        if let clubhouseNode = elements.first(where: {
            $0.type == "node" && $0.tags?["golf"] == "clubhouse"
        }), let lat = clubhouseNode.lat, let lon = clubhouseNode.lon {
            // Simple node — use coordinates directly
            course.clubhouseLat = lat
            course.clubhouseLon = lon
        } else if let clubhouseWay = elements.first(where: {
            $0.type == "way" && $0.tags?["golf"] == "clubhouse"
        }), let geometry = clubhouseWay.geometry, !geometry.isEmpty {
            // Building polygon — use centroid
            course.clubhouseLat = geometry.map(\.lat).reduce(0, +) / Double(geometry.count)
            course.clubhouseLon = geometry.map(\.lon).reduce(0, +) / Double(geometry.count)
        }

        for element in elements where element.type == "way" {
            guard let golfTag = element.tags?["golf"],
                  renderableGolfTags.contains(golfTag),
                  let geometry = element.geometry
            else { continue }

            // Polygons need ≥3 nodes to be renderable; polylines just need ≥2
            let minNodes = polylineTags.contains(golfTag) ? 2 : 3
            guard geometry.count >= minNodes else { continue }

            let osmId = element.id

            if let existing = course.features.first(where: { $0.osmWayId == osmId }) {
                existing.lats = geometry.map(\.lat)
                existing.lons = geometry.map(\.lon)
            } else {
                let feature = CourseFeature(
                    osmWayId:    osmId,
                    featureType: CourseFeature.featureType(from: golfTag),
                    lats:        geometry.map(\.lat),
                    lons:        geometry.map(\.lon)
                )
                feature.course = course
                context.insert(feature)
                course.features.append(feature)
            }
        }
    }

    // MARK: - Private: spatial filter

    /// Rough point-in-bounding-box check to exclude features from adjacent courses.
    /// Using the course's boundary bounding box is fast and good enough for this use case.
    private func isInsideCourse(_ element: OverpassElement, course: GolfCourse) -> Bool {
        // Always include the course boundary element itself
        if element.id == course.osmWayId { return true }

        guard !course.boundaryLats.isEmpty else { return true }

        let minLat = course.boundaryLats.min()!
        let maxLat = course.boundaryLats.max()!
        let minLon = course.boundaryLons.min()!
        let maxLon = course.boundaryLons.max()!

        // Use geometry centroid or first point of the element
        let lat = element.geometry?.first?.lat ?? element.lat ?? 0
        let lon = element.geometry?.first?.lon ?? element.lon ?? 0

        return lat >= minLat && lat <= maxLat && lon >= minLon && lon <= maxLon
    }

    // MARK: - Private: cache helpers

    private func cachedCourses() throws -> [GolfCourse] {
        try context.fetch(FetchDescriptor<GolfCourse>(sortBy: [SortDescriptor(\.name)]))
    }

    private func isCourseListStale() -> Bool {
        let cutoff = Calendar.current.date(byAdding: .hour, value: -24, to: .now)!
        let descriptor = FetchDescriptor<GolfCourse>(
            predicate: #Predicate { $0.lastFetchedAt < cutoff }
        )
        return (try? context.fetchCount(descriptor)).map { $0 > 0 } ?? false
    }

    private func sorted(_ courses: [GolfCourse], from location: CLLocationCoordinate2D) -> [GolfCourse] {
        courses.sorted {
            LocationService.distanceMetres(from: location, to: $0.center) <
            LocationService.distanceMetres(from: location, to: $1.center)
        }
    }
}
