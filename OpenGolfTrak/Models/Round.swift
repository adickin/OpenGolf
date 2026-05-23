import Foundation
import SwiftData

/// A completed or in-progress round of golf.
@Model
final class Round {

    // MARK: - Identity

    var id: UUID

    // MARK: - Timing

    var startedAt: Date
    var completedAt: Date?

    // MARK: - Relationships

    var course: GolfCourse?

    @Relationship(deleteRule: .cascade, inverse: \HoleScore.round)
    var scores: [HoleScore] = []

    // MARK: - Init

    init(course: GolfCourse, startedAt: Date = .now) {
        self.id = UUID()
        self.course = course
        self.startedAt = startedAt
    }

    // MARK: - Computed

    var isComplete: Bool { completedAt != nil }

    var totalStrokes: Int {
        scores.reduce(0) { $0 + $1.strokes }
    }

    var totalPutts: Int {
        scores.compactMap(\.putts).reduce(0, +)
    }

    /// Score relative to par. Returns nil if any scored hole is missing par data.
    var totalToPar: Int? {
        let contributions = scores.compactMap { score -> Int? in
            guard let par = score.hole?.par else { return nil }
            return score.strokes - par
        }
        // Only return a value if every scored hole had par data
        guard contributions.count == scores.count else { return nil }
        return contributions.reduce(0, +)
    }

    /// Score for a specific hole, if entered.
    func score(for hole: GolfHole) -> HoleScore? {
        scores.first { $0.hole?.osmWayId == hole.osmWayId }
    }
}
