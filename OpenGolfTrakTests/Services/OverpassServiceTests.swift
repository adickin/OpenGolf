import Testing
import Foundation
import CoreLocation
@testable import OpenGolfTrak

@Suite("OverpassService")
struct OverpassServiceTests {

    // MARK: - Response decoding

    @Test("decodes a valid Overpass response with course elements")
    func decodesValidResponse() throws {
        let json = """
        {
          "elements": [
            {
              "type": "way",
              "id": 10556163,
              "tags": {
                "leisure": "golf_course",
                "name": "Lakeview Golf Course",
                "addr:full": "5840 19 Street SW, Calgary, AB",
                "phone": "+1-403-300-1003",
                "operator": "The City of Calgary"
              },
              "center": { "lat": 51.0003, "lon": -114.1063 }
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(OverpassResponse.self, from: json)
        #expect(response.elements.count == 1)

        let element = response.elements[0]
        #expect(element.id == 10556163)
        #expect(element.tags?["name"] == "Lakeview Golf Course")
        #expect(element.center?.lat == 51.0003)
        #expect(element.center?.lon == -114.1063)
    }

    @Test("decodes hole geometry correctly")
    func decodesHoleGeometry() throws {
        let json = """
        {
          "elements": [
            {
              "type": "way",
              "id": 516711954,
              "tags": { "golf": "hole", "ref": "1", "par": "4" },
              "geometry": [
                { "lat": 51.001068, "lon": -114.105388 },
                { "lat": 50.999500, "lon": -114.105700 },
                { "lat": 50.998233, "lon": -114.106015 }
              ]
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(OverpassResponse.self, from: json)
        let hole = response.elements[0]

        #expect(hole.tags?["golf"] == "hole")
        #expect(hole.tags?["ref"] == "1")
        #expect(hole.tags?["par"] == "4")
        #expect(hole.geometry?.count == 3)
        #expect(hole.geometry?.first?.lat == 51.001068)
        #expect(hole.geometry?.last?.lat == 50.998233)
    }

    @Test("decodes empty elements array without error")
    func decodesEmptyResponse() throws {
        let json = #"{"elements":[]}"#.data(using: .utf8)!
        let response = try JSONDecoder().decode(OverpassResponse.self, from: json)
        #expect(response.elements.isEmpty)
    }

    // MARK: - Distance calculation

    @Test("distanceYards converts correctly from known coordinates")
    func distanceYards() {
        // Lakeview hole 1: tee to green is roughly 315 yards
        let tee   = CLLocationCoordinate2D(latitude: 51.001068, longitude: -114.105388)
        let green = CLLocationCoordinate2D(latitude: 50.998233, longitude: -114.106015)
        let yards = LocationService.distanceYards(from: tee, to: green)
        // Should be in the 300–350 yard range for a par 4
        #expect(yards > 250 && yards < 450, "Expected ~315 yards, got \(Int(yards))")
    }
}
