//
//  WorldMapView.swift
//  Contrail
//
//  Flat world map (Miller projection) with the flown routes and airports.
//  Land outlines: Natural Earth 1:110m (public domain), bundled.
//

import SwiftUI
import CoreLocation

enum WorldLand {
    /// Rings of lon/lat pairs.
    static let rings: [[Double]] = {
        guard let url = Bundle.main.url(forResource: "world-land", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rings = try? JSONDecoder().decode([[Double]].self, from: data) else { return [] }
        return rings
    }()

    static let north = 84.0, south = -58.0

    private static func miller(_ lat: Double) -> Double {
        let r = lat * .pi / 180
        return 1.25 * log(tan(.pi / 4 + 0.4 * r))
    }

    /// Width / height of the projected map.
    static let aspect: Double = 2 * .pi / (miller(north) - miller(south))

    static func project(lon: Double, lat: Double, in size: CGSize) -> CGPoint {
        let x = (lon + 180) / 360 * size.width
        let top = miller(north), bottom = miller(south)
        let y = (top - miller(max(south, min(north, lat)))) / (top - bottom) * size.height
        return CGPoint(x: x, y: y)
    }
}

struct WorldMapView: View {
    let flights: [FlightSnapshot]
    var land: Color = PassportPalette.land
    var route: Color = .white.opacity(0.85)
    var dot: Color = PassportPalette.gold

    var body: some View {
        Canvas { ctx, size in
            var shape = Path()
            for ring in WorldLand.rings where ring.count >= 8 {
                var first = true
                for i in stride(from: 0, to: ring.count - 1, by: 2) {
                    let p = WorldLand.project(lon: ring[i], lat: ring[i + 1], in: size)
                    if first { shape.move(to: p); first = false } else { shape.addLine(to: p) }
                }
                shape.closeSubpath()
            }
            ctx.fill(shape, with: .color(land))

            var lines = Path()
            var airports: [String: CGPoint] = [:]
            for s in flights {
                guard let a = s.departure.airport.coordinate, let b = s.arrival.airport.coordinate else { continue }
                var last: CGPoint?
                for c in GeoMath.greatCircle(a, b, segments: 48) {
                    let p = WorldLand.project(lon: c.longitude, lat: c.latitude, in: size)
                    // Break the line where it crosses the date line.
                    if let l = last, abs(l.x - p.x) < size.width / 2 { lines.addLine(to: p) } else { lines.move(to: p) }
                    last = p
                }
                airports[s.departure.airport.code] = WorldLand.project(lon: a.longitude, lat: a.latitude, in: size)
                airports[s.arrival.airport.code] = WorldLand.project(lon: b.longitude, lat: b.latitude, in: size)
            }
            ctx.stroke(lines, with: .color(route), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            let r: CGFloat = max(3, size.width / 170)
            for p in airports.values {
                let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
                ctx.fill(Path(ellipseIn: rect), with: .color(dot))
                ctx.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1)
            }
        }
        .aspectRatio(WorldLand.aspect, contentMode: .fit)
        .accessibilityLabel("World map of your flights")
    }
}
