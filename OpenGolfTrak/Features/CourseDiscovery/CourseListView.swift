import SwiftUI

/// Phase 2 — placeholder until Course Discovery is implemented.
struct CourseListView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Find a Course",
                systemImage: "flag.fill",
                description: Text("Course discovery coming in Phase 2.")
            )
            .navigationTitle("Courses")
        }
    }
}

#Preview { CourseListView() }
