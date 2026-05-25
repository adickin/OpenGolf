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
        ZStack(alignment: .bottom) {
            // ── Full-screen map ──────────────────────────────────────
            ActiveRoundMapView(session: session)
                .ignoresSafeArea()

            // ── Top bar ──────────────────────────────────────────────
            VStack {
                topBar
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                Spacer()
            }

            // ── Bottom card ──────────────────────────────────────────
            bottomCard
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
        }
        .ignoresSafeArea(edges: .top)
        // Score entry sheet
        .sheet(isPresented: $showScoreEntry) {
            if let hole = session.currentHole, let round = session.round {
                HoleScoreEntryView(hole: hole, round: round)
                    .presentationDetents([.medium])
            }
        }
        // Scorecard sheet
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
        // Finish confirmation
        .confirmationDialog(
            "Finish Round?",
            isPresented: $showFinishConfirmation,
            titleVisibility: .visible
        ) {
            Button("Finish Round", role: .destructive) { finishRound() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your scorecard will be saved to history.")
        }
        .onAppear {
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

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 10) {
            // Scorecard button
            Button {
                showScorecard = true
            } label: {
                Image(systemName: "list.number")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .tint(.primary)

            Spacer()

            // Hole info pill
            VStack(spacing: 1) {
                HStack(spacing: 6) {
                    Text("Hole \(session.currentHole?.ref ?? 1)")
                        .font(.headline)
                    if let par = session.currentHole?.par {
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text("Par \(par)")
                            .font(.subheadline.weight(.medium))
                    }
                    if let hcp = session.currentHole?.handicap {
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text("HCP \(hcp)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                // Show saved score if entered
                if let round = session.round,
                   let hole  = session.currentHole,
                   let score = round.score(for: hole) {
                    HStack(spacing: 4) {
                        Text("\(score.strokes) strokes")
                            .font(.caption.bold())
                            .foregroundStyle(.blue)
                        if let label = score.scoreLabel {
                            Text("· \(label)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            // Finish button
            Button {
                showFinishConfirmation = true
            } label: {
                Text("Finish")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.red)
                    .frame(height: 36)
                    .padding(.horizontal, 14)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
    }

    // MARK: - Bottom card

    private var bottomCard: some View {
        VStack(spacing: 0) {
            // Distance
            distanceSection
                .padding(.top, 16)
                .padding(.horizontal, 16)

            Divider()
                .padding(.vertical, 12)
                .padding(.horizontal, 16)

            // Navigation + Enter Score
            HStack(spacing: 12) {
                // Previous hole
                Button {
                    session.goToPreviousHole()
                } label: {
                    Label("Prev", systemImage: "chevron.left")
                        .labelStyle(.iconOnly)
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.regularMaterial, in: Circle())
                        .foregroundStyle(canGoPrevious ? .primary : .secondary)
                }
                .disabled(!canGoPrevious)

                // Enter Score
                Button {
                    showScoreEntry = true
                } label: {
                    Label("Enter Score", systemImage: "pencil")
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                // Next hole
                Button {
                    session.advanceToNextHole()
                } label: {
                    Label("Next", systemImage: "chevron.right")
                        .labelStyle(.iconOnly)
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.regularMaterial, in: Circle())
                        .foregroundStyle(canGoNext ? .primary : .secondary)
                }
                .disabled(!canGoNext)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }

    // MARK: - Distance section

    private var distanceSection: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                if let metres = session.distanceToGreenMetres {
                    let value = useYards ? metres * 1.09361 : metres
                    Text("\(Int(value.rounded()))")
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.spring(duration: 0.3), value: Int(value.rounded()))
                } else {
                    Text("–")
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Button {
                    withAnimation { useYards.toggle() }
                } label: {
                    Text(useYards ? "yards  ⇄  metres" : "metres  ⇄  yards")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                if session.distanceToGreenMetres == nil {
                    Text("Acquiring GPS…")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            // Compass / target icon to reinforce "distance to green"
            VStack(spacing: 4) {
                Image(systemName: "flag.fill")
                    .font(.title)
                    .foregroundStyle(.green)
                Text("to green")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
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
