import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            CourseListView()
                .tabItem { Label("Courses", systemImage: "map") }

            HistoryView()
                .tabItem { Label("History", systemImage: "clock") }
        }
    }
}

#Preview {
    ContentView()
}
