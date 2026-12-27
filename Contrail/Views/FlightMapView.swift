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
    /// When set, the map flies to this airport and marks it.
    var airport: AirportInfo? = nil
    var onCenterChange: ((CLLocationCoordinate2D) -> Void)? = nil
    var onTower: (() -> Void)? = nil

    @State private var camera: MapCameraPosition = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 20, longitude: -30), distance: 25_000_000))
    @AppStorage("mapSatellite") private var satellite = true
    @State private var cameraTick = 0
    @State private var visibleRegion: MKCoordinateRegion?
    @AppStorage(WeatherLayer.storageKey) private var weatherLayer: WeatherLayer = .none
    var onWeather: (() -> Void)? = nil
    private let tracker = LiveTracker.shared

    /// The plane's true track as an on-screen angle: projects a point a few km
    /// ahead, so map rotation, pitch and the globe's curvature are all accounted for.
    private func screenHeading(_ coordinate: CLLocationCoordinate2D, _ track: Double, proxy: MapProxy) -> Double {
        _ = cameraTick
        let ahead = GeoMath.destination(from: coordinate, bearing: track, meters: 20_000)
        guard let a = proxy.convert(coordinate, to: .local), let b = proxy.convert(ahead, to: .local),
              hypot(b.x - a.x, b.y - a.y) > 0.5 else { return track }
        // atan2 measured from screen "up", clockwise.
        return atan2(b.x - a.x, -(b.y - a.y)) * 180 / .pi
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { context in
          MapReader { proxy in
            Map(position: $camera, interactionModes: interactive ? .all : []) {
                if let airport, let c = airport.coordinate {
                    Marker(airport.code, systemImage: "airplane", coordinate: c).tint(Color.accentColor)
                }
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

                        if showsPlanes, !s.status.isFinal,
                           let plane = tracker.position(for: flight.key, now: context.date) ?? s.estimatedPosition(at: context.date) {
                            Annotation(s.number, coordinate: plane.coordinate, anchor: .center) {
                                PlaneMarker(heading: screenHeading(plane.coordinate, plane.heading, proxy: proxy),
                                            tint: Tone.status(s).color)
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
                }
            }
            // Redraw while the camera moves so the nose keeps pointing the right way.
            .onMapCameraChange(frequency: .continuous) { ctx in
                cameraTick &+= 1
                if weatherLayer != .none { visibleRegion = ctx.region }
            }
            .onMapCameraChange(frequency: .onEnd) { ctx in
                visibleRegion = ctx.region
                onCenterChange?(ctx.region.center)
            }
            .overlay {
                if weatherLayer != .none, let visibleRegion {
                    WeatherOverlay(layer: weatherLayer, region: visibleRegion, proxy: proxy, tick: cameraTick)
                        .ignoresSafeArea()
                }
            }
            // The overlay places its tiles in the map's own coordinates.
            .coordinateSpace(.named(WeatherOverlay.space))
          }
        }
        .overlay(alignment: .topTrailing) {
            if interactive {
                VStack(spacing: 2) {
                    Button {
                        withAnimation { satellite.toggle() }
                    } label: {
                        Image(systemName: satellite ? "map" : "globe.americas.fill")
                            .font(.system(size: 17, weight: .medium))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(satellite ? "Show standard map" : "Show satellite globe")
                    if let onWeather {
                        Button(action: onWeather) {
                            Image(systemName: weatherLayer == .none ? "cloud" : "cloud.fill")
                                .font(.system(size: 17, weight: .medium))
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Weather layers")
                    }
                    if let onTower {
                        Button(action: onTower) {
                            ControlTowerIcon(size: 21)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Airports")
                    }
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
                .glassCapsule()
                .padding(.trailing, 12)
                .padding(.top, 110)
            }
        }
        .onAppear(perform: fit)
        .onChange(of: flights.map(\.key)) { withAnimation { fit() } }
        .onChange(of: airport?.code) { withAnimation(.easeInOut(duration: 1.2)) { fit() } }
    }

    /// Frames the routes on the globe: centered on their middle, far enough away
    /// that long-haul routes show the Earth's curvature.
    private func fit() {
        // An open airport wins: look down at it, nudged up above the sheet.
        if let c = airport?.coordinate {
            camera = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: c.latitude - 0.045, longitude: c.longitude),
                                       distance: 24_000, heading: 0, pitch: 0))
            return
        }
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
