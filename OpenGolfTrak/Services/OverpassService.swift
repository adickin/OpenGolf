import Foundation
import CoreLocation

// MARK: - Errors

enum OverpassError: Error, LocalizedError {
    case allServersFailed
    case noCoursesFound
    case invalidResponse
    case decodingFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .allServersFailed:   return "Could not reach OpenStreetMap servers. Check your connection."
        case .noCoursesFound:     return "No golf courses found in this area."
        case .invalidResponse:    return "Received an unexpected response from OpenStreetMap."
        case .decodingFailed(let e): return "Failed to parse course data: \(e.localizedDescription)"
        }
    }
}

// MARK: - Raw OSM response types

struct OverpassResponse: Decodable {
    let elements: [OverpassElement]
}

struct OverpassElement: Decodable {
    let type: String            // "node", "way", "relation"
    let id: Int64
    let tags: [String: String]?
    let lat: Double?            // node only
    let lon: Double?            // node only
    let geometry: [OverpassGeometryNode]?   // way with out geom
    let center: OverpassCenter?             // way with out center
    let members: [OverpassMember]?          // relation only
    let bounds: OverpassBounds?             // relation with out geom
}

struct OverpassMember: Decodable {
    let type: String
    let ref: Int64
    let role: String
    let geometry: [OverpassGeometryNode]?
}

struct OverpassBounds: Decodable {
    let minlat: Double
    let minlon: Double
    let maxlat: Double
    let maxlon: Double
}

struct OverpassGeometryNode: Decodable {
    let lat: Double
    let lon: Double
}

struct OverpassCenter: Decodable {
    let lat: Double
    let lon: Double
}

// MARK: - Service

/// Queries OpenStreetMap data via the public Overpass API.
/// No authentication required. Falls back through multiple public servers.
///
/// **Usage policy**: Cache results locally. Do not query on every app launch.
/// See https://wiki.openstreetmap.org/wiki/Overpass_API#Public_Overpass_API_instances
struct OverpassService {

    // MARK: - Server list (tried in order)

    private static let servers = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter",
        "https://overpass.openstreetmap.fr/api/interpreter",
    ]

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - Public queries

    /// Fetches lightweight course summaries (name + center coord) within `radiusMetres`
    /// of the given location. Suitable for populating a "nearby courses" list.
    func nearbyCourses(
        near location: CLLocationCoordinate2D,
        radiusMetres: Int = 50_000
    ) async throws -> [OverpassElement] {
        let query = """
        [out:json][timeout:25];
        (
          way["leisure"="golf_course"](around:\(radiusMetres),\(location.latitude),\(location.longitude));
          relation["leisure"="golf_course"](around:\(radiusMetres),\(location.latitude),\(location.longitude));
        );
        out tags center;
        """
        let response = try await fetch(query: query)
        let courses = response.elements.filter { isGolfCourse($0) }
        guard !courses.isEmpty else { throw OverpassError.noCoursesFound }
        return courses
    }

    /// Fetches full geometry for a course: boundary, holes, greens, fairways, tees, bunkers.
    ///
    /// Queries both `way(id)` and `relation(id)` so that the correct boundary element is
    /// returned regardless of whether the course is stored as a way or a multipolygon relation.
    /// All golf-tagged ways/nodes within `radiusMetres` of the center are also fetched.
    func courseDetail(
        osmWayId: Int64,
        centerLat: Double,
        centerLon: Double,
        radiusMetres: Int = 1500
    ) async throws -> [OverpassElement] {
        let query = """
        [out:json][timeout:30];
        (
          way(\(osmWayId));
          relation(\(osmWayId));
          way["golf"](around:\(radiusMetres),\(centerLat),\(centerLon));
          node["golf"](around:\(radiusMetres),\(centerLat),\(centerLon));
        );
        out geom tags;
        """
        return try await fetch(query: query).elements
    }

    /// Searches for courses by name, within `radiusMetres` of the given location.
    func searchCourses(
        named query: String,
        near location: CLLocationCoordinate2D,
        radiusMetres: Int = 200_000
    ) async throws -> [OverpassElement] {
        let escaped = query.replacingOccurrences(of: "\"", with: "\\\"")
        let overpassQuery = """
        [out:json][timeout:25];
        way["leisure"="golf_course"]["name"~"\(escaped)",i](around:\(radiusMetres),\(location.latitude),\(location.longitude));
        out tags center;
        """
        let response = try await fetch(query: overpassQuery)
        guard !response.elements.isEmpty else { throw OverpassError.noCoursesFound }
        return response.elements
    }

    // MARK: - Private

    /// Executes the query against each server in turn, returning on first success.
    private func fetch(query: String) async throws -> OverpassResponse {
        var lastError: Error = OverpassError.allServersFailed

        for server in Self.servers {
            do {
                return try await fetchFrom(server: server, query: query)
            } catch {
                lastError = error
                continue   // try next server
            }
        }
        throw lastError
    }

    private func fetchFrom(server: String, query: String) async throws -> OverpassResponse {
        guard let url = URL(string: server) else { throw OverpassError.invalidResponse }

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("OpenGolfTrak/1.0 (github.com/opengolftrak)", forHTTPHeaderField: "User-Agent")
        request.httpBody = "data=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")".data(using: .utf8)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw OverpassError.invalidResponse
        }

        do {
            return try JSONDecoder().decode(OverpassResponse.self, from: data)
        } catch {
            throw OverpassError.decodingFailed(underlying: error)
        }
    }

    // MARK: - Helpers

    /// Filters out driving ranges, disc golf, and other non-standard entries.
    private func isGolfCourse(_ element: OverpassElement) -> Bool {
        let tags = element.tags ?? [:]
        let name = tags["name"]?.lowercased() ?? ""
        let sport = tags["sport"] ?? ""

        if sport == "disc_golf" { return false }
        if name.contains("disc golf") { return false }
        if name.contains("driving range") && tags["golf"] == nil { return false }
        return true
    }
}
