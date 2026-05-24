import SwiftUI
import MapKit

/// A compact course map used during an active round.
/// Highlights the current hole and shows the user's live GPS position.
struct ActiveRoundMapView: View {

    let session: RoundSession

    @State private var position: MapCameraPosition

    init(session: RoundSession) {
        self.session = session
        _position = State(initialValue: Self.initialPosition(for: session))
    }

    var body: some View {
        Map(position: $position) {
            courseContent
            currentHoleContent
            UserAnnotation()
        }
        .mapStyle(.hybrid(elevation: .flat))
        .mapControls { }
        .onChange(of: session.currentHole?.osmWayId) { _, _ in
            focusOnCurrentHole()
        }
    }

    // MARK: - Map content

    @MapContentBuilder
    private var courseContent: some MapContent {
        if let course = session.round?.course {
            // Course boundary
            if !course.boundaryCoords.isEmpty {
                MapPolygon(coordinates: course.boundaryCoords)
                    .foregroundStyle(.clear)
                    .stroke(.white.opacity(0.5), lineWidth: 1.5)
            }

            // All hole lines — subtle
            ForEach(course.sortedHoles) { hole in
                MapPolyline(coordinates: hole.wayCoordinates)
                    .stroke(.white.opacity(0.3),
                            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            }
        }
    }

    @MapContentBuilder
    private var currentHoleContent: some MapContent {
        if let hole = session.currentHole {
            // Active hole — bright and solid
            MapPolyline(coordinates: hole.wayCoordinates)
                .stroke(.yellow, style: StrokeStyle(lineWidth: 3))

            // Green marker
            Annotation("", coordinate: hole.greenCoordinate, anchor: .center) {
                Circle()
                    .fill(.green)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .shadow(radius: 2)
            }

            // Hole number at tee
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

    // MARK: - Camera

    private static func initialPosition(for session: RoundSession) -> MapCameraPosition {
        if let hole = session.currentHole {
            return .region(region(for: hole))
        }
        if let course = session.round?.course {
            return CourseMapView.cameraPosition(for: course)
        }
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
        guard !coords.isEmpty else {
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
