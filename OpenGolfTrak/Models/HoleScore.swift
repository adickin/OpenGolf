import Foundation
import SwiftData

/// The score recorded for a single hole within a round.
@Model
final class HoleScore {

    // MARK: - Score data

    var strokes: Int
    var putts: Int?

    // MARK: - Relationships

    var hole: GolfHole?
    var round: Round?

    // MARK: - Metadata

    var recordedAt: Date

    // MARK: - Init

    init(hole: GolfHole, round: Round, strokes: Int, putts: Int? = nil) {
        self.hole = hole
        self.round = round
        self.strokes = strokes
        self.putts = putts
        self.recordedAt = .now
    }

    // MARK: - Computed

    /// Strokes relative to par for this hole. Nil if the hole has no par data.
    var toPar: Int? {
        guard let par = hole?.par else { return nil }
        return strokes - par
    }

    /// A human-readable score label, e.g. "Eagle", "Birdie", "Par", "Bogey".
    var scoreLabel: String? {
        guard let toPar else { return nil }
        switch toPar {
        case ..<(-2): return "Albatross"
        case -2:      return "Eagle"
        case -1:      return "Birdie"
        case 0:       return "Par"
        case 1:       return "Bogey"
        case 2:       return "Double Bogey"
        default:      return "+\(toPar)"
        }
    }
}
