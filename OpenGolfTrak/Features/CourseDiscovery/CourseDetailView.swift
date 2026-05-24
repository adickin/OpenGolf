import SwiftUI

struct CourseDetailView: View {

    let course: GolfCourse

    @Environment(\.modelContext) private var context
    @Environment(RoundSession.self) private var roundSession
    @Environment(PhoneSessionManager.self) private var phoneSession
    @State private var isLoadingDetail = false
    @State private var loadError: String?
    @State private var startRoundError: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {

                // Map
                CourseMapView(course: course)
                    .frame(height: 280)
                    .clipShape(Rectangle())

                VStack(alignment: .leading, spacing: 20) {

                    // Header info
                    courseHeader

                    Divider()

                    // Hole scorecard
                    holeScorecard

                }
                .padding()
            }
        }
        .navigationTitle(course.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .safeAreaInset(edge: .bottom) {
            startRoundButton
        }
        .task {
            await loadDetailIfNeeded()
        }
        .alert("Couldn't Load Course Data", isPresented: Binding(
            get: { loadError != nil },
            set: { if !$0 { loadError = nil } }
        )) {
            Button("Retry") { Task { await loadDetailIfNeeded(force: true) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(loadError ?? "")
        }
    }

    // MARK: - Sub-views

    private var courseHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let address = course.address {
                Label(address, systemImage: "mappin")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                if let phone = course.phone {
                    Link(destination: URL(string: "tel:\(phone.replacingOccurrences(of: " ", with: ""))")!) {
                        Label(phone, systemImage: "phone")
                            .font(.subheadline)
                    }
                }
                if let website = course.website, let url = URL(string: website) {
                    Link(destination: url) {
                        Label("Website", systemImage: "globe")
                            .font(.subheadline)
                    }
                }
            }

            if let op = course.courseOperator {
                Label(op, systemImage: "building.2")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var holeScorecard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scorecard")
                .font(.headline)

            if isLoadingDetail {
                HStack {
                    ProgressView()
                    Text("Loading holes…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else if course.sortedHoles.isEmpty {
                Text("Hole data not available for this course.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                scorecardTable
            }
        }
    }

    private var scorecardTable: some View {
        VStack(spacing: 0) {
            // Header row
            HStack {
                Text("Hole").frame(width: 44, alignment: .leading).font(.caption.bold())
                Spacer()
                Text("Par").frame(width: 36, alignment: .center).font(.caption.bold())
                Text("HCP").frame(width: 36, alignment: .center).font(.caption.bold())
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .background(.secondary.opacity(0.1))

            Divider()

            ForEach(course.sortedHoles) { hole in
                VStack(spacing: 0) {
                    HStack {
                        Text("\(hole.ref)")
                            .frame(width: 44, alignment: .leading)
                            .font(.body)
                        Spacer()
                        Text(hole.par.map(String.init) ?? "–")
                            .frame(width: 36, alignment: .center)
                            .font(.body)
                        Text(hole.handicap.map(String.init) ?? "–")
                            .frame(width: 36, alignment: .center)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)

                    Divider().padding(.leading, 12)
                }
            }

            // Totals row
            if let totalPar = course.sortedHoles.compactMap(\.par).reduce(0, +) as Int?,
               !course.sortedHoles.compactMap(\.par).isEmpty {
                HStack {
                    Text("Total")
                        .frame(width: 44, alignment: .leading)
                        .font(.body.bold())
                    Spacer()
                    Text("\(totalPar)")
                        .frame(width: 36, alignment: .center)
                        .font(.body.bold())
                    Text("–")
                        .frame(width: 36, alignment: .center)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(.secondary.opacity(0.1))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(.secondary.opacity(0.3), lineWidth: 1)
        )
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                Task { await loadDetailIfNeeded(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .disabled(isLoadingDetail)
        }
    }

    private var startRoundButton: some View {
        Button {
            startRound()
        } label: {
            Label("Start Round", systemImage: "figure.golf")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding()
        .background(.regularMaterial)
        .disabled(course.sortedHoles.isEmpty || roundSession.status == .active)
        .alert("Couldn't Start Round", isPresented: Binding(
            get: { startRoundError != nil },
            set: { if !$0 { startRoundError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(startRoundError ?? "")
        }
    }

    private func startRound() {
        let round = Round(course: course)
        context.insert(round)
        try? context.save()

        do {
            try roundSession.startRound(round: round)
        } catch {
            context.delete(round)
            startRoundError = error.localizedDescription
            return
        }

        // Push course + hole data to Watch
        let payload = RoundPayload(
            roundId: round.id,
            courseName: course.name,
            holes: course.sortedHoles.map {
                HolePayload(
                    ref:       $0.ref,
                    par:       $0.par,
                    handicap:  $0.handicap,
                    greenLat:  $0.greenLat,
                    greenLon:  $0.greenLon
                )
            }
        )
        phoneSession.sendRoundToWatch(payload)
    }

    // MARK: - Data loading

    private func loadDetailIfNeeded(force: Bool = false) async {
        guard !isLoadingDetail else { return }
        isLoadingDetail = true
        defer { isLoadingDetail = false }

        do {
            let repo = CourseRepository(context: context)
            try await repo.loadCourseDetail(course, forceRefresh: force)
        } catch {
            loadError = error.localizedDescription
        }
    }
}
