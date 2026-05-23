import SwiftUI
import CoreLocation

/// Displays distance to the green for the current hole.
/// Uses the Watch's own GPS — no iPhone needed once the round is started.
struct DistanceView: View {

    let payload: RoundPayload

    @State private var currentHoleIndex: Int = 0
    @State private var distanceYards: Double?
    @State private var locationManager = WatchLocationManager()

    private var currentHole: HolePayload? {
        guard currentHoleIndex < payload.holes.count else { return nil }
        return payload.holes[currentHoleIndex]
    }

    var body: some View {
        VStack(spacing: 4) {

            // Hole + par
            HStack {
                Text("Hole \(currentHole.map { String($0.ref) } ?? "-")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let par = currentHole?.par {
                    Text("Par \(par)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Distance
            if let yards = distanceYards {
                VStack(spacing: 0) {
                    Text("\(Int(yards.rounded()))")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("yards to green")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            } else {
                ProgressView()
            }

            Spacer()

            // Hole navigation
            HStack {
                Button {
                    if currentHoleIndex > 0 {
                        currentHoleIndex -= 1
                    }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(currentHoleIndex == 0)

                Spacer()

                Button {
                    if currentHoleIndex < payload.holes.count - 1 {
                        currentHoleIndex += 1
                    }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(currentHoleIndex == payload.holes.count - 1)
            }
            .font(.caption)
        }
        .padding()
        .onReceive(locationManager.locationPublisher) { location in
            updateDistance(from: location)
        }
        .onChange(of: currentHoleIndex) { _, _ in
            if let loc = locationManager.lastLocation {
                updateDistance(from: loc)
            }
        }
        .onAppear {
            locationManager.start()
        }
        .onDisappear {
            locationManager.stop()
        }
    }

    private func updateDistance(from location: CLLocation) {
        guard let hole = currentHole else { return }
        let green = CLLocation(latitude: hole.greenLat, longitude: hole.greenLon)
        distanceYards = location.distance(from: green) * 1.09361
    }
}
