import Foundation

/// Lightweight Codable representation of the course data sent iPhone → Watch at round start.
/// Shared between the iOS and watchOS targets.
struct RoundPayload: Codable {
    let roundId: UUID
    let courseName: String
    let holes: [HolePayload]
}

struct HolePayload: Codable {
    let ref: Int
    let par: Int?
    let handicap: Int?
    let greenLat: Double
    let greenLon: Double
}
