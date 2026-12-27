//
//  FlightMapView.swift
//  Contrail
//
//  Apple Maps (native MKMapView) with geodesic routes, markers for airports,
//  a plane at the live (or estimated) position and the weather tile layer.
//  MapKit draws the weather tiles itself, so they move with the map exactly.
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
    var onWeather: (() -> Void)? = nil

    @AppStorage("mapSatellite") private var satellite = true
    @AppStorage(WeatherLayer.storageKey) private var weatherLayer: WeatherLayer = .none

    var body: some View {
        ContrailMap(flights: flights, interactive: interactive, showsPlanes: showsPlanes, airport: airport,
                    satellite: satellite, weatherLayer: weatherLayer, onCenterChange: onCenterChange)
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
    }
}

// MARK: - Native map

private final class EndpointAnnotation: MKPointAnnotation {
    var symbol = "airplane"
}

private final class PlaneAnnotation: MKPointAnnotation {
    var key = ""
    var track: Double = 0
    var tint: Color = .accentColor
}

private final class PlaneAnnotationView: MKAnnotationView {
    private var host: UIHostingController<PlaneMarker>?

    func show(heading: Double, tint: Color) {
        let marker = PlaneMarker(heading: heading, tint: tint)
        if let host {
            host.rootView = marker
        } else {
            let host = UIHostingController(rootView: marker)
            host.view.backgroundColor = .clear
            host.view.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
            host.view.isUserInteractionEnabled = false
            addSubview(host.view)
            self.host = host
            frame = host.view.frame
        }
    }
}

private struct ContrailMap: UIViewRepresentable {
    let flights: [TrackedFlight]
    let interactive: Bool
    let showsPlanes: Bool
    let airport: AirportInfo?
    let satellite: Bool
    let weatherLayer: WeatherLayer
    let onCenterChange: ((CLLocationCoordinate2D) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsCompass = interactive
        map.isScrollEnabled = interactive
        map.isZoomEnabled = interactive
        map.isRotateEnabled = interactive
        map.isPitchEnabled = interactive
        map.pointOfInterestFilter = .excludingAll
        map.cameraZoomRange = MKMapView.CameraZoomRange(maxCenterCoordinateDistance: 40_000_000)
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: "endpoint")
        map.register(PlaneAnnotationView.self, forAnnotationViewWithReuseIdentifier: "plane")
        context.coordinator.map = map
        context.coordinator.start()
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if c.satellite != satellite {
            c.satellite = satellite
            // Realistic elevation makes Apple Maps render a 3D globe when zoomed out.
            map.preferredConfiguration = satellite
                ? MKHybridMapConfiguration(elevationStyle: .realistic)
                : MKStandardMapConfiguration(elevationStyle: .realistic)
            map.pointOfInterestFilter = .excludingAll
        }
        c.syncContent()
        c.syncWeather()
        c.syncPlanes()

