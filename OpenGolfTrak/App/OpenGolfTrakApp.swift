import SwiftUI
import SwiftData

@main
struct OpenGolfTrakApp: App {

    static let modelContainer: ModelContainer = {
        let schema = Schema([
            GolfCourse.self,
            GolfHole.self,
            CourseFeature.self,
            Round.self,
            HoleScore.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(OpenGolfTrakApp.modelContainer)
    }
}
