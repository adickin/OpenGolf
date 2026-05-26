import SwiftUI

struct ContentView: View {
    @EnvironmentObject var connectivity: WatchSessionManager

    var body: some View {
        if let payload = connectivity.receivedPayload {
            DistanceView(
                payload: payload,
                currentHoleRef: connectivity.currentHoleRef
            )
        } else {
            VStack(spacing: 8) {
                Image(systemName: "iphone.and.arrow.forward")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Start a round\non your iPhone")
                    .multilineTextAlignment(.center)
                    .font(.caption)
            }
        }
    }
}
