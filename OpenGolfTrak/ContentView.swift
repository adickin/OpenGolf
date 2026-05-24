import SwiftUI

struct ContentView: View {

    @Environment(RoundSession.self) private var roundSession

    var body: some View {
        TabView {
            CourseListView()
                .tabItem { Label("Courses", systemImage: "map") }

            HistoryView()
                .tabItem { Label("History", systemImage: "clock") }
        }
        .fullScreenCover(isPresented: Binding(
            get: { roundSession.status == .active },
            set: { _ in }
        )) {
            ActiveRoundView()
        }
        // Reset session after round finishes so a new round can be started
        .onChange(of: roundSession.status) { _, newStatus in
            if newStatus == .finished {
                Task {
                    try? await Task.sleep(for: .seconds(0.5))
                    roundSession.reset()
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
