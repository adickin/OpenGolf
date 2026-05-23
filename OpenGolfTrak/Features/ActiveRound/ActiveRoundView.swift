import SwiftUI

/// Phase 3 — placeholder until Active Round is implemented.
struct ActiveRoundView: View {
    var body: some View {
        ContentUnavailableView(
            "Round in Progress",
            systemImage: "figure.golf",
            description: Text("Distance to green and scoring coming in Phase 3.")
        )
    }
}

#Preview { ActiveRoundView() }
