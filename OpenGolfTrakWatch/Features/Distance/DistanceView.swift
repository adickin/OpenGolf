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
    @State private var roundComplete = false
    @State private var showClubDetail = false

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

    private var clubRecommendation: ClubBag.Recommendation? {
        guard let d = distanceToGreenYards else { return nil }
        return ClubBag.recommend(forYards: d)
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
            .sheet(isPresented: $showClubDetail) {
                if let rec = clubRecommendation {
                    ClubDetailView(recommendation: rec)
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
        .onChange(of: isNearGreen) { _, near in
            if near {
                focusMapOnGreen()
                // Default target = green centre so line shows immediately
                if let hole = currentHole {
                    shotTarget = CLLocationCoordinate2D(latitude: hole.greenLat,
                                                        longitude: hole.greenLon)
                }
            } else {
                focusMapOnCurrentHole()
                resetShotTarget()
            }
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
        .fullScreenCover(isPresented: $roundComplete) {
            VStack(spacing: 16) {
                Text("🏌️").font(.system(size: 44))
                Text("Round\nComplete!")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Button("Done") {
                    connectivity.receivedPayload = nil
                    roundComplete = false
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
        }
    }

    // MARK: - Full-screen map layout (far from green)

    private var fullScreenMapLayout: some View {
        MapReader { proxy in
            holeMapView
                .ignoresSafeArea()
                // Named coordinate space applied directly to the Map (inside holeMapView)
                // ties the gesture's coordinates unambiguously to the Map's own frame,
                // regardless of NavigationStack / ignoresSafeArea wrapping around it.
                // Using .local here previously caused taps to register above the finger
                // because .local was resolved against the outer ignoresSafeArea frame,
                // not the Map's actual render bounds.
                // .gesture() (not highPriority) lets overlay buttons still win.
                .gesture(
                    SpatialTapGesture(coordinateSpace: .named("farMap"))
                        .onEnded { value in
                            if let coord = proxy.convert(value.location, from: .named("farMap")) {
                                shotTarget = coord
                            }
                        }
                )
                // Hole info — VStack+Spacer+ignoresSafeArea mirrors the bottom-button
                // fix: container fills the physical screen so content lands at true top.
                .overlay {
                    VStack(alignment: .leading, spacing: 0) {
                        mapHoleInfo.padding(.leading, 8).padding(.top, 4)
                        Spacer()
                    }
                    .ignoresSafeArea()
                }
                // Back + Next at physical screen bottom (existing pattern)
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
            if let d = distanceToGreenYards {
                Text("\(Int(d.rounded())) yds")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.yellow)
            }
            if let rec = clubRecommendation {
                Button { showClubDetail = true } label: {
                    Text(rec.club.name)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.yellow, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 1)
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

    // MARK: - Near-green layout (map zoomed to green with coloured distance lines)
    //
    // Flag colour convention used on most courses:
    //   Yellow  = front of green
    //   White   = middle / pin position
    //   Red     = back of green

    private var nearGreenLayout: some View {
        MapReader { proxy in
            Map(position: $mapPosition) {
                // Green polygon (mint fill)
                if let hole = currentHole, hole.greenPolygonLats.count >= 3 {
                    let coords = zip(hole.greenPolygonLats, hole.greenPolygonLons)
                        .map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
                    MapPolygon(coordinates: coords)
                        .foregroundStyle(Color.mint.opacity(0.35))
                        .stroke(Color.mint, lineWidth: 2)
                }

                // Front / middle / back coloured lines
                if let ld = greenLineData {
                    MapPolyline(coordinates: [ld.front.start, ld.front.end])
                        .stroke(.yellow, style: StrokeStyle(lineWidth: 3))
                    Annotation("", coordinate: ld.front.labelCoord, anchor: .center) {
                        Text("\(ld.front.yards) yds").font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.yellow).padding(.horizontal, 3).padding(.vertical, 1)
                            .background(.black.opacity(0.75), in: Capsule())
                    }
                    MapPolyline(coordinates: [ld.middle.start, ld.middle.end])
                        .stroke(.white, style: StrokeStyle(lineWidth: 3))
                    Annotation("", coordinate: ld.middle.labelCoord, anchor: .center) {
                        Text("\(ld.middle.yards) yds").font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white).padding(.horizontal, 3).padding(.vertical, 1)
                            .background(.black.opacity(0.75), in: Capsule())
                    }
                    MapPolyline(coordinates: [ld.back.start, ld.back.end])
                        .stroke(.red, style: StrokeStyle(lineWidth: 3))
                    Annotation("", coordinate: ld.back.labelCoord, anchor: .center) {
                        Text("\(ld.back.yards) yds").font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.red).padding(.horizontal, 3).padding(.vertical, 1)
                            .background(.black.opacity(0.75), in: Capsule())
                    }
                }

                // User → selected target line + distance
                if let target = shotTarget, let loc = location {
                    let userCoord = loc.coordinate
                    MapPolyline(coordinates: [userCoord, target])
                        .stroke(.white, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    Annotation("", coordinate: midpoint(userCoord, target), anchor: .center) {
                        Text("\(distYards(userCoord, target)) yds")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 3).padding(.vertical, 1)
                            .background(.black.opacity(0.75), in: Capsule())
                    }
                    Annotation("", coordinate: target, anchor: .center) {
                        Circle().fill(.white.opacity(0.9)).frame(width: 10, height: 10)
                            .overlay(Circle().strokeBorder(.blue, lineWidth: 2))
                    }
                }

                UserAnnotation()
            }
            .mapStyle(.hybrid(elevation: .flat))
            .coordinateSpace(.named("nearMap"))
            .ignoresSafeArea()
            .gesture(
                SpatialTapGesture(coordinateSpace: .named("nearMap"))
                    .onEnded { value in
                        if let coord = proxy.convert(value.location, from: .named("nearMap")) {
                            shotTarget = coord
                        }
                    }
            )
            .overlay {
                VStack(alignment: .leading, spacing: 0) {
                    mapHoleInfo.padding(.leading, 8).padding(.top, 4)
                    Spacer()
                }
                .ignoresSafeArea()
            }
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
        .coordinateSpace(.named("farMap"))
        // No .mapControls {} — letting watchOS default controls stay active
        // so the Digital Crown can zoom the map.
    }

    // MARK: - Green line data (near-green map overlays)

    private struct GreenLineData {
        struct GreenLine {
            let start: CLLocationCoordinate2D
            let end: CLLocationCoordinate2D
            let labelCoord: CLLocationCoordinate2D   // off to one side of the line
            let yards: Int
        }
        let front: GreenLine
        let middle: GreenLine
        let back: GreenLine
    }

    /// Builds the three coloured lines (front/middle/back) drawn across the green.
    /// Lines are perpendicular to the player-to-green-centre approach bearing.
    private var greenLineData: GreenLineData? {
        guard let loc = location, let hole = currentHole else { return nil }

        let greenCenter    = CLLocationCoordinate2D(latitude: hole.greenLat, longitude: hole.greenLon)
        let greenCenterLoc = CLLocation(latitude: hole.greenLat, longitude: hole.greenLon)
        let polyLocs       = zip(hole.greenPolygonLats, hole.greenPolygonLons)
                               .map { CLLocation(latitude: $0, longitude: $1) }

        // Approach bearing (player → green centre) and its perpendicular
        let approachBrng = bearing(from: loc.coordinate, to: greenCenter)
        let perpBrng     = (approachBrng + 90).truncatingRemainder(dividingBy: 360)

        let middleYds = Int((loc.distance(from: greenCenterLoc) * 1.09361).rounded())

        let frontCoord, backCoord: CLLocationCoordinate2D
        let frontYds, backYds: Int
        let halfLen: Double   // metres — half-width of each line

        if polyLocs.count >= 3 {
            let sorted = polyLocs.sorted { loc.distance(from: $0) < loc.distance(from: $1) }
            frontCoord = sorted.first!.coordinate
            backCoord  = sorted.last!.coordinate
            frontYds   = Int((loc.distance(from: sorted.first!) * 1.09361).rounded())
            backYds    = Int((loc.distance(from: sorted.last!)  * 1.09361).rounded())
            // Lines span slightly wider than the front-to-centre depth of the green
            halfLen    = max(greenCenterLoc.distance(from: sorted.first!) * 2.0, 8)
        } else {
            let oppBrng = (approachBrng + 180).truncatingRemainder(dividingBy: 360)
            frontCoord  = offsetCoord(from: greenCenter, bearing: oppBrng, metres: 9)
            backCoord   = offsetCoord(from: greenCenter, bearing: approachBrng, metres: 9)
            frontYds    = max(0, middleYds - 5)
            backYds     = middleYds + 5
            halfLen     = 10
        }

        func makeLine(at coord: CLLocationCoordinate2D, yds: Int) -> GreenLineData.GreenLine {
            let s   = offsetCoord(from: coord, bearing: perpBrng,
                                  metres: halfLen)
            let e   = offsetCoord(from: coord,
                                  bearing: (perpBrng + 180).truncatingRemainder(dividingBy: 360),
                                  metres: halfLen)
            // Label sits just beyond the right end of the line
            let lbl = offsetCoord(from: s, bearing: perpBrng, metres: 5)
            return GreenLineData.GreenLine(start: s, end: e, labelCoord: lbl, yards: yds)
        }

        return GreenLineData(
            front:  makeLine(at: frontCoord,  yds: frontYds),
            middle: makeLine(at: greenCenter, yds: middleYds),
            back:   makeLine(at: backCoord,   yds: backYds)
        )
    }

    // MARK: - Actions

    private func confirmScore(strokes: Int, putts: Int?) {
        guard let hole = currentHole else { return }
        // Send score to iPhone
        connectivity.sendScore(holeRef: hole.ref, strokes: strokes, putts: putts)
        // Advance hole or finish round
        let isLast = currentHoleIndex == payload.holes.count - 1
        if isLast {
            connectivity.sendRoundFinish()
            roundComplete = true
        } else {
            currentHoleIndex += 1
            if let newHole = currentHole { connectivity.sendHoleChange(newHole.ref) }
            showScoreEntry = false
        }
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

    // MARK: - Camera

    private func focusMapOnGreen() {
        guard let hole = currentHole else { return }
        let poly = zip(hole.greenPolygonLats, hole.greenPolygonLons)
            .map { CLLocationCoordinate2D(latitude: $0, longitude: $1) }
        if poly.count >= 3 {
            let lats = poly.map(\.latitude)
            let lons = poly.map(\.longitude)
            let centre = CLLocationCoordinate2D(
                latitude:  (lats.min()! + lats.max()!) / 2,
                longitude: (lons.min()! + lons.max()!) / 2
            )
            withAnimation(.easeInOut(duration: 0.4)) {
                mapPosition = .region(MKCoordinateRegion(
                    center: centre,
                    span: MKCoordinateSpan(
                        latitudeDelta:  max((lats.max()! - lats.min()!) * 4.5, 0.0005),
                        longitudeDelta: max((lons.max()! - lons.min()!) * 4.5, 0.0005)
                    )
                ))
            }
        } else {
            withAnimation(.easeInOut(duration: 0.4)) {
                mapPosition = .camera(MapCamera(
                    centerCoordinate: CLLocationCoordinate2D(latitude: hole.greenLat,
                                                              longitude: hole.greenLon),
                    distance: 80
                ))
            }
        }
    }

    // MARK: - Geometry helpers

    private func midpoint(_ a: CLLocationCoordinate2D,
                           _ b: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude:  (a.latitude  + b.latitude)  / 2,
                               longitude: (a.longitude + b.longitude) / 2)
    }

    private func distYards(_ a: CLLocationCoordinate2D,
                             _ b: CLLocationCoordinate2D) -> Int {
        let locA = CLLocation(latitude: a.latitude, longitude: a.longitude)
        let locB = CLLocation(latitude: b.latitude, longitude: b.longitude)
        return Int((locA.distance(from: locB) * 1.09361).rounded())
    }

    /// Compass bearing in degrees (0–360) from coordinate `a` to `b`.
    private func bearing(from a: CLLocationCoordinate2D,
                          to b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude  * .pi / 180
        let lat2 = b.latitude  * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Returns a coordinate offset from `c` by `metres` along `bearing` degrees.
    private func offsetCoord(from c: CLLocationCoordinate2D,
                              bearing deg: Double,
                              metres: Double) -> CLLocationCoordinate2D {
        let R    = 6_371_000.0
        let d    = metres / R
        let brng = deg * .pi / 180
        let φ1   = c.latitude  * .pi / 180
        let λ1   = c.longitude * .pi / 180
        let φ2   = asin(sin(φ1) * cos(d) + cos(φ1) * sin(d) * cos(brng))
        let λ2   = λ1 + atan2(sin(brng) * sin(d) * cos(φ1), cos(d) - sin(φ1) * sin(φ2))
        return CLLocationCoordinate2D(latitude: φ2 * 180 / .pi, longitude: λ2 * 180 / .pi)
    }
}
