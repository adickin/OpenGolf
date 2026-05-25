import SwiftUI
import SwiftData

/// Shown immediately after finishing a round.
/// Displays the final scorecard and lets the user dismiss to history.
struct RoundSummaryView: View {

    let round: Round
    let onDone: () -> Void

    @State private var animateStats = false

    private var course: GolfCourse? { round.course }
    private var holesPlayed: Int { round.scores.count }
    private var totalHoles: Int { course?.sortedHoles.count ?? 0 }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    summaryCard
                    scorecardSection
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Round Complete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onDone() }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            withAnimation(.spring(duration: 0.6).delay(0.15)) {
                animateStats = true
            }
        }
    }

    // MARK: - Summary card

    private var summaryCard: some View {
        VStack(spacing: 16) {
            // Trophy / emoji
            Text(summaryEmoji)
                .font(.system(size: 56))

            // Course + date
            VStack(spacing: 4) {
                Text(course?.name ?? "Unknown Course")
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                Text(round.startedAt.formatted(date: .long, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Stats row
            HStack(spacing: 0) {
                statCell(value: "\(round.totalStrokes)",
                         label: "Strokes",
                         color: .primary)

                Divider().frame(height: 44)

                statCell(
                    value: round.totalToPar.map { toParString($0) } ?? "—",
                    label: "To Par",
                    color: round.totalToPar.map { toParColor($0) } ?? .secondary
                )

                if round.totalPutts > 0 {
                    Divider().frame(height: 44)
                    statCell(value: "\(round.totalPutts)",
                             label: "Putts",
                             color: .secondary)
                }

                Divider().frame(height: 44)
                statCell(value: "\(holesPlayed)/\(totalHoles)",
                         label: "Holes",
                         color: holesPlayed == totalHoles ? .green : .orange)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
        .opacity(animateStats ? 1 : 0)
        .offset(y: animateStats ? 0 : 20)
    }

    private var summaryEmoji: String {
        guard let toPar = round.totalToPar else { return "⛳️" }
        switch toPar {
        case ..<(-4): return "🏆"
        case -4 ... -2: return "🦅"
        case -1:      return "🐦"
        case 0:       return "⛳️"
        case 1 ... 5: return "😬"
        default:      return "🤦"
        }
    }

    private func statCell(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Scorecard section

    private var scorecardSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Scorecard")
                .font(.headline)
                .padding(.horizontal)
                .padding(.horizontal)

            ScorecardView(round: round)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)
        }
        .opacity(animateStats ? 1 : 0)
        .offset(y: animateStats ? 0 : 30)
    }
}

// MARK: - Helpers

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
    round.completedAt = .now
    ctx.insert(round)
    let scores: [(Int, Int, Int?)] = [(1,5,2),(2,2,1),(3,7,3),(4,4,2),(5,3,1),(6,4,2),(7,5,3),(8,5,2),(9,4,2)]
    for (ref, strokes, putts) in scores {
        if let hole = course.sortedHoles.first(where: { $0.ref == ref }) {
            let s = HoleScore(hole: hole, round: round, strokes: strokes, putts: putts)
            ctx.insert(s)
            round.scores.append(s)
        }
    }
    return RoundSummaryView(round: round, onDone: {})
        .modelContainer(container)
}
