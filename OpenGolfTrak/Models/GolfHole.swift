import Foundation
import SwiftData
import CoreLocation

/// A single hole on a golf course, derived from an OSM `golf=hole` way.
///
/// OSM encodes holes as a way running from the tee (first node) to the green
/// (last node). The green coordinate is used as the "distance to green" target.
@Model
final class GolfHole {

    // MARK: - Identity

    var osmWayId: Int64

    // MARK: - Hole info

    /// Hole number (1–18), from OSM `ref` tag.
    var ref: Int

    /// Par value, from OSM `par` tag. Optional — not all courses tag this.
    var par: Int?

    /// Stroke index / handicap, from OSM `handicap` tag.
    var handicap: Int?

    // MARK: - Coordinates

    /// Tee position — start node of the OSM `golf=hole` way.
    var teeLat: Double
    var teeLon: Double

    /// Green center — end node of the OSM `golf=hole` way.
    /// Used as the distance-to-green target.
    var greenLat: Double
    var greenLon: Double

    /// Full hole centerline — all nodes of the OSM way, from tee to green.
    /// Used to draw the hole path on the map (includes doglegs and curves).
    var wayLats: [Double]
    var wayLons: [Double]

    // MARK: - Relationship

    var course: GolfCourse?

    // MARK: - Init

    init(
        osmWayId: Int64,
        ref: Int,
        par: Int? = nil,
        handicap: Int? = nil,
        teeLat: Double,
        teeLon: Double,
        greenLat: Double,
        greenLon: Double,
        wayLats: [Double] = [],
        wayLons: [Double] = []
    ) {
        self.osmWayId = osmWayId
        self.ref = ref
        self.par = par
        self.handicap = handicap
        self.teeLat = teeLat
        self.teeLon = teeLon
        self.greenLat = greenLat
        self.greenLon = greenLon
        self.wayLats = wayLats
        self.wayLons = wayLons
    }

    // MARK: - Computed

    var teeCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: teeLat, longitude: teeLon)
    }

    var greenCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: greenLat, longitude: greenLon)
    }

    /// All nodes of the hole way — used to draw the accurate hole path on the map.
    /// Falls back to a straight tee→green line if intermediate nodes weren't stored.
    var wayCoordinates: [CLLocationCoordinate2D] {
        if wayLats.count >= 2 {
            return zip(wayLats, wayLons).map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
        }
        return [teeCoordinate, greenCoordinate]
    }

    /// Distance in metres from a given location to the green center.
    func distanceToGreen(from location: CLLocation) -> CLLocationDistance {
        let green = CLLocation(latitude: greenLat, longitude: greenLon)
        return location.distance(from: green)
    }

    /// Distance in yards from a given location to the green center.
    func yardsToGreen(from location: CLLocation) -> Double {
        distanceToGreen(from: location) * 1.09361
    }
}
