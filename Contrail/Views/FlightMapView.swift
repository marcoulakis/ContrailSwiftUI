//
//  FlightMapView.swift
//  Contrail
//

import SwiftUI
import MapKit

struct FlightMapView: View {
    let flights: [TrackedFlight]
    let focused: TrackedFlight?

    @State private var camera: MapCameraPosition = .automatic
    @State private var mapStyle: MapStyleChoice = .flat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            Map(position: $camera) {
                ForEach(flights, id: \.key) { flight in
                    let s = flight.snapshot
                    if let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate {
                        MapPolyline(coordinates: [a, b], contourStyle: .geodesic)
                            .stroke(Theme.routeHalo, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        MapPolyline(coordinates: [a, b], contourStyle: .geodesic)
                            .stroke(Theme.route, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: s.status.isFinal ? [] : [6, 5]))

                        Annotation(s.departure.airport.code, coordinate: a, anchor: .center) {
                            AirportPin(airport: s.departure.airport)
                        }
                        .annotationTitles(.hidden)
                        Annotation(s.arrival.airport.code, coordinate: b, anchor: .center) {
                            AirportPin(airport: s.arrival.airport)
                        }
                        .annotationTitles(.hidden)

                        if let plane = s.estimatedPosition(at: context.date) {
                            Annotation(s.number, coordinate: plane.coordinate, anchor: .center) {
                                PlaneMarker(heading: plane.heading, color: Theme.status(s))
                            }
                            .annotationTitles(.hidden)
                        }
                    }
                }
            }
            .mapStyle(mapStyle.style)
            .mapControls { MapCompass() }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                mapStyle = mapStyle.next
            } label: {
                Image(systemName: mapStyle.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(CT.Palette.textPrimary)
                .background(CT.Palette.surface, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
            .padding(.top, 60)
            .accessibilityLabel("Change map style")
        }
        .onAppear(perform: fit)
        .onChange(of: focused?.key) { withAnimation(.easeInOut(duration: 0.6)) { fit() } }
        .onChange(of: flights.map(\.key)) { withAnimation { fit() } }
    }

    private func fit() {
        let routes = flights.compactMap { f -> [CLLocationCoordinate2D]? in
            let s = f.snapshot
            guard let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate else { return nil }
            return GeoMath.greatCircle(a, b, segments: 16)
        }
        // Long-haul routes that cross the antimeridian make a flat bounding box span the
        // whole world. In that case let MapKit frame the overlays itself.
        let crossesDateLine = routes.contains { r in zip(r, r.dropFirst()).contains { abs($0.longitude - $1.longitude) > 180 } }
        guard !crossesDateLine, let rect = GeoMath.boundingRect(routes.flatMap { $0 }),
              rect.width < MKMapRect.world.width * 0.6 else {
            camera = .automatic
            return
        }
        // The sheet covers the lower part of the map, so extend the region downward.
        camera = .rect(rect.union(rect.offsetBy(dx: 0, dy: rect.height * 0.6)))
    }
}

private enum MapStyleChoice {
    case standard, hybrid, flat
    var style: MapStyle {
        switch self {
        case .standard: .standard(elevation: .realistic, pointsOfInterest: .excludingAll)
        case .hybrid: .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll)
        case .flat: .standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll)
        }
    }
    var icon: String {
        switch self {
        case .standard: "map.fill"
        case .hybrid: "globe.americas.fill"
        case .flat: "square.3.layers.3d.down.right"
        }
    }
    var next: MapStyleChoice {
        switch self {
        case .standard: .hybrid
        case .hybrid: .flat
        case .flat: .standard
        }
    }
}

struct AirportPin: View {
    let airport: AirportInfo
    var body: some View {
        VStack(spacing: 3) {
            Text(airport.code)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(CT.Palette.textPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(CT.Palette.surface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            Circle()
                .fill(CT.Palette.brand)
                .frame(width: 9, height: 9)
                .overlay(Circle().stroke(.white, lineWidth: 2))
        }
        .offset(y: -10)
    }
}

struct PlaneMarker: View {
    let heading: Double
    var color: Color = Theme.route
    var body: some View {
        Image(systemName: "airplane")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.white)
            // SF "airplane" points east; rotate so 0° = north.
            .rotationEffect(.degrees(heading - 90))
            .padding(8)
            .background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
    }
}
