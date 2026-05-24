import SwiftUI
import SwiftData

/// Sheet for entering strokes (and optionally putts) for a single hole during a round.
struct HoleScoreEntryView: View {

    let hole: GolfHole
    let round: Round

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var strokes: Int
    @State private var putts: Int = 2
    @State private var trackPutts = false

    init(hole: GolfHole, round: Round) {
        self.hole = hole
        self.round = round
        _strokes = State(initialValue: hole.par ?? 4)
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    scoreStepper
                } header: {
                    Text("Strokes")
                } footer: {
                    if let par = hole.par {
                        Text(toParLabel(strokes: strokes, par: par))
                            .foregroundStyle(toParColor(strokes: strokes, par: par))
                    }
                }

                Section {
                    Toggle("Track putts", isOn: $trackPutts)
                    if trackPutts {
                        puttsStepper
                    }
                } header: {
                    Text("Putts")
                }
            }
            .navigationTitle("Hole \(hole.ref)\(hole.par.map { " · Par \($0)" } ?? "")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveScore()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Sub-views

    private var scoreStepper: some View {
        HStack {
            Button {
                if strokes > 1 { strokes -= 1 }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(strokes > 1 ? .blue : .secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            Text("\(strokes)")
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.spring(duration: 0.2), value: strokes)

            Spacer()

            Button {
                if strokes < 20 { strokes += 1 }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
    }

    private var puttsStepper: some View {
        HStack {
            Button {
                if putts > 0 { putts -= 1 }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(putts > 0 ? .blue : .secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            Text("\(putts)")
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.spring(duration: 0.2), value: putts)

            Spacer()

            Button {
                if putts < 10 { putts += 1 }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
    }

    // MARK: - Save

    private func saveScore() {
        if let existing = round.score(for: hole) {
            existing.strokes   = strokes
            existing.putts     = trackPutts ? putts : nil
            existing.recordedAt = .now
        } else {
            let score = HoleScore(
                hole: hole,
                round: round,
                strokes: strokes,
                putts: trackPutts ? putts : nil
            )
            context.insert(score)
            round.scores.append(score)
        }
        try? context.save()
    }

    // MARK: - Helpers

    private func toParLabel(strokes: Int, par: Int) -> String {
        let diff = strokes - par
        switch diff {
        case ..<(-2): return "Albatross 🦅🦅"
        case -2:      return "Eagle 🦅"
        case -1:      return "Birdie 🐦"
        case  0:      return "Par"
        case  1:      return "Bogey"
        case  2:      return "Double Bogey"
        default:      return "+\(diff)"
        }
    }

    private func toParColor(strokes: Int, par: Int) -> Color {
        let diff = strokes - par
        if diff < 0  { return .yellow }
        if diff == 0 { return .green  }
        if diff == 1 { return .primary }
        return .red
    }
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: GolfCourse.self, GolfHole.self, Round.self, HoleScore.self, configurations: config)
    let course = GolfCourse(osmWayId: 1, name: "Lakeview", centerLat: 51.0, centerLon: -114.1)
    let hole = GolfHole(osmWayId: 10, ref: 4, par: 4, handicap: 7, teeLat: 51.0, teeLon: -114.1, greenLat: 51.001, greenLon: -114.1)
    let round = Round(course: course)
    container.mainContext.insert(course)
    container.mainContext.insert(hole)
    container.mainContext.insert(round)
    return HoleScoreEntryView(hole: hole, round: round)
        .modelContainer(container)
}
