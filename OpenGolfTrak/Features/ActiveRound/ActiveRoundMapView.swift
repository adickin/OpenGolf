import SwiftUI
import MapKit
import CoreLocation

/// Full-screen map used during an active round.
///
/// - Draws the fairway polygon (pale green) and green polygon (mint) for the current hole.
///   Falls back to the tee-to-green line if polygon data is absent.
/// - Renders a shot-planning overlay: white dashed line (you → target) + yellow dashed line
///   (target → green), each labelled with yards.
/// - Tap anywhere on the map to move the shot target.
struct ActiveRoundMapView: View {

    let session: RoundSession

    @State private var position: MapCameraPosition
    @State private var shotTarget: CLLocationCoordinate2D?

#if DEBUG
    @State private var debugGPSMode = false
#endif

    init(session: RoundSession) {
        self.session = session
        _position = State(initialValue: Self.initialPosition(for: session))
    }

    // MARK: - Body

    var body: some View {
        MapReader { proxy in
            Map(position: $position) {
                courseContextContent
                currentHoleContent
                shotPlanningContent
                UserAnnotation()
#if DEBUG
                debugGPSAnnotation
#endif
            }
            .mapStyle(.hybrid(elevation: .flat))
            .mapControls { }
            .onTapGesture { screenPoint in
                guard let coord = proxy.convert(screenPoint, from: .local) else { return }
#if DEBUG
                if debugGPSMode {
                    // One-shot: set fake GPS then immediately return to shot-planning mode
                    session.debugFakeLocation = CLLocation(latitude: coord.latitude,
                                                           longitude: coord.longitude)
                    debugGPSMode = false
                    return
                }
#endif
                shotTarget = coord
            }
#if DEBUG
            .overlay(alignment: .topTrailing) {
                debugGPSButton
                    .padding(.top, 52)
                    .padding(.trailing, 8)
            }
#endif
        }
        .onChange(of: session.currentHole?.osmWayId) { _, _ in
            focusOnCurrentHole()
            resetShotTarget()
        }
        .onAppear {
            resetShotTarget()
        }
    }

    // MARK: - Course context (all other holes, subtle)

