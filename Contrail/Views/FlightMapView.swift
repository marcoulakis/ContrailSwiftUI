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

    @State private var camera: MapCameraPosition = .automatic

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
            .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .mapControls {
                if interactive {
                    MapCompass()
                    MapPitchToggle()
                }
            }
        }
        .onAppear(perform: fit)
        .onChange(of: flights.map(\.key)) { withAnimation { fit() } }
    }

    private func fit() {
        let routes = flights.compactMap { f -> [CLLocationCoordinate2D]? in
            let s = f.snapshot
            guard let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate else { return nil }
            return GeoMath.greatCircle(a, b, segments: 16)
        }
        // Routes across the antimeridian break a flat bounding box; let MapKit frame those.
        let crossesDateLine = routes.contains { r in zip(r, r.dropFirst()).contains { abs($0.longitude - $1.longitude) > 180 } }
        guard !crossesDateLine, let rect = GeoMath.boundingRect(routes.flatMap { $0 }, paddingFraction: 0.25),
              rect.width < MKMapRect.world.width * 0.6 else {
            camera = .automatic
            return
        }
        camera = .rect(rect)
    }
}

struct PlaneMarker: View {
    let heading: Double
    var tint: Color = .accentColor

    var body: some View {
        Image(systemName: "airplane")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            // SF "airplane" points east; rotate so 0° = north.
            .rotationEffect(.degrees(heading - 90))
            .frame(width: 34, height: 34)
            .background(.background, in: Circle())
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
    }
}
