import SwiftUI
import MapKit

struct CourseMapView: View {

    let course: GolfCourse

    // Camera starts fitting the full course boundary
    @State private var position: MapCameraPosition

    init(course: GolfCourse) {
        self.course = course
        _position = State(initialValue: Self.cameraPosition(for: course))
    }

    var body: some View {
        Map(position: $position) {
            courseOverlays
            clubhouseAnnotation
            holeOverlays
        }
        .mapStyle(.hybrid(elevation: .flat))
        .onChange(of: course.osmWayId) { _, _ in
            position = Self.cameraPosition(for: course)
        }
    }

    // MARK: - Overlays

    @MapContentBuilder
    private var courseOverlays: some MapContent {
        // Course boundary
        if !course.boundaryCoords.isEmpty {
            MapPolygon(coordinates: course.boundaryCoords)
                .foregroundStyle(.clear)
                .stroke(.white.opacity(0.6), lineWidth: 2)
        }

        // Polygon features — fairways, greens, bunkers, tees, hazards
        ForEach(course.features.filter { !$0.featureType.isPolyline }) { feature in
            let coords = feature.coordinates
            if coords.count >= 3 {
                MapPolygon(coordinates: coords)
                    .foregroundStyle(feature.featureType.fillColor)
                    .stroke(feature.featureType.strokeColor, lineWidth: 1)
            }
        }

        // Driving range labels — annotation at centroid of each driving range polygon
        ForEach(course.features.filter { $0.featureType == .drivingRange }) { feature in
            let coords = feature.coordinates
            if !coords.isEmpty {
                let centroid = CLLocationCoordinate2D(
                    latitude:  coords.map(\.latitude).reduce(0, +)  / Double(coords.count),
                    longitude: coords.map(\.longitude).reduce(0, +) / Double(coords.count)
                )
                Annotation("", coordinate: centroid, anchor: .center) {
                    Text("Driving Range")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(Color(red: 0.1, green: 0.4, blue: 0.8).opacity(0.85), in: Capsule())
                }
            }
        }

        // Polyline features — cart paths (gold/yellow, easy to distinguish from fairways)
        ForEach(course.features.filter { $0.featureType.isPolyline }) { feature in
            let coords = feature.coordinates
            if coords.count >= 2 {
                MapPolyline(coordinates: coords)
                    .stroke(
                        Color(red: 1.0, green: 0.85, blue: 0.2).opacity(0.85),
                        style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
                    )
            }
        }
    }

    @MapContentBuilder
    private var clubhouseAnnotation: some MapContent {
        if let coord = course.clubhouseCoordinate {
            Annotation("", coordinate: coord, anchor: .bottom) {
                VStack(spacing: 2) {
                    Image(systemName: "building.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.brown, in: Circle())
                        .shadow(radius: 2)
                    Text("Clubhouse")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(.brown.opacity(0.8), in: Capsule())
                }
            }
        }
    }

    @MapContentBuilder
    private var holeOverlays: some MapContent {
        ForEach(course.sortedHoles) { hole in
            // Full hole centerline following the OSM way geometry (doglegs included)
            MapPolyline(coordinates: hole.wayCoordinates)
                .stroke(.white.opacity(0.9),
                        style: StrokeStyle(lineWidth: 2, dash: [8, 5]))

            // Hole number annotation at the tee box
            Annotation(
                "",
                coordinate: hole.teeCoordinate,
                anchor: .center
            ) {
                holeLabel(hole: hole)
            }
        }
    }

    // MARK: - Hole label

    private func holeLabel(hole: GolfHole) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(.white)
                    .frame(width: 22, height: 22)
                    .shadow(radius: 2)
                Text("\(hole.ref)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black)
            }
            if let par = hole.par {
                Text("P\(par)")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 3)
                    .background(.black.opacity(0.6), in: Capsule())
            }
        }
    }

    // MARK: - Camera

    private static func cameraPosition(for course: GolfCourse) -> MapCameraPosition {
        guard !course.boundaryCoords.isEmpty else {
            return .camera(MapCamera(
                centerCoordinate: course.center,
                distance: 1500,
                heading: 0,
                pitch: 0
            ))
        }

        let lats = course.boundaryLats
        let lons = course.boundaryLons
        let minLat = lats.min()!; let maxLat = lats.max()!
        let minLon = lons.min()!; let maxLon = lons.max()!

        let center = CLLocationCoordinate2D(
            latitude:  (minLat + maxLat) / 2,
            longitude: (minLon + maxLon) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta:  (maxLat - minLat) * 1.3,
            longitudeDelta: (maxLon - minLon) * 1.3
        )
        return .region(MKCoordinateRegion(center: center, span: span))
    }
}

// MARK: - Feature styling

private extension CourseFeature.FeatureType {

    var fillColor: Color {
        switch self {
        case .green:                return Color(red: 0.0, green: 0.7, blue: 0.1).opacity(0.55)
        case .fairway:              return Color(red: 0.1, green: 0.6, blue: 0.1).opacity(0.30)
        case .bunker:               return Color(red: 0.9, green: 0.8, blue: 0.5).opacity(0.65)
        case .tee:                  return Color(red: 0.1, green: 0.5, blue: 0.1).opacity(0.40)
        case .waterHazard,
             .lateralWaterHazard:   return Color(red: 0.2, green: 0.5, blue: 0.9).opacity(0.50)
        case .drivingRange:         return Color(red: 0.1, green: 0.4, blue: 0.8).opacity(0.25)
        case .cartpath, .unknown:   return .clear
        }
    }

    var strokeColor: Color {
        switch self {
        case .green:                return Color(red: 0.0, green: 0.6, blue: 0.1).opacity(0.8)
        case .fairway:              return Color(red: 0.1, green: 0.5, blue: 0.1).opacity(0.5)
        case .bunker:               return Color(red: 0.7, green: 0.6, blue: 0.3).opacity(0.8)
        case .tee:                  return Color(red: 0.0, green: 0.4, blue: 0.0).opacity(0.7)
        case .waterHazard,
             .lateralWaterHazard:   return Color(red: 0.1, green: 0.3, blue: 0.8).opacity(0.8)
        case .drivingRange:         return Color(red: 0.1, green: 0.4, blue: 0.8).opacity(0.6)
        case .cartpath, .unknown:   return .clear
        }
    }
}
