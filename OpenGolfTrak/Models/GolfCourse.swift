import Foundation
import SwiftData
import CoreLocation

/// A golf course fetched from OpenStreetMap via the Overpass API.
/// The `boundaryLats` / `boundaryLons` arrays form the course outline polygon
/// and are used to spatially filter which holes/features belong to this course.
@Model
final class GolfCourse {

    // MARK: - Identity

    /// The OSM element ID — stable identifier, used as the cache key.
    /// May refer to a `way` or a `relation` — check `osmType`.
    var osmWayId: Int64

    /// OSM element type: `"way"` or `"relation"`.
    var osmType: String

    // MARK: - Metadata

    var name: String
    var address: String?
    var phone: String?
    var website: String?
    var courseOperator: String?     // "operator" is a reserved word in Swift

    // MARK: - Location

    /// Approximate center of the course — used for map pins and distance sorting.
    var centerLat: Double
    var centerLon: Double

    /// Course boundary polygon. Parallel arrays stored as primitives (SwiftData
    /// does not support CLLocationCoordinate2D directly).
    var boundaryLats: [Double]
    var boundaryLons: [Double]

    // MARK: - Relationships

    @Relationship(deleteRule: .cascade, inverse: \GolfHole.course)
    var holes: [GolfHole] = []

    @Relationship(deleteRule: .cascade, inverse: \CourseFeature.course)
    var features: [CourseFeature] = []

    @Relationship(deleteRule: .cascade, inverse: \Round.course)
    var rounds: [Round] = []

    // MARK: - Cache metadata

    var lastFetchedAt: Date

    // MARK: - Init

    init(
        osmWayId: Int64,
        osmType: String = "way",
        name: String,
        address: String? = nil,
        phone: String? = nil,
        website: String? = nil,
        courseOperator: String? = nil,
        centerLat: Double,
        centerLon: Double,
        boundaryLats: [Double] = [],
        boundaryLons: [Double] = [],
        lastFetchedAt: Date = .now
    ) {
        self.osmWayId = osmWayId
        self.osmType = osmType
        self.name = name
        self.address = address
        self.phone = phone
        self.website = website
        self.courseOperator = courseOperator
        self.centerLat = centerLat
        self.centerLon = centerLon
        self.boundaryLats = boundaryLats
        self.boundaryLons = boundaryLons
        self.lastFetchedAt = lastFetchedAt
    }

    // MARK: - Computed

    var center: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: centerLat, longitude: centerLon)
    }

    var boundaryCoords: [CLLocationCoordinate2D] {
        zip(boundaryLats, boundaryLons).map {
            CLLocationCoordinate2D(latitude: $0, longitude: $1)
        }
    }

    /// Holes sorted by hole number ascending.
    var sortedHoles: [GolfHole] {
        holes.sorted { $0.ref < $1.ref }
    }

    /// Clubhouse location, if tagged in OSM (`golf=clubhouse` node).
    var clubhouseLat: Double?
    var clubhouseLon: Double?

    var clubhouseCoordinate: CLLocationCoordinate2D? {
        guard let lat = clubhouseLat, let lon = clubhouseLon else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    /// True if the full hole detail has been fetched (not just the lightweight list entry).
    var isFullyLoaded: Bool { !holes.isEmpty }

    /// True if cached data is older than 30 days.
    var isCacheStale: Bool {
        lastFetchedAt < Calendar.current.date(byAdding: .day, value: -30, to: .now)!
    }
}
