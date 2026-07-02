import Foundation

/// Sent from iPhone → Watch when a round starts.
/// Contains everything the Watch needs to operate independently.
struct RoundPayload: Codable, Equatable {
    let roundId: UUID
    let courseName: String
    let holes: [HolePayload]
}

struct HolePayload: Codable, Equatable {
    let ref: Int
    let par: Int?
    let handicap: Int?

    // Green centre — primary distance target
    let greenLat: Double
    let greenLon: Double

    // Full hole way (tee → green) — for Watch map shot planning
    let wayLats: [Double]
    let wayLons: [Double]

    // Green polygon — for front / middle / back distances
    let greenPolygonLats: [Double]
    let greenPolygonLons: [Double]

    // Convenience init with optional geometry defaulting to empty
    init(ref: Int, par: Int?, handicap: Int?,
         greenLat: Double, greenLon: Double,
         wayLats: [Double] = [], wayLons: [Double] = [],
         greenPolygonLats: [Double] = [], greenPolygonLons: [Double] = []) {
        self.ref = ref
        self.par = par
        self.handicap = handicap
        self.greenLat = greenLat
        self.greenLon = greenLon
        self.wayLats = wayLats
        self.wayLons = wayLons
        self.greenPolygonLats = greenPolygonLats
        self.greenPolygonLons = greenPolygonLons
    }
}
