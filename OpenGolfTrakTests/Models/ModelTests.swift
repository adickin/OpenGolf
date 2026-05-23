import Testing
import Foundation
import CoreLocation
@testable import OpenGolfTrak

@Suite("GolfHole")
struct GolfHoleTests {

    @Test("distanceToGreen returns correct distance in metres")
    func distanceToGreenMetres() {
        let hole = GolfHole(
            osmWayId: 1,
            ref: 1,
            par: 4,
            teeLat: 51.0010, teeLon: -114.1053,
            greenLat: 50.9982, greenLon: -114.1060
        )
        // ~320m apart — rough sanity check
        let location = CLLocation(latitude: 51.0010, longitude: -114.1053)
        let distance = hole.distanceToGreen(from: location)
        #expect(distance > 100 && distance < 500)
    }

    @Test("yardsToGreen converts from metres correctly")
    func yardsConversion() {
        let hole = GolfHole(
            osmWayId: 2,
            ref: 2,
            par: 3,
            teeLat: 50.9989, teeLon: -114.1097,
            greenLat: 50.9992, greenLon: -114.1087
        )
        let location = CLLocation(latitude: 50.9989, longitude: -114.1097)
        let metres = hole.distanceToGreen(from: location)
        let yards  = hole.yardsToGreen(from: location)
        #expect(abs(yards - metres * 1.09361) < 0.01)
    }
}

@Suite("HoleScore")
struct HoleScoreTests {

    @Test("scoreLabel returns correct label for each toPar value")
    func scoreLabels() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let course = GolfCourse(osmWayId: 99, name: "Test Course", centerLat: 51.0, centerLon: -114.0)
        let hole   = GolfHole(osmWayId: 10, ref: 1, par: 4, teeLat: 0, teeLon: 0, greenLat: 0, greenLon: 0)
        let round  = Round(course: course)
        context.insert(course); context.insert(hole); context.insert(round)

        let cases: [(strokes: Int, label: String)] = [
            (2, "Eagle"),
            (3, "Birdie"),
            (4, "Par"),
            (5, "Bogey"),
            (6, "Double Bogey"),
            (7, "+3"),
        ]
        for (strokes, expected) in cases {
            let score = HoleScore(hole: hole, round: round, strokes: strokes)
            #expect(score.scoreLabel == expected, "Expected \(expected) for \(strokes) strokes on par 4")
        }
    }
}

@Suite("Round")
struct RoundTests {

    @Test("totalStrokes sums all hole scores")
    func totalStrokes() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let course = GolfCourse(osmWayId: 100, name: "Test Course", centerLat: 51.0, centerLon: -114.0)
        let round  = Round(course: course)
        context.insert(course); context.insert(round)

        for i in 1...9 {
            let hole  = GolfHole(osmWayId: Int64(i), ref: i, par: 3, teeLat: 0, teeLon: 0, greenLat: 0, greenLon: 0)
            let score = HoleScore(hole: hole, round: round, strokes: 4)
            context.insert(hole); context.insert(score)
            round.scores.append(score)
        }

        #expect(round.totalStrokes == 36)
    }

    @Test("totalToPar returns nil when par data is missing")
    func totalToParMissingPar() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let course = GolfCourse(osmWayId: 101, name: "Test Course", centerLat: 51.0, centerLon: -114.0)
        let round  = Round(course: course)
        let hole   = GolfHole(osmWayId: 200, ref: 1, par: nil, teeLat: 0, teeLon: 0, greenLat: 0, greenLon: 0)
        let score  = HoleScore(hole: hole, round: round, strokes: 5)
        context.insert(course); context.insert(round); context.insert(hole); context.insert(score)
        round.scores.append(score)

        #expect(round.totalToPar == nil)
    }
}

// MARK: - Helpers

private func makeContainer() throws -> ModelContainer {
    let schema = Schema([GolfCourse.self, GolfHole.self, Round.self, HoleScore.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    return try ModelContainer(for: schema, configurations: [config])
}
