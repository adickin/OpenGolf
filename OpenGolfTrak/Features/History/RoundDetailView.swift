import SwiftUI
import SwiftData

/// Full scorecard for a historical round.
struct RoundDetailView: View {

    let round: Round

    private var course: GolfCourse? { round.course }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                statsCard
                ScorecardView(round: round)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(course?.name ?? "Round")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Stats card

    private var statsCard: some View {
        VStack(spacing: 12) {
            // Date + duration row
            HStack {
                Label(round.startedAt.formatted(date: .long, time: .omitted),
                      systemImage: "calendar")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()

                if let completed = round.completedAt {
                    let duration = completed.timeIntervalSince(round.startedAt)
                    Label(formatDuration(duration), systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            // Stats grid
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible()),
            ], spacing: 12) {
                statCell(value: "\(round.totalStrokes)",
                         label: "Strokes",
                         systemImage: "figure.golf",
                         color: .primary)

                statCell(
                    value: round.totalToPar.map { toParString($0) } ?? "—",
                    label: "To Par",
                    systemImage: "plus.forwardslash.minus",
                    color: round.totalToPar.map { toParColor($0) } ?? .secondary
                )

                statCell(
                    value: round.totalPutts > 0 ? "\(round.totalPutts)" : "—",
                    label: "Putts",
                    systemImage: "circle.dotted",
                    color: .secondary
                )
            }

            // Best / worst holes
            if let best = bestHole, let worst = worstHole, best.hole?.osmWayId != worst.hole?.osmWayId {
                Divider()
                HStack(spacing: 0) {
                    holeHighlight(label: "Best", score: best, isGood: true)
                    Divider().frame(height: 44)
                    holeHighlight(label: "Worst", score: worst, isGood: false)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private func statCell(value: String, label: String, systemImage: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(color.opacity(0.7))
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func holeHighlight(label: String, score: HoleScore, isGood: Bool) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let ref = score.hole?.ref {
                Text("Hole \(ref)")
                    .font(.subheadline.bold())
            }
            if let tp = score.toPar {
                Text(toParString(tp))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isGood ? .green : .red)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Computed

    private var bestHole: HoleScore? {
        round.scores
            .filter { $0.toPar != nil }
            .min(by: { ($0.toPar ?? 0) < ($1.toPar ?? 0) })
    }

    private var worstHole: HoleScore? {
        round.scores
            .filter { $0.toPar != nil }
            .max(by: { ($0.toPar ?? 0) < ($1.toPar ?? 0) })
    }

    // MARK: - Helpers

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours   = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}

private func toParString(_ toPar: Int) -> String {
    if toPar == 0 { return "E" }
    return toPar > 0 ? "+\(toPar)" : "\(toPar)"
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
    let data: [(Int, Int, Int)] = [
        (1,4,7),(2,3,15),(3,5,1),(4,4,9),(5,4,3),
        (6,3,17),(7,5,5),(8,4,11),(9,4,13)
    ]
    for (ref, par, hcp) in data {
        let h = GolfHole(osmWayId: Int64(ref*10), ref: ref, par: par, handicap: hcp,
                         teeLat: 51.0, teeLon: -114.1, greenLat: 51.001, greenLon: -114.1)
        h.course = course
        ctx.insert(h)
    }
    let round = Round(course: course)
    round.completedAt = Calendar.current.date(byAdding: .hour, value: 4, to: round.startedAt)
    ctx.insert(round)
    let scores: [(Int, Int, Int?)] = [(1,5,2),(2,2,1),(3,7,3),(4,4,2),(5,3,1),(6,4,2),(7,5,3),(8,5,2),(9,4,2)]
    for (ref, strokes, putts) in scores {
        if let hole = course.sortedHoles.first(where: { $0.ref == ref }) {
            let s = HoleScore(hole: hole, round: round, strokes: strokes, putts: putts)
            ctx.insert(s)
            round.scores.append(s)
        }
    }
    return NavigationStack {
        RoundDetailView(round: round)
    }
    .modelContainer(container)
}
