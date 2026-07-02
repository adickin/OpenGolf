import SwiftUI
import SwiftData

@main
struct OpenGolfTrakApp: App {

    // MARK: - SwiftData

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

    // MARK: - Services

    @State private var locationService = LocationService()
    @State private var roundSession: RoundSession
    @State private var phoneSession: PhoneSessionManager

    init() {
        let loc = LocationService()
        _locationService = State(initialValue: loc)
        _roundSession    = State(initialValue: RoundSession(locationService: loc))
        // Inject the shared container so watch messages can be persisted at app
        // scope, even when no round view is on screen (background relaunch).
        _phoneSession    = State(initialValue: PhoneSessionManager(
            modelContainer: OpenGolfTrakApp.modelContainer))
    }

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(roundSession)
                .environment(phoneSession)
        }
        .modelContainer(OpenGolfTrakApp.modelContainer)
    }
}