    @MapContentBuilder
    private var courseContextContent: some MapContent {
        if let course = session.round?.course {
            if !course.boundaryCoords.isEmpty {
                MapPolygon(coordinates: course.boundaryCoords)
                    .foregroundStyle(.clear)
                    .stroke(.white.opacity(0.4), lineWidth: 1.5)
            }
            ForEach(course.sortedHoles) { hole in
                if hole.osmWayId != session.currentHole?.osmWayId {
                    MapPolyline(coordinates: hole.wayCoordinates)
                        .stroke(.white.opacity(0.25),
                                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
            }
        }
    }

    // MARK: - Current hole (polygons + markers)

    @MapContentBuilder
    private var currentHoleContent: some MapContent {
        if let hole = session.currentHole {
            let course     = session.round?.course
            let fairwayPoly = course.flatMap {
                nearestFeature(type: .fairway, near: holeMidpointCoord(hole), in: $0)
            }
            let greenPoly = course.flatMap {
                nearestFeature(type: .green, near: hole.greenCoordinate, in: $0)
            }

            // Fairway — pale green fill, or fall back to yellow hole line
            if let fairwayPoly, !fairwayPoly.coordinates.isEmpty {
                MapPolygon(coordinates: fairwayPoly.coordinates)
                    .foregroundStyle(Color(red: 0.28, green: 0.72, blue: 0.28).opacity(0.30))
                    .stroke(Color(red: 0.28, green: 0.72, blue: 0.28).opacity(0.75), lineWidth: 1.5)
            } else {
                MapPolyline(coordinates: hole.wayCoordinates)
                    .stroke(.yellow, style: StrokeStyle(lineWidth: 3))
            }

            // Green — brighter mint fill
            if let greenPoly, !greenPoly.coordinates.isEmpty {
                MapPolygon(coordinates: greenPoly.coordinates)
                    .foregroundStyle(Color.mint.opacity(0.55))
                    .stroke(Color.mint, lineWidth: 2)
            }

            // Green centre pin (always shown)
            Annotation("", coordinate: hole.greenCoordinate, anchor: .center) {
                Circle()
                    .fill(.green)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .shadow(radius: 2)
            }

            // Tee number badge
            Annotation("", coordinate: hole.teeCoordinate, anchor: .center) {
                ZStack {
                    Circle().fill(.white).frame(width: 20, height: 20).shadow(radius: 1)
                    Text("\(hole.ref)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.black)
                }
            }
        }
    }

    // MARK: - Shot planning overlay

    // Precomputed to keep the @MapContentBuilder body free of complex expressions.

    private struct ShotPlanData {
        let target: CLLocationCoordinate2D
        let green: CLLocationCoordinate2D
        let targetMid: CLLocationCoordinate2D   // midpoint target→green
        let targetToGreenYards: Int
        let userCoord: CLLocationCoordinate2D?
        let userMid: CLLocationCoordinate2D?    // midpoint user→target
        let userToTargetYards: Int?
    }

    private var shotPlanData: ShotPlanData? {
        guard let target = shotTarget, let hole = session.currentHole else { return nil }
        let green = hole.greenCoordinate
        let t2gYds = distanceYards(from: target, to: green)
        let targetMid = midpoint(target, green)

        // Use effectiveLocation so the debug fake GPS shows correct shot-plan lines
        if let userLoc = session.effectiveLocation {
            let userCoord = userLoc.coordinate
            return ShotPlanData(
                target: target,
                green: green,
                targetMid: targetMid,
                targetToGreenYards: t2gYds,
                userCoord: userCoord,
                userMid: midpoint(userCoord, target),
                userToTargetYards: distanceYards(from: userCoord, to: target)
            )
        }
        return ShotPlanData(
            target: target,
            green: green,
            targetMid: targetMid,
            targetToGreenYards: t2gYds,
            userCoord: nil,
            userMid: nil,
            userToTargetYards: nil
        )
    }

#if DEBUG
    // MARK: - Debug GPS overlay

    @MapContentBuilder
    private var debugGPSAnnotation: some MapContent {
        if let loc = session.debugFakeLocation {
            Annotation("", coordinate: loc.coordinate, anchor: .center) {
                ZStack {
                    Circle().fill(.red.opacity(0.25)).frame(width: 28, height: 28)
                    Circle().fill(.red).frame(width: 12, height: 12)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                    Text("GPS")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(y: 12)
                }
            }
        }
    }

    private var debugGPSButton: some View {
        // Three states:
        //  1. No fake GPS, not in mode  → "Fake GPS" dark capsule
        //  2. In mode, waiting for tap  → "Tap map…" yellow capsule (tap = cancel)
        //  3. Fake GPS is set           → "🔴 GPS" red capsule + X to clear
        let hasFake = session.debugFakeLocation != nil

        return HStack(spacing: 4) {
            if debugGPSMode {
                // State 2 — waiting for map tap; tapping button cancels
                Button { debugGPSMode = false } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Tap map…")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.yellow, in: Capsule())
                    .overlay(Capsule().stroke(Color.orange, lineWidth: 1))
                }
                .buttonStyle(.plain)

            } else if hasFake {
                // State 3 — fake GPS active; tap main area to re-enter pick mode,
                //           tap X to clear entirely
                Button { debugGPSMode = true } label: {
                    HStack(spacing: 4) {
                        Circle().fill(.red).frame(width: 7, height: 7)
                        Text("Fake GPS")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 8)
                    .padding(.trailing, 2)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.plain)

                Button {
                    session.debugFakeLocation = nil
                    debugGPSMode = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.trailing, 6)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            } else {
                // State 1 — no fake GPS
                Button { debugGPSMode = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "location.slash")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Fake GPS")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            }
        }
        .background(
            debugGPSMode ? Color.yellow :
            hasFake      ? Color.red.opacity(0.75) :
                           Color.black.opacity(0.6),
            in: Capsule()
        )
        .overlay(Capsule().stroke(
            debugGPSMode ? Color.orange :
            hasFake      ? Color.red :
                           Color.white.opacity(0.3),
            lineWidth: 1
        ))
    }
#endif

    @MapContentBuilder
    private var shotPlanningContent: some MapContent {
        if let d = shotPlanData {
            // ── Target → green (yellow dashed) ───────────────────────
            MapPolyline(coordinates: [d.target, d.green])
                .stroke(.yellow, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))

            Annotation("", coordinate: d.targetMid, anchor: .center) {
                distanceBadge("\(d.targetToGreenYards) yds", tint: .yellow)
            }

            // ── User → target (white dashed, GPS-gated) ──────────────
            if let userCoord = d.userCoord,
               let userMid   = d.userMid,
               let u2tYds    = d.userToTargetYards {
                MapPolyline(coordinates: [userCoord, d.target])
                    .stroke(.white, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))

                Annotation("", coordinate: userMid, anchor: .center) {
                    distanceBadge("\(u2tYds) yds", tint: .white)
                }
            }

            // ── Shot target marker ────────────────────────────────────
            Annotation("", coordinate: d.target, anchor: .center) {
                ZStack {
                    Circle()
                        .fill(.white.opacity(0.9))
                        .frame(width: 18, height: 18)
                    Circle()
                        .strokeBorder(Color.blue, lineWidth: 3)
                        .frame(width: 18, height: 18)
                }
                .shadow(radius: 3)
            }
        }
    }

    // MARK: - Shot target management

    private func resetShotTarget() {
        guard let hole = session.currentHole else { shotTarget = nil; return }
        if let course = session.round?.course,
           let fairway = nearestFeature(type: .fairway, near: holeMidpointCoord(hole), in: course),
           !fairway.coordinates.isEmpty {
            shotTarget = centroid(of: fairway.coordinates)
        } else {
            shotTarget = twoThirdsPoint(of: hole.wayCoordinates)
        }
    }

    // MARK: - Feature lookup (spatial proximity, max 250 m)

    private func nearestFeature(type featureType: CourseFeature.FeatureType,
                                 near reference: CLLocationCoordinate2D,
                                 in course: GolfCourse) -> CourseFeature? {
        let refLoc = CLLocation(latitude: reference.latitude, longitude: reference.longitude)
        let maxDist: CLLocationDistance = 250
        return course.features
            .filter { $0.featureType == featureType && !$0.coordinates.isEmpty }
            .compactMap { feature -> (CourseFeature, CLLocationDistance)? in
                let c = centroid(of: feature.coordinates)
                let d = refLoc.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude))
                return d < maxDist ? (feature, d) : nil
            }
            .min(by: { $0.1 < $1.1 })
            .map(\.0)
    }

    // MARK: - Geometry helpers

    private func holeMidpointCoord(_ hole: GolfHole) -> CLLocationCoordinate2D {
        let coords = hole.wayCoordinates
        guard !coords.isEmpty else { return hole.greenCoordinate }
        return coords[coords.count / 2]
    }

    private func centroid(of coords: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        guard !coords.isEmpty else { return CLLocationCoordinate2D() }
        let lat = coords.map(\.latitude).reduce(0, +)  / Double(coords.count)
        let lon = coords.map(\.longitude).reduce(0, +) / Double(coords.count)
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private func midpoint(_ a: CLLocationCoordinate2D,
                           _ b: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude:  (a.latitude  + b.latitude)  / 2,
            longitude: (a.longitude + b.longitude) / 2
        )
    }

    private func twoThirdsPoint(of coords: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        guard !coords.isEmpty else { return CLLocationCoordinate2D() }
        return coords[min(coords.count * 2 / 3, coords.count - 1)]
    }

    private func distanceYards(from: CLLocationCoordinate2D,
                                to: CLLocationCoordinate2D) -> Int {
        let a = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let b = CLLocation(latitude: to.latitude,   longitude: to.longitude)
        return Int((a.distance(from: b) * 1.09361).rounded())
    }

    // MARK: - Distance badge

    @ViewBuilder
    private func distanceBadge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.black.opacity(0.65), in: Capsule())
    }

    // MARK: - Camera

    private static func initialPosition(for session: RoundSession) -> MapCameraPosition {
        if let hole = session.currentHole { return .region(region(for: hole)) }
        if let course = session.round?.course { return CourseMapView.cameraPosition(for: course) }
        return .automatic
    }

    private func focusOnCurrentHole() {
        guard let hole = session.currentHole else { return }
        withAnimation(.easeInOut(duration: 0.5)) {
            position = .region(Self.region(for: hole))
        }
    }

    private static func region(for hole: GolfHole) -> MKCoordinateRegion {
        let coords = hole.wayCoordinates
        guard coords.count >= 2 else {
            return MKCoordinateRegion(
                center: hole.teeCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.003, longitudeDelta: 0.003)
            )
        }
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude:  (lats.min()! + lats.max()!) / 2,
            longitude: (lons.min()! + lons.max()!) / 2
        )
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(
                latitudeDelta:  (lats.max()! - lats.min()!) * 2.5,
                longitudeDelta: (lons.max()! - lons.min()!) * 2.5
            )
        )
    }
}
