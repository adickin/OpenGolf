import SwiftUI
import SwiftData

struct ActiveRoundView: View {

    @Environment(RoundSession.self) private var session
    @Environment(PhoneSessionManager.self) private var phoneSession
    @Environment(\.modelContext) private var context

    @State private var showScoreEntry = false
    @State private var showFinishConfirmation = false
    @State private var showScorecard = false
    @State private var useYards = true

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                holeHeader
                    .padding(.horizontal)
                    .padding(.top, 8)

                distanceDisplay

                holeNavigation

                ActiveRoundMapView(session: session)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)

                Spacer(minLength: 0)
            }
            .navigationTitle(session.round?.course?.name ?? "Round")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showScorecard = true
                    } label: {
                        Label("Scorecard", systemImage: "list.number")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Finish") { showFinishConfirmation = true }
                        .foregroundStyle(.red)
                }
            }
            .safeAreaInset(edge: .bottom) {
                enterScoreButton
            }
        }
        .confirmationDialog("Finish Round?",
                            isPresented: $showFinishConfirmation,
                            titleVisibility: .visible) {
            Button("Finish Round", role: .destructive) { finishRound() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your scorecard will be saved to history.")
        }
        .sheet(isPresented: $showScoreEntry) {
            if let hole = session.currentHole, let round = session.round {
                HoleScoreEntryView(hole: hole, round: round)
                    .presentationDetents([.medium])
            }
        }
        .sheet(isPresented: $showScorecard) {
            if let round = session.round {
                NavigationStack {
                    ScorecardView(
                        round: round,
                        currentHole: session.currentHole
                    ) { selectedHole in
                        session.selectHole(selectedHole)
                        showScorecard = false
                    }
                    .navigationTitle("Scorecard")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showScorecard = false }
                        }
                    }
                }
                .presentationDetents([.large])
            }
        }
        .onAppear {
            // Wire Watch score updates → SwiftData
            phoneSession.onScoreReceived = { [weak session] holeRef, strokes, putts in
                guard let session else { return }
                Task { @MainActor in
                    saveWatchScore(holeRef: holeRef, strokes: strokes, putts: putts, session: session)
                }
            }
        }
        .onDisappear {
            phoneSession.onScoreReceived = nil
        }
    }

    // MARK: - Sub-views

    private var holeHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Hole \(session.currentHole?.ref ?? 1)")
                    .font(.title2.bold())
                if let par = session.currentHole?.par {
                    Text("Par \(par)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let handicap = session.currentHole?.handicap {
                    Text("HCP \(handicap)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let round = session.round,
                   let hole  = session.currentHole,
                   let score = round.score(for: hole) {
                    Text("\(score.strokes) strokes")
                        .font(.subheadline.bold())
                        .foregroundStyle(.blue)
                }
            }
        }
    }

    private var distanceDisplay: some View {
        VStack(spacing: 6) {
            if let metres = session.distanceToGreenMetres {
                let value = useYards ? metres * 1.09361 : metres
                Text("\(Int(value.rounded()))")
                    .font(.system(size: 88, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.spring(duration: 0.3), value: Int(value.rounded()))
            } else {
                Text("–")
                    .font(.system(size: 88, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Button {
                withAnimation { useYards.toggle() }
            } label: {
                Text(useYards ? "yards  ⇄ metres" : "metres  ⇄ yards")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            if session.distanceToGreenMetres == nil {
                Text("Acquiring GPS…")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private var holeNavigation: some View {
        HStack(spacing: 60) {
            Button {
                session.goToPreviousHole()
            } label: {
                Image(systemName: "chevron.left.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(canGoPrevious ? .blue : .secondary)
            }
            .disabled(!canGoPrevious)

            Button {
                session.advanceToNextHole()
            } label: {
                Image(systemName: "chevron.right.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(canGoNext ? .blue : .secondary)
            }
            .disabled(!canGoNext)
        }
        .padding(.bottom, 12)
    }

    private var enterScoreButton: some View {
        Button {
            showScoreEntry = true
        } label: {
            Label("Enter Score", systemImage: "pencil")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding()
        .background(.regularMaterial)
    }

    // MARK: - Helpers

    private var canGoPrevious: Bool {
        guard let course = session.round?.course,
              let current = session.currentHole else { return false }
        return course.sortedHoles.first?.osmWayId != current.osmWayId
    }

    private var canGoNext: Bool {
        guard let course = session.round?.course,
              let current = session.currentHole else { return false }
        return course.sortedHoles.last?.osmWayId != current.osmWayId
    }

    // MARK: - Actions

    private func finishRound() {
        session.finishRound()
        try? context.save()
    }

    private func saveWatchScore(holeRef: Int, strokes: Int, putts: Int?, session: RoundSession) {
        guard let round = session.round,
              let hole  = session.round?.course?.sortedHoles.first(where: { $0.ref == holeRef })
        else { return }

        if let existing = round.score(for: hole) {
            existing.strokes = strokes
            existing.putts   = putts
        } else {
            let score = HoleScore(hole: hole, round: round, strokes: strokes, putts: putts)
            context.insert(score)
            round.scores.append(score)
        }
        try? context.save()
    }
}
