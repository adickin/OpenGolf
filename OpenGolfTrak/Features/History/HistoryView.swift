import SwiftUI

/// Phase 4 — placeholder until Round History is implemented.
struct HistoryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No Rounds Yet",
                systemImage: "clock",
                description: Text("Your round history will appear here.")
            )
            .navigationTitle("History")
        }
    }
}

#Preview { HistoryView() }
