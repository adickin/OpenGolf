import SwiftUI

struct ContentView: View {

    @Environment(RoundSession.self) private var roundSession

    /// Keep the fullScreenCover alive for both .active and .finished states
    /// so we can swap ActiveRoundView → RoundSummaryView without a dismiss flash.
    private var coverIsPresented: Bool {
        roundSession.status == .active || roundSession.status == .finished
    }

    var body: some View {
        TabView {
            CourseListView()
                .tabItem { Label("Courses", systemImage: "map") }

            HistoryView()
                .tabItem { Label("History", systemImage: "clock") }
        }
        .fullScreenCover(isPresented: Binding(
            get: { coverIsPresented },
            set: { _ in }
        )) {
            coverContent
        }
    }

    @ViewBuilder
    private var coverContent: some View {
        switch roundSession.status {
        case .active:
            ActiveRoundView()
        case .finished:
            if let round = roundSession.round {
                RoundSummaryView(round: round) {
                    roundSession.reset()
                }
            }
        case .idle:
            EmptyView()
        }
    }
}

#Preview {
    ContentView()
}
