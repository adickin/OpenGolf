import SwiftUI
import SwiftData

/// Live scorecard showing all holes and their scores for an active or completed round.
/// Used both during a round (via RoundSession) and in history (via a completed Round).
struct ScorecardView: View {

    let round: Round
    /// Highlighted hole during an active round. Nil for historical view.
    var currentHole: GolfHole?
    /// If provided, tapping a row navigates to that hole.
    var onSelectHole: ((GolfHole) -> Void)?

    private var sortedHoles: [GolfHole] {
        round.course?.sortedHoles ?? []
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    ForEach(sortedHoles, id: \.osmWayId) { hole in
                        VStack(spacing: 0) {
                            HoleScoreRow(
                                hole: hole,
                                score: round.score(for: hole),
                                isCurrent: hole.osmWayId == currentHole?.osmWayId
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if let onSelectHole { onSelectHole(hole) }
                            }
                            Divider()
                                .padding(.leading, 16)
                        }
                    }
                } header: {
                    scorecardHeader
                }

                if !sortedHoles.isEmpty {
                    totalRow
                        .padding(.vertical, 4)
                }
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Header

    private var scorecardHeader: some View {
        HStack(spacing: 0) {
            Text("Hole")
                .frame(width: 44, alignment: .center)
            Text("Par")
                .frame(width: 40, alignment: .center)
            Text("HCP")
                .frame(width: 40, alignment: .center)
            Spacer()
            Text("Score")
                .frame(width: 50, alignment: .center)
            Text("+/-")
                .frame(width: 44, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.regularMaterial)
    }

    // MARK: - Total row

    private var totalRow: some View {
        HStack {
            Text("Total")
                .font(.headline)

            Spacer()

            let total = round.totalStrokes
            let toPar = round.totalToPar

            HStack(spacing: 12) {
                if total > 0 {
                    Text("\(total)")
                        .font(.headline.monospacedDigit())
                }

                if let toPar {
                    Text(toParString(toPar))
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(toParColor(toPar))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(toParColor(toPar).opacity(0.12))
                        .clipShape(Capsule())
                } else if total > 0 {
                    Text("No par data")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - HoleScoreRow

private struct HoleScoreRow: View {

    let hole: GolfHole
    let score: HoleScore?
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 0) {
            // Hole number badge
            ZStack {
                Circle()
                    .fill(isCurrent ? Color.blue : Color(.tertiarySystemFill))
                    .frame(width: 28, height: 28)
                Text("\(hole.ref)")
                    .font(.subheadline.bold())
                    .foregroundStyle(isCurrent ? .white : .primary)
            }
            .frame(width: 44, alignment: .center)

            // Par
            Text(hole.par.map { "\($0)" } ?? "—")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .center)

            // HCP
            Text(hole.handicap.map { "\($0)" } ?? "—")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .frame(width: 40, alignment: .center)

            Spacer()

            // Score
            if let score {
                HStack(spacing: 8) {
                    if let label = score.scoreLabel {
                        Text(label)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(scoreLabelColor(score: score))
                            .lineLimit(1)
                    }

                    Text("\(score.strokes)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(strokeColor(score: score))
                        .frame(width: 30, alignment: .center)

                    // to-par badge
                    if let tp = score.toPar {
                        Text(toParString(tp))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(toParColor(tp))
                            .frame(width: 36, alignment: .trailing)
                    } else {
                        Spacer().frame(width: 36)
                    }
                }
            } else {
                Text("—")
                    .foregroundStyle(.quaternary)
                    .frame(width: 50 + 44, alignment: .center)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(isCurrent ? Color.blue.opacity(0.06) : Color(.secondarySystemGroupedBackground))
        .animation(.easeInOut(duration: 0.2), value: isCurrent)
    }

    private func strokeColor(score: HoleScore) -> Color {
        guard let tp = score.toPar else { return .primary }
        return toParColor(tp)
    }

    private func scoreLabelColor(score: HoleScore) -> Color {
        guard let tp = score.toPar else { return .secondary }
        return toParColor(tp).opacity(0.8)
    }
}

// MARK: - Shared helpers

private func toParString(_ toPar: Int) -> String {
    if toPar == 0  { return "E" }
    if toPar > 0   { return "+\(toPar)" }
    return "\(toPar)"
}

private func toParColor(_ toPar: Int) -> Color {
    switch toPar {
    case ..<(-1): return .yellow
    case -1:      return .green
    case 0:       return .primary
    case 1:       return .secondary
    default:      return .red
    }
}

// MARK: - Preview

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: GolfCourse.self, GolfHole.self, Round.self, HoleScore.self,
        configurations: config
    )
    let ctx = container.mainContext
    let course = GolfCourse(osmWayId: 1, name: "Lakeview Golf Course", centerLat: 51.0, centerLon: -114.1)
    ctx.insert(course)
    let holes: [(Int, Int, Int)] = [
        (1, 4, 7), (2, 3, 15), (3, 5, 1), (4, 4, 9), (5, 4, 3),
        (6, 3, 17), (7, 5, 5), (8, 4, 11), (9, 4, 13)
    ]
    for (ref, par, hcp) in holes {
        let h = GolfHole(osmWayId: Int64(ref * 10), ref: ref, par: par, handicap: hcp,
                         teeLat: 51.0 + Double(ref) * 0.001, teeLon: -114.1,
                         greenLat: 51.0 + Double(ref) * 0.001 + 0.0005, greenLon: -114.1)
        h.course = course
        ctx.insert(h)
    }
    let round = Round(course: course)
    ctx.insert(round)
    // Add some scores
    let scores: [(Int, Int)] = [(1, 5), (2, 3), (3, 6), (4, 4)]
    for (ref, strokes) in scores {
        if let hole = course.sortedHoles.first(where: { $0.ref == ref }) {
            let s = HoleScore(hole: hole, round: round, strokes: strokes, putts: 2)
            ctx.insert(s)
            round.scores.append(s)
        }
    }
    return NavigationStack {
        ScorecardView(round: round, currentHole: course.sortedHoles.first(where: { $0.ref == 5 }))
            .navigationTitle("Scorecard")
    }
    .modelContainer(container)
}
