import SwiftUI
import WatchConnectivity

@main
struct OpenGolfTrakWatchApp: App {

    @StateObject private var connectivity = WatchSessionManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(connectivity)
        }
    }
}
