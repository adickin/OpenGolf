import Foundation

/// A golf club with its typical average carry distance.
///
/// Distances are commonly-published averages for golfers overall (aggregated
/// shot-tracking data such as Arccos Caddie / Shot Scope), not personalized —
/// OpenGolfTrak has no per-user shot history to learn from.
struct Club: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let averageDistanceYards: Int
}

/// Static reference table of average club distances, ordered longest → shortest.
enum ClubBag {

    static let clubs: [Club] = [
        Club(id: "driver",  name: "Driver",          averageDistanceYards: 214),
        Club(id: "3w",      name: "3 Wood",          averageDistanceYards: 195),
        Club(id: "5w",      name: "5 Wood",          averageDistanceYards: 180),
        Club(id: "hybrid",  name: "Hybrid",          averageDistanceYards: 170),
        Club(id: "4i",      name: "4 Iron",          averageDistanceYards: 165),
        Club(id: "5i",      name: "5 Iron",          averageDistanceYards: 158),
        Club(id: "6i",      name: "6 Iron",          averageDistanceYards: 150),
        Club(id: "7i",      name: "7 Iron",          averageDistanceYards: 140),
        Club(id: "8i",      name: "8 Iron",          averageDistanceYards: 130),
        Club(id: "9i",      name: "9 Iron",          averageDistanceYards: 115),
        Club(id: "pw",      name: "Pitching Wedge",  averageDistanceYards: 105),
        Club(id: "gw",      name: "Gap Wedge",       averageDistanceYards: 95),
        Club(id: "sw",      name: "Sand Wedge",      averageDistanceYards: 85),
        Club(id: "lw",      name: "Lob Wedge",       averageDistanceYards: 70),
    ]

    /// The recommended club for a given distance, plus its neighbors in the bag
    /// (the next club up for more distance, and the next down for less).
    struct Recommendation: Equatable {
        let club: Club
        let longer: Club?
        let shorter: Club?
    }

    /// Recommends the club whose average distance is closest to `yards`.
    static func recommend(forYards yards: Double) -> Recommendation? {
        guard let index = clubs.indices.min(by: {
            abs(Double(clubs[$0].averageDistanceYards) - yards) <
            abs(Double(clubs[$1].averageDistanceYards) - yards)
        }) else { return nil }

        return Recommendation(
            club: clubs[index],
            longer: index > 0 ? clubs[index - 1] : nil,
            shorter: index < clubs.count - 1 ? clubs[index + 1] : nil
        )
    }
}
