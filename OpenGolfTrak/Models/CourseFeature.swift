import Foundation
import SwiftData
import CoreLocation

/// A geographic feature on a golf course — fairway, green, bunker, cart path, etc.
/// Sourced from OSM `golf=*` tagged ways. Used exclusively for map rendering.
@Model
final class CourseFeature {

    enum FeatureType: String, Codable {
        case green
        case fairway
        case bunker
        case tee
        case cartpath           // golf=cartpath — rendered as a polyline, not a polygon
        case waterHazard        // golf=water_hazard
        case lateralWaterHazard // golf=lateral_water_hazard
        case drivingRange
        case unknown
    }

    var osmWayId: Int64
    var featureType: FeatureType

    /// Parallel coordinate arrays (SwiftData can't store CLLocationCoordinate2D directly).
    var lats: [Double]
    var lons: [Double]

    var course: GolfCourse?

    init(osmWayId: Int64, featureType: FeatureType, lats: [Double], lons: [Double]) {
        self.osmWayId = osmWayId
        self.featureType = featureType
        self.lats = lats
        self.lons = lons
    }

    var coordinates: [CLLocationCoordinate2D] {
        zip(lats, lons).map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
    }

    static func featureType(from golfTag: String) -> FeatureType {
        switch golfTag {
        case "green":                   return .green
        case "fairway":                 return .fairway
        case "bunker":                  return .bunker
        case "tee":                     return .tee
        case "cartpath":                return .cartpath
        case "water_hazard":            return .waterHazard
        case "lateral_water_hazard":    return .lateralWaterHazard
        case "driving_range":           return .drivingRange
        default:                        return .unknown
        }
    }
}

extension CourseFeature.FeatureType {
    /// Cart paths are open polylines; all other features are closed polygons.
    var isPolyline: Bool { self == .cartpath }
}
