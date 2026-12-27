//
//  FlightMapView.swift
//  Contrail
//
//  Apple Maps with geodesic routes, system markers for airports and a plane
//  annotation at the live (or estimated) position.
//

import SwiftUI
import MapKit

struct FlightMapView: View {
    let flights: [TrackedFlight]
    var interactive = true
    var showsPlanes = true

    @State private var camera: MapCameraPosition = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 20, longitude: -30), distance: 25_000_000))
    @AppStorage("mapSatellite") private var satellite = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            Map(position: $camera, interactionModes: interactive ? .all : []) {
                ForEach(flights, id: \.key) { flight in
                    let s = flight.snapshot
                    if let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate {
                        MapPolyline(coordinates: [a, b], contourStyle: .geodesic)
                            .stroke(Color.accentColor.opacity(0.9),
                                    style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: s.status.isFinal ? [] : [7, 6]))
                        Marker(s.departure.airport.code, systemImage: "airplane.departure", coordinate: a)
                            .tint(Color.accentColor)
                        Marker(s.arrival.airport.code, systemImage: "airplane.arrival", coordinate: b)
                            .tint(Color.accentColor)

                        if showsPlanes, !s.status.isFinal, let plane = s.estimatedPosition(at: context.date) {
                            Annotation(s.number, coordinate: plane.coordinate, anchor: .center) {
                                PlaneMarker(heading: plane.heading, tint: Tone.status(s).color)
                            }
                            .annotationTitles(.hidden)
                        }
                    }
                }
            }
            // Realistic elevation makes Apple Maps render a 3D globe when zoomed out.
            .mapStyle(satellite
                      ? .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
                      : .standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .mapControls {
                if interactive {
                    MapCompass()
                    MapPitchToggle()
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if interactive {
                Button {
                    withAnimation { satellite.toggle() }
                } label: {
                    Image(systemName: satellite ? "map" : "globe.americas.fill")
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 44, height: 44)
                        .glassCircle()
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .padding(.top, 110)
                .accessibilityLabel(satellite ? "Show standard map" : "Show satellite globe")
            }
        }
        .onAppear(perform: fit)
        .onChange(of: flights.map(\.key)) { withAnimation { fit() } }
    }

    /// Frames the routes on the globe: centered on their middle, far enough away
    /// that long-haul routes show the Earth's curvature.
    private func fit() {
        let points = flights.flatMap { f -> [CLLocationCoordinate2D] in
            let s = f.snapshot
            guard let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate else { return [] }
            return GeoMath.greatCircle(a, b, segments: 16)
        }
        guard let center = GeoMath.centroid(points) else {
            camera = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 20, longitude: -30), distance: 25_000_000))
            return
        }
        let spanKm = points.map { GeoMath.distanceKm(center, $0) }.max() ?? 0
        // Roughly 3.5× the farthest point keeps everything in view above the sheet.
        let distance = min(28_000_000, max(1_500_000, spanKm * 1000 * 3.5))
        // Nudge the view south so the route sits above the sheet.
        let shifted = CLLocationCoordinate2D(latitude: max(-80, center.latitude - spanKm / 111 * 0.45),
                                             longitude: center.longitude)
        camera = .camera(MapCamera(centerCoordinate: shifted, distance: distance, heading: 0, pitch: 0))
    }
}

struct PlaneMarker: View {
    let heading: Double
    var tint: Color = .accentColor

    var body: some View {
        ThemedPlane(size: 34, heading: heading)
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            // Small status dot so delays stay visible whatever the livery.
            .overlay(alignment: .bottomTrailing) {
                Circle().fill(tint).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(.white, lineWidth: 1.5))
            }
    }
}