        let fitKey = (airport?.code ?? "") + "|" + flights.map(\.key).joined(separator: ",")
        if c.fitKey != fitKey {
            let first = c.fitKey == nil
            c.fitKey = fitKey
            map.setCamera(fitCamera(), animated: !first)
        }
    }

    static func dismantleUIView(_ map: MKMapView, coordinator: Coordinator) {
        coordinator.stop()
    }

    /// Frames the routes on the globe: centered on their middle, far enough away
    /// that long-haul routes show the Earth's curvature.
    private func fitCamera() -> MKMapCamera {
        // An open airport wins: look down at it, nudged up above the sheet.
        if let c = airport?.coordinate {
            return MKMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: c.latitude - 0.045, longitude: c.longitude),
                               fromDistance: 24_000, pitch: 0, heading: 0)
        }
        let points = flights.flatMap { f -> [CLLocationCoordinate2D] in
            let s = f.snapshot
            guard let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate else { return [] }
            return GeoMath.greatCircle(a, b, segments: 16)
        }
        guard let center = GeoMath.centroid(points) else {
            return MKMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: 20, longitude: -30),
                               fromDistance: 25_000_000, pitch: 0, heading: 0)
        }
        let spanKm = points.map { GeoMath.distanceKm(center, $0) }.max() ?? 0
        // Roughly 3.5× the farthest point keeps everything in view above the sheet.
        let distance = min(28_000_000, max(1_500_000, spanKm * 1000 * 3.5))
        // Nudge the view south so the route sits above the sheet.
        let shifted = CLLocationCoordinate2D(latitude: max(-80, center.latitude - spanKm / 111 * 0.45),
                                             longitude: center.longitude)
        return MKMapCamera(lookingAtCenter: shifted, fromDistance: distance, pitch: 0, heading: 0)
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: ContrailMap?
        weak var map: MKMapView?
        var satellite: Bool?
        var fitKey: String?
        private var contentKey: String?
        private var weather: WeatherTileOverlay?
        private var planes: [String: PlaneAnnotation] = [:]
        private var timer: Timer?
        private let tracker = LiveTracker.shared

        func start() {
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        }

        func stop() { timer?.invalidate() }

        private var ticks = 0
        private func tick() {
            syncPlanes()
            ticks += 1
            // Every minute: pick up a newer radar frame.
            if ticks % 30 == 0, let layer = parent?.weatherLayer, layer != .none {
                Task {
                    if layer == .euRadar { await WeatherTiles.shared.refreshRainViewer() }
                    syncWeather()
                }
            }
        }

        /// Routes and airport markers; rebuilt only when they change.
        func syncContent() {
            guard let map, let parent else { return }
            let key = (parent.airport?.code ?? "") + "|" + parent.flights.map {
                "\($0.key):\($0.snapshot.status.isFinal)"
            }.joined(separator: ",")
            guard key != contentKey else { return }
            contentKey = key

            map.removeOverlays(map.overlays.filter { !($0 is WeatherTileOverlay) })
            map.removeAnnotations(map.annotations.filter { $0 is EndpointAnnotation })

            var marks: [EndpointAnnotation] = []
            func mark(_ code: String, _ symbol: String, _ c: CLLocationCoordinate2D) {
                let a = EndpointAnnotation()
                a.title = code
                a.symbol = symbol
                a.coordinate = c
                marks.append(a)
            }
            if let airport = parent.airport, let c = airport.coordinate {
                mark(airport.code, "airplane", c)
            }
            for flight in parent.flights {
                let s = flight.snapshot
                guard let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate else { continue }
                var coords = [a, b]
                let line = MKGeodesicPolyline(coordinates: &coords, count: 2)
                line.title = s.status.isFinal ? "solid" : "dashed"
                map.addOverlay(line, level: .aboveLabels)
                mark(s.departure.airport.code, "airplane.departure", a)
                mark(s.arrival.airport.code, "airplane.arrival", b)
            }
            map.addAnnotations(marks)
        }

        /// The weather layer: replaced when the layer or its radar frame changes.
        func syncWeather() {
            guard let map, let layer = parent?.weatherLayer else { return }
            let stamp = WeatherTiles.shared.stamp(layer)
            if let weather, weather.layer == layer, weather.stamp == stamp { return }
            let old = weather
            weather = nil
            if layer != .none {
                let overlay = WeatherTileOverlay(layer: layer, stamp: stamp)
                map.insertOverlay(overlay, at: 0, level: .aboveRoads)
                weather = overlay
            }
            guard let old else { return }
            if old.layer == layer {
                // Same layer, newer frame: keep the old one until the new one has drawn.
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak map] in map?.removeOverlay(old) }
            } else {
                map.removeOverlay(old)
            }
        }

        /// Plane positions and headings.
        func syncPlanes() {
            guard let map, let parent else { return }
            let now = Date.now
            var seen: Set<String> = []
            if parent.showsPlanes {
                for flight in parent.flights {
                    let s = flight.snapshot
                    guard !s.status.isFinal, s.departure.airport.coordinate != nil, s.arrival.airport.coordinate != nil,
                          let plane = tracker.position(for: flight.key, now: now) ?? s.estimatedPosition(at: now) else { continue }
                    seen.insert(flight.key)
                    let annotation = planes[flight.key] ?? {
                        let a = PlaneAnnotation()
                        a.key = flight.key
                        planes[flight.key] = a
                        return a
                    }()
                    annotation.track = plane.heading
                    annotation.tint = Tone.status(s).color
                    if annotation.coordinate.latitude != plane.coordinate.latitude
                        || annotation.coordinate.longitude != plane.coordinate.longitude {
                        UIView.animate(withDuration: 0.6) { annotation.coordinate = plane.coordinate }
                    }
                    if !map.annotations.contains(where: { $0 === annotation }) { map.addAnnotation(annotation) }
                }
            }
            for (key, a) in planes where !seen.contains(key) {
                map.removeAnnotation(a)
                planes[key] = nil
            }
            refreshHeadings()
        }

        /// The plane's true track as an on-screen angle: projects a point a few km
        /// ahead, so map rotation, pitch and the globe's curvature are all accounted for.
        private func refreshHeadings() {
            guard let map else { return }
            for a in planes.values {
                guard let view = map.view(for: a) as? PlaneAnnotationView else { continue }
                view.show(heading: screenHeading(a, in: map), tint: a.tint)
            }
        }

        private func screenHeading(_ a: PlaneAnnotation, in map: MKMapView) -> Double {
            let ahead = GeoMath.destination(from: a.coordinate, bearing: a.track, meters: 20_000)
            let p = map.convert(a.coordinate, toPointTo: map), q = map.convert(ahead, toPointTo: map)
            guard p.x.isFinite, q.x.isFinite, hypot(q.x - p.x, q.y - p.y) > 0.5 else { return a.track - map.camera.heading }
            // atan2 measured from screen "up", clockwise.
            return atan2(q.x - p.x, -(q.y - p.y)) * 180 / .pi
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tiles = overlay as? WeatherTileOverlay {
                let r = MKTileOverlayRenderer(tileOverlay: tiles)
                r.alpha = 0.72
                return r
            }
            if let line = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: line)
                r.strokeColor = UIColor(Color.accentColor).withAlphaComponent(0.9)
                r.lineWidth = 3
                r.lineCap = .round
                if line.title == "dashed" { r.lineDashPattern = [7, 6] }
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let plane = annotation as? PlaneAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "plane", for: plane) as! PlaneAnnotationView
                view.canShowCallout = false
                view.displayPriority = .required
                view.show(heading: screenHeading(plane, in: mapView), tint: plane.tint)
                return view
            }
            if let end = annotation as? EndpointAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "endpoint", for: end) as! MKMarkerAnnotationView
                view.markerTintColor = UIColor(Color.accentColor)
                view.glyphImage = UIImage(systemName: end.symbol)
                view.canShowCallout = false
                view.displayPriority = .required
                return view
            }
            return nil
        }

        // Keep the nose pointing the right way while the camera moves.
        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            refreshHeadings()
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            refreshHeadings()
            let center = mapView.centerCoordinate
            DispatchQueue.main.async { [weak self] in self?.parent?.onCenterChange?(center) }
        }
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
