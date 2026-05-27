import SwiftUI
import MapKit
import CoreLocation

/// Main round view on the Watch.
///
/// **Far from green (> 80 yards):** Shows a hole map with a movable shot-planning target.
/// Tap anywhere on the map to reposition the target and see updated distances.
///
/// **Near the green (≤ 80 yards):** Switches to a front / middle / back distance panel.
/// If the green polygon was included in the payload, front and back are computed from
/// the polygon edges; otherwise they are estimated ± 5 yards from the centre.
struct DistanceView: View {

    let payload: RoundPayload
    /// Driven by WatchSessionManager — nil before first sync, then reflects iPhone.
    let currentHoleRef: Int?

    @EnvironmentObject private var connectivity: WatchSessionManager
    @State private var currentHoleIndex: Int = 0
    @State private var location: CLLocation?
    @State private var locationManager = WatchLocationManager()
    @State private var showScoreEntry = false
    @State private var shotTarget: CLLocationCoordinate2D?
    @State private var mapPosition: MapCameraPosition = .automatic

    // Near-green threshold in yards
    private let nearGreenThreshold: Double = 80

    private var currentHole: HolePayload? {
        guard currentHoleIndex < payload.holes.count else { return nil }
        return payload.holes[currentHoleIndex]
    }

    private var distanceToGreenYards: Double? {
        guard let loc = location, let hole = currentHole else { return nil }
        let green = CLLocation(latitude: hole.greenLat, longitude: hole.greenLon)
        return loc.distance(from: green) * 1.09361
    }

    private var isNearGreen: Bool {
        guard let d = distanceToGreenYards else { return false }
        return d <= nearGreenThreshold
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                if isNearGreen {
                    nearGreenLayout
                } else {
                    fullScreenMapLayout
                }
            }
            .navigationDestination(isPresented: $showScoreEntry) {
                if let hole = currentHole {
                    ScoreEntryView(holeRef: hole.ref, par: hole.par) { strokes, putts in
                        confirmScore(strokes: strokes, putts: putts)
                    }
                }
            }
        }
        .onReceive(locationManager.locationPublisher) { loc in
#if DEBUG
            // Ignore real GPS while a debug fake location is active
            guard connectivity.debugFakeLocation == nil else { return }
#endif
            location = loc
        }
#if DEBUG
        .onChange(of: connectivity.debugFakeLocation) { _, fakeLoc in
            // Apply incoming fake location immediately (sent from iPhone debug menu)
            if let fakeLoc { location = fakeLoc }
            // When cleared (nil), the next real GPS reading will repopulate location
        }
