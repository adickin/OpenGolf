import SwiftUI
import WatchConnectivity
import UserNotifications

@main
struct OpenGolfTrakWatchApp: App {

    @StateObject private var connectivity = WatchSessionManager()
    @StateObject private var workoutSession = GolfWorkoutSession()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(connectivity)
                .task {
                    // Both permission sheets on first launch, before any round starts
                    await workoutSession.requestAuthorization()
                    try? await UNUserNotificationCenter.current()
                        .requestAuthorization(options: [.alert, .sound])
                }
                .onChange(of: connectivity.receivedPayload) { _, payload in
                    if payload != nil { workoutSession.begin() }
                    else              { workoutSession.end()   }
                }
                // Retry begin() when the app comes to the foreground — handles the case
                // where the round payload arrived while the wrist was down and
                // startSession() bailed out because the app wasn't active yet.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active, connectivity.receivedPayload != nil {
                        workoutSession.begin()
                    }
                }
        }
    }
}
