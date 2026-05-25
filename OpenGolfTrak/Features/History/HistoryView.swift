import SwiftUI
import SwiftData

/// List of all completed rounds, newest first.
struct HistoryView: View {

    @Environment(\.modelContext) private var context

    @Query(
        filter: #Predicate<Round> { $0.completedAt != nil },
        sort: \Round.startedAt,
        order: .reverse
    )
    private var rounds: [Round]

    var body: some View {
        NavigationStack {
            Group {
                if rounds.isEmpty {
                    ContentUnavailableView(
                        "No Rounds Yet",
                        systemImage: "clock",
                        description: Text("Complete a round to see it here.")
                    )
                } else {
                    List {
                        ForEach(rounds, id: \.id) { round in
                            NavigationLink {
                                RoundDetailView(round: round)
                            } label: {
                                RoundRowView(round: round)
                            }
                        }
                        .onDelete(perform: deleteRounds)
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                if !rounds.isEmpty {
                    EditButton()
                }
            }
        }
    }

    private func deleteRounds(at offsets: IndexSet) {
        for index in offsets {
            context.delete(rounds[index])
        }
    }
}

// MARK: - RoundRowView

private struct RoundRowView: View {

    let round: Round

    private var courseName: String { round.course?.name ?? "Unknown Course" }
    private var holesPlayed: Int   { round.scores.count }
    private var totalHoles: Int    { round.course?.sortedHoles.count ?? 0 }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(courseName)
                    .font(.headline)
                    .lineLimit(1)

                Text(round.startedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("\(holesPlayed) of \(totalHoles) holes played")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                if round.totalStrokes > 0 {
                    Text("\(round.totalStrokes)")
                        .font(.title2.bold().monospacedDigit())
                }

                if let toPar = round.totalToPar {
                    Text(toParString(toPar))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(toParColor(toPar))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(toParColor(toPar).opacity(0.12))
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.vertical, 4)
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
    HistoryView()
        .modelContainer(for: [Round.self, GolfCourse.self, GolfHole.self, HoleScore.self],
                        inMemory: true)
}