#endif
        .onChange(of: currentHoleRef) { _, newRef in
            guard let newRef else { return }
            syncToHoleRef(newRef)
        }
        .onChange(of: currentHoleIndex) { _, _ in
            resetShotTarget()
            focusMapOnCurrentHole()
        }
        .onAppear {
            locationManager.start()
            if let ref = currentHoleRef { syncToHoleRef(ref) }
            resetShotTarget()
            focusMapOnCurrentHole()
            connectivity.onHoleChanged = { ref in syncToHoleRef(ref) }
        }
        .onDisappear {
            locationManager.stop()
            connectivity.onHoleChanged = nil
        }
    }

    // MARK: - Full-screen map layout (far from green)
    //
    // Gesture strategy on watchOS:
    //   • The Map itself has NO tap gesture — native MapKit gesture recognizers
    //     bypass SwiftUI's gesture priority system, so buttons in a ZStack/overlay
    //     over a tap-gesture Map will never win.
    //   • Instead we wrap everything in MapReader and add a transparent Color.clear
    //     overlay that holds the shot-planning tap. SwiftUI routes gestures to the
    //     highest overlay first, so buttons added in LATER overlays always win.

    private var fullScreenMapLayout: some View {
        MapReader { proxy in
            holeMapView
                .ignoresSafeArea()
                // Layer 1 — transparent tap catcher for shot planning.
                // .ignoresSafeArea() so its coordinate space exactly matches the
                // map (otherwise the tap point is offset by the safe-area inset).
                .overlay {
                    Color.clear
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { point in
                            if let coord = proxy.convert(point, from: .local) {
                                shotTarget = coord
                            }
                        }
                }
                // Layer 2 — hole info chip (top-left), above tap catcher
                .overlay(alignment: .topLeading) {
                    mapHoleInfo
                        .padding(.leading, 8)
                        .padding(.top, 4)
                }
                // Layer 3 — back + next buttons pinned to the physical screen bottom.
                // A VStack with Spacer() + .ignoresSafeArea() on the outer container
                // fills from physical edge to physical edge, so the HStack lands at
                // the true bottom of the display, not the safe-area boundary.
                // Spacer has no hit area → taps in the middle still fall through to Layer 1.
                .overlay {
                    VStack(spacing: 0) {
                        Spacer()
                        HStack(alignment: .bottom) {
                            mapBackButton.padding(.leading, 4)
                            Spacer()
                            mapNextButton.padding(.trailing, 4)
                        }
                        .padding(.bottom, 4)
                    }
                    .ignoresSafeArea()
                }
        }
    }

    private var mapHoleInfo: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Hole \(currentHole?.ref ?? 1)")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
            if let par = currentHole?.par {
                let hcpStr = currentHole?.handicap.map { "  HCP \($0)" } ?? ""
                Text("Par \(par)\(hcpStr)")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .shadow(color: .black.opacity(0.9), radius: 3, x: 0, y: 1)
    }

    private var mapBackButton: some View {
        Button {
            if currentHoleIndex > 0 { currentHoleIndex -= 1 }
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)        // larger hit area
                .background(Color.black.opacity(0.65), in: Circle())
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .disabled(currentHoleIndex == 0)
        .opacity(currentHoleIndex == 0 ? 0.3 : 1)
    }

    private var mapNextButton: some View {
        let isLast = currentHoleIndex == payload.holes.count - 1
        return Button { showScoreEntry = true } label: {
            HStack(spacing: 3) {
                Text(isLast ? "Finish" : "Next")
                    .font(.system(size: 12, weight: .bold))
                Image(systemName: isLast ? "flag.checkered" : "chevron.right")
                    .font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)                   // taller tap target
            .background(Color.black.opacity(0.65), in: Capsule())
        }
        .buttonStyle(.plain)
        .contentShape(Capsule())
    }

    // MARK: - Near-green layout

    private var nearGreenLayout: some View {
        VStack(spacing: 0) {
            holeHeader
                .padding(.horizontal, 8)
                .padding(.top, 4)
            greenDistancesView
            bottomBar
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        }
    }

    // MARK: - Hole header

    private var holeHeader: some View {
        HStack {
            Text("Hole \(currentHole.map { String($0.ref) } ?? "–")")
                .font(.caption.bold())
            Spacer()
            if let par = currentHole?.par {
                Text("Par \(par)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let hcp = currentHole?.handicap {
                Text("HCP \(hcp)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Far mode: hole map

    // Returns the map with annotations but NO tap gesture.
    // Tap handling lives in fullScreenMapLayout's Color.clear overlay so that
    // SwiftUI overlay gesture priority gives buttons guaranteed precedence.
    private var holeMapView: some View {
        Map(position: $mapPosition) {
            // Hole way (white dashed)
            if let hole = currentHole, hole.wayLats.count >= 2 {
                let coords = zip(hole.wayLats, hole.wayLons)
                    .map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
                MapPolyline(coordinates: coords)
                    .stroke(.white.opacity(0.7),
                            style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
            }

            // Shot target lines + markers
            if let target = shotTarget, let hole = currentHole {
                let green = CLLocationCoordinate2D(latitude: hole.greenLat,
                                                   longitude: hole.greenLon)
                // Target → green (yellow)
                MapPolyline(coordinates: [target, green])
                    .stroke(.yellow, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))

                Annotation("", coordinate: midpoint(target, green), anchor: .center) {
                    Text("\(distYards(target, green)) yds")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.7), in: Capsule())
                }

                // User → target (white), if GPS available
                if let loc = location {
                    let userCoord = loc.coordinate
                    MapPolyline(coordinates: [userCoord, target])
                        .stroke(.white, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))

                    Annotation("", coordinate: midpoint(userCoord, target), anchor: .center) {
                        Text("\(distYards(userCoord, target)) yds")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.7), in: Capsule())
                    }
                }

                // Shot target marker
                Annotation("", coordinate: target, anchor: .center) {
                    Circle()
                        .fill(.white.opacity(0.9))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(.blue, lineWidth: 2))
                }

                // Green pin
                Annotation("", coordinate: green, anchor: .center) {
                    Circle()
                        .fill(.green)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                }
            }

            UserAnnotation()
        }
        .mapStyle(.hybrid(elevation: .flat))
        // No .mapControls {} — letting watchOS default controls stay active
        // so the Digital Crown can zoom the map.
    }

    // MARK: - Near mode: front / middle / back

    private var greenDistancesView: some View {
        VStack(spacing: 6) {
            Spacer()

            if let loc = location, let hole = currentHole {
                let (front, middle, back) = greenDistances(from: loc, hole: hole)

                HStack(alignment: .bottom, spacing: 0) {
                    greenDistanceCell(label: "Front", yards: front, color: .secondary)
                    Spacer()
                    greenDistanceCell(label: "Middle", yards: middle, color: .primary)
                    Spacer()
                    greenDistanceCell(label: "Back", yards: back, color: .secondary)
                }
                .padding(.horizontal, 8)

                // Visual line across the green
                greenLines(front: front, middle: middle, back: back)
                    .padding(.horizontal, 8)
            } else {
                ProgressView()
            }

            Spacer()
        }
    }

    private func greenDistanceCell(label: String, yards: Int, color: Color) -> some View {
        VStack(spacing: 1) {
            Text("\(yards)")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
    }

    private func greenLines(front: Int, middle: Int, back: Int) -> some View {
        // Three vertical tick marks representing front, mid, back of green
        GeometryReader { geo in
            let w = geo.size.width
            let total = Double(max(back - front, 1))
            let midX  = w * CGFloat((Double(middle - front)) / total)

            ZStack(alignment: .leading) {
                // Base line
                Rectangle()
                    .fill(Color.green.opacity(0.4))
                    .frame(height: 3)
                    .cornerRadius(1.5)

                // Front tick
                tickMark(at: 0, in: w, color: .secondary)
                // Mid tick (larger)
                tickMark(at: midX, in: w, color: .green, height: 10)
                // Back tick
                tickMark(at: w, in: w, color: .secondary)
            }
        }
        .frame(height: 12)
    }

    private func tickMark(at x: CGFloat, in _: CGFloat,
                           color: Color, height: CGFloat = 7) -> some View {
        Rectangle()
            .fill(color)
            .frame(width: 2, height: height)
            .offset(x: x - 1)
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        HStack {
            // Prev
            Button {
                if currentHoleIndex > 0 { currentHoleIndex -= 1 }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .foregroundStyle(currentHoleIndex > 0 ? .primary : .tertiary)
            .disabled(currentHoleIndex == 0)

            Spacer()

            // Next — shows score entry first
            Button {
                showScoreEntry = true
            } label: {
                HStack(spacing: 3) {
                    Text(currentHoleIndex == payload.holes.count - 1 ? "Finish" : "Next")
                        .font(.caption.bold())
                    Image(systemName: currentHoleIndex == payload.holes.count - 1
                          ? "flag.checkered" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.blue, in: Capsule())
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Actions

    private func confirmScore(strokes: Int, putts: Int?) {
        guard let hole = currentHole else { return }
        // Send score to iPhone
        connectivity.sendScore(holeRef: hole.ref, strokes: strokes, putts: putts)
        // Advance hole
        let isLast = currentHoleIndex == payload.holes.count - 1
        if !isLast {
            currentHoleIndex += 1
            // Notify iPhone of hole change
            if let newHole = currentHole {
                connectivity.sendHoleChange(newHole.ref)
            }
        }
        showScoreEntry = false
    }

    private func syncToHoleRef(_ ref: Int) {
        if let idx = payload.holes.firstIndex(where: { $0.ref == ref }) {
            currentHoleIndex = idx
        }
    }

    // MARK: - Shot target

    private func resetShotTarget() {
        guard let hole = currentHole else { shotTarget = nil; return }
        let coords = zip(hole.wayLats, hole.wayLons)
            .map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
        if !coords.isEmpty {
            let idx = min(coords.count * 2 / 3, coords.count - 1)
            shotTarget = coords[idx]
        } else {
            shotTarget = CLLocationCoordinate2D(latitude: hole.greenLat, longitude: hole.greenLon)
        }
    }

    private func focusMapOnCurrentHole() {
        guard let hole = currentHole else { return }
        let coords = zip(hole.wayLats, hole.wayLons)
            .map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
        guard !coords.isEmpty else {
            mapPosition = .camera(MapCamera(
                centerCoordinate: CLLocationCoordinate2D(latitude: hole.greenLat,
                                                          longitude: hole.greenLon),
                distance: 400
            ))
            return
        }
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude:  (lats.min()! + lats.max()!) / 2,
            longitude: (lons.min()! + lons.max()!) / 2
        )
        withAnimation(.easeInOut(duration: 0.5)) {
            mapPosition = .region(MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(
                    latitudeDelta:  max((lats.max()! - lats.min()!) * 1.8, 0.002),
                    longitudeDelta: max((lons.max()! - lons.min()!) * 1.8, 0.002)
                )
            ))
        }
    }

    // MARK: - Green distances

    /// Returns (front, middle, back) yard distances from the user's location.
    private func greenDistances(from location: CLLocation,
                                 hole: HolePayload) -> (Int, Int, Int) {
        let greenLoc = CLLocation(latitude: hole.greenLat, longitude: hole.greenLon)
        let middleYards = Int((location.distance(from: greenLoc) * 1.09361).rounded())

        let polyCoords = zip(hole.greenPolygonLats, hole.greenPolygonLons)
            .map { CLLocation(latitude: $0, longitude: $1) }

        if polyCoords.count >= 3 {
            // Sort polygon points by distance from user
            let sorted = polyCoords.sorted { location.distance(from: $0) < location.distance(from: $1) }
            let frontYards = Int((location.distance(from: sorted.first!) * 1.09361).rounded())
            let backYards  = Int((location.distance(from: sorted.last!)  * 1.09361).rounded())
            return (frontYards, middleYards, backYards)
        } else {
            // Estimate: ± 5 yards without polygon data
            return (max(0, middleYards - 5), middleYards, middleYards + 5)
        }
    }

    // MARK: - Geometry helpers

    private func midpoint(_ a: CLLocationCoordinate2D,
                           _ b: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude:  (a.latitude  + b.latitude)  / 2,
            longitude: (a.longitude + b.longitude) / 2
        )
    }

    private func distYards(_ a: CLLocationCoordinate2D,
                             _ b: CLLocationCoordinate2D) -> Int {
        let locA = CLLocation(latitude: a.latitude, longitude: a.longitude)
        let locB = CLLocation(latitude: b.latitude, longitude: b.longitude)
        return Int((locA.distance(from: locB) * 1.09361).rounded())
    }
}
