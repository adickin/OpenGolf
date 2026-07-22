import SwiftUI
import SwiftData

struct ActiveRoundView: View {

    @Environment(RoundSession.self) private var session
    @Environment(PhoneSessionManager.self) private var phoneSession
    @Environment(\.modelContext) private var context

    @State private var showFinishConfirmation = false
    @State private var showScorecard = false
    @State private var showClubDetail = false
    @State private var debugGPSMode = false   // only wired to UI in DEBUG builds
    @State private var useYards = true
    /// Stroke count from the inline picker — defaults to par, pre-filled from saved score.
    @State private var pendingStrokes: Int = 4
    /// Putt count — nil means the user hasn't opted to track putts for this hole.
    @State private var pendingPutts: Int? = nil
    @State private var showPuttsPicker = false

    private var clubRecommendation: ClubBag.Recommendation? {
        session.distanceToGreenYards.flatMap(ClubBag.recommend(forYards:))
    }

    var body: some View {
        ZStack {
            ActiveRoundMapView(session: session, debugGPSMode: $debugGPSMode)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
#if DEBUG
                // Debug GPS button sits flush-right, just below the top bar
                HStack {
                    Spacer()
                    debugGPSButton
                        .padding(.trailing, 12)
                        .padding(.top, 6)
                }
#endif
                Spacer()
                bottomCard
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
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
        // Club recommendation detail sheet
        .sheet(isPresented: $showClubDetail) {
            if let rec = clubRecommendation {
                ClubDetailView(recommendation: rec)
                    .presentationDetents([.height(260)])
            }
        }
        .confirmationDialog(
            hasUnscoredHoles ? "Incomplete Round" : "Finish Round?",
            isPresented: $showFinishConfirmation,
            titleVisibility: .visible
        ) {
            if hasUnscoredHoles {
                Button("Save Partial Round") { finishRound() }
                Button("Discard Round", role: .destructive) { discardRound() }
            } else {
                Button("Finish Round") { finishRound() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if hasUnscoredHoles {
                Text("You haven't entered scores for all holes. Save what you have, or discard the round entirely?")
            } else {
                Text("Your scorecard will be saved to history.")
            }
        }
        // Reset picker when hole changes
        .onChange(of: session.currentHole?.osmWayId) { _, _ in
            resetPendingScore()
        }
        .onAppear {
            resetPendingScore()
            // Persistence of watch scores/finish happens in PhoneSessionManager
            // against the shared context, so the badge below updates reactively.
            // These hooks are live-UI only — sync the on-screen hole + finish state.
            phoneSession.onHoleChanged = { [weak session] holeRef in
                session?.setCurrentHoleByRef(holeRef)
            }
            // Watch finished round → flip the on-screen session to its summary.
            phoneSession.onRoundFinished = { [weak session] in
                guard let session else { return }
                Task { @MainActor in session.finishRound() }
            }
        }
        .onDisappear {
            phoneSession.onHoleChanged = nil
            phoneSession.onRoundFinished = nil
        }
#if DEBUG
        // Mirror the debug fake GPS position to the Watch in real time.
        .onChange(of: session.debugFakeLocation) { _, newLoc in
            phoneSession.sendDebugLocation(newLoc?.coordinate)
        }
#endif
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 10) {
            VStack(spacing: 6) {
                Button { showScorecard = true } label: {
                    Image(systemName: "list.number")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .tint(.primary)

                if let rec = clubRecommendation {
                    Button { showClubDetail = true } label: {
                        Text(rec.club.name)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .tint(.primary)
                }
            }

            Spacer()

            VStack(spacing: 1) {
                HStack(spacing: 6) {
                    Text("Hole \(session.currentHole?.ref ?? 1)")
                        .font(.headline)
                    if let par = session.currentHole?.par {
                        Text("·").foregroundStyle(.secondary)
                        Text("Par \(par)").font(.subheadline.weight(.medium))
                    }
                    if let hcp = session.currentHole?.handicap {
                        Text("·").foregroundStyle(.secondary)
                        Text("HCP \(hcp)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                if let metres = session.distanceToGreenMetres {
                    Text("\(Int((metres * 1.09361).rounded())) yds to pin")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                // Saved score badge
                if let round = session.round,
                   let hole  = session.currentHole,
                   let score = round.score(for: hole) {
                    HStack(spacing: 4) {
                        Text("\(score.strokes) strokes")
                            .font(.caption.bold())
                            .foregroundStyle(.blue)
                        if let label = score.scoreLabel {
                            Text("· \(label)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            Button { showFinishConfirmation = true } label: {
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
        HStack(spacing: 12) {

            // ── Prev hole ────────────────────────────────────────────
            Button {
                session.goToPreviousHole()
                if let ref = session.currentHole?.ref { phoneSession.sendHoleChange(ref) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(.regularMaterial, in: Circle())
                    .foregroundStyle(canGoPrevious ? .primary : Color(.tertiaryLabel))
            }
            .disabled(!canGoPrevious)

            // ── Distance ─────────────────────────────────────────────
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let metres = session.distanceToGreenMetres {
                        let value = useYards ? metres * 1.09361 : metres
                        Text("\(Int(value.rounded()))")
                            .contentTransition(.numericText())
                            .animation(.spring(duration: 0.3), value: Int(value.rounded()))
                    } else {
                        Text("–").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .monospacedDigit()

                Button { withAnimation { useYards.toggle() } } label: {
                    Text(useYards ? "yards" : "metres")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            // ── Score pickers (strokes + optional putts) ─────────────
            VStack(alignment: .trailing, spacing: 4) {
                // Strokes (always visible)
                VStack(spacing: 2) {
                    Text("Strokes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Picker("Strokes", selection: $pendingStrokes) {
                        ForEach(1...10, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(.primary)
                    .frame(minWidth: 54)
                    if let par = session.currentHole?.par {
                        let diff = pendingStrokes - par
                        Text(toParLabel(diff))
                            .font(.caption2)
                            .foregroundStyle(toParColor(diff))
                    }
                }

                // Putts (optional)
                if showPuttsPicker {
                    HStack(spacing: 4) {
                        Picker("Putts", selection: Binding(
                            get: { pendingPutts ?? 2 },
                            set: { pendingPutts = $0 }
                        )) {
                            ForEach(0...5, id: \.self) { Text("\($0)p").tag($0) }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .tint(.secondary)
                        .frame(minWidth: 48)

                        Button {
                            showPuttsPicker = false
                            pendingPutts = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .font(.system(size: 14))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Button {
                        showPuttsPicker = true
                        pendingPutts = 2
                    } label: {
                        Label("+ putts", systemImage: "plus")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            // ── Next / Finish ─────────────────────────────────────────
            Button { saveScoreAndAdvance() } label: {
                HStack(spacing: 4) {
                    Text(isLastHole ? "Finish" : "Next")
                        .fontWeight(.semibold)
                    Image(systemName: isLastHole ? "flag.checkered" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.blue, in: Capsule())
                .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }

    // MARK: - Debug GPS button (DEBUG only)

#if DEBUG
    /// Three-state button: idle → waiting for tap → fake GPS active (with clear)
    private var debugGPSButton: some View {
        let hasFake = session.debugFakeLocation != nil
        return HStack(spacing: 0) {
            if debugGPSMode {
                Button { debugGPSMode = false } label: {
                    Label("Tap map…", systemImage: "location.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                }
                .buttonStyle(.plain)
                .background(Color.yellow, in: Capsule())

            } else if hasFake {
                Button { debugGPSMode = true } label: {
                    HStack(spacing: 5) {
                        Circle().fill(.red).frame(width: 7, height: 7)
                        Text("Fake GPS")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 5)
                }
                .buttonStyle(.plain)

                Button { session.debugFakeLocation = nil; debugGPSMode = false } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.trailing, 7).padding(.vertical, 5)
                }
                .buttonStyle(.plain)

            } else {
                Button { debugGPSMode = true } label: {
                    Label("Fake GPS", systemImage: "location.slash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            }
        }
        .background(
            debugGPSMode ? Color.yellow :
            hasFake      ? Color.red.opacity(0.8) :
                           Color.black.opacity(0.55),
            in: Capsule()
        )
        .overlay(Capsule().stroke(
            debugGPSMode ? Color.orange :
            hasFake      ? Color.red :
                           Color.white.opacity(0.25),
            lineWidth: 1
        ))
    }
#endif

    // MARK: - Helpers

    private var canGoPrevious: Bool {
        guard let course = session.round?.course,
              let current = session.currentHole else { return false }
        return course.sortedHoles.first?.osmWayId != current.osmWayId
    }

    private var isLastHole: Bool {
        guard let course = session.round?.course,
              let current = session.currentHole else { return false }
        return course.sortedHoles.last?.osmWayId == current.osmWayId
    }

    private func toParLabel(_ diff: Int) -> String {
        switch diff {
        case ..<(-2): return "Albatross"
        case -2:      return "Eagle"
        case -1:      return "Birdie"
        case  0:      return "Par"
        case  1:      return "Bogey"
        case  2:      return "Double"
        default:      return "+\(diff)"
        }
    }

    private func toParColor(_ diff: Int) -> Color {
        switch diff {
        case ..<(-1): return .yellow
        case -1:      return .green
        case  0:      return .primary
        case  1:      return .secondary
        default:      return .red
        }
    }

    // MARK: - Actions

    private func resetPendingScore() {
        if let hole  = session.currentHole,
           let round = session.round,
           let saved = round.score(for: hole) {
            pendingStrokes = saved.strokes
            if let p = saved.putts {
                pendingPutts = p
                showPuttsPicker = true
            } else {
                pendingPutts = nil
                showPuttsPicker = false
            }
        } else {
            pendingStrokes = session.currentHole?.par ?? 4
            pendingPutts = nil
            showPuttsPicker = false
        }
    }

    private func saveScoreAndAdvance() {
        guard let round = session.round,
              let hole  = session.currentHole else { return }

        // Upsert score
        if let existing = round.score(for: hole) {
            existing.strokes    = pendingStrokes
            existing.putts      = pendingPutts
            existing.recordedAt = .now
        } else {
            let score = HoleScore(hole: hole, round: round,
                                  strokes: pendingStrokes, putts: pendingPutts)
            context.insert(score)
            round.scores.append(score)
        }
        try? context.save()

        if isLastHole {
            showFinishConfirmation = true
        } else {
            session.advanceToNextHole()
            if let ref = session.currentHole?.ref { phoneSession.sendHoleChange(ref) }
        }
    }

    private var hasUnscoredHoles: Bool {
        guard let round = session.round,
              let course = round.course else { return false }
        return round.scores.count < course.sortedHoles.count
    }

    private func finishRound() {
        session.finishRound()
        try? context.save()
    }

    private func discardRound() {
        // Delete all scores then mark finished so the summary is skipped
        if let round = session.round {
            for score in round.scores { context.delete(score) }
            round.scores.removeAll()
        }
        session.finishRound()
        // Immediately reset so the round summary isn't shown
        session.reset()
        try? context.save()
    }

}
