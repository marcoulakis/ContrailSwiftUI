//
//  GeoMath.swift
//  Contrail
//

import Foundation
import CoreLocation
import MapKit

enum GeoMath {
    static let earthRadiusKm = 6371.0088

    static func distanceKm(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let φ1 = a.latitude.radians, φ2 = b.latitude.radians
        let Δφ = (b.latitude - a.latitude).radians
        let Δλ = (b.longitude - a.longitude).radians
        let h = sin(Δφ / 2) * sin(Δφ / 2) + cos(φ1) * cos(φ2) * sin(Δλ / 2) * sin(Δλ / 2)
        return 2 * earthRadiusKm * asin(min(1, sqrt(h)))
    }

    /// Initial bearing from a to b in degrees (0 = north, clockwise).
    static func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let φ1 = a.latitude.radians, φ2 = b.latitude.radians
        let Δλ = (b.longitude - a.longitude).radians
        let y = sin(Δλ) * cos(φ2)
        let x = cos(φ1) * sin(φ2) - sin(φ1) * cos(φ2) * cos(Δλ)
        return (atan2(y, x).degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Point at `fraction` (0...1) along the great circle from a to b.
    /// Point reached going `meters` from `start` on `bearing` (degrees from north).
    static func destination(from start: CLLocationCoordinate2D, bearing: Double, meters: Double) -> CLLocationCoordinate2D {
        let r = 6_371_000.0, d = meters / r, θ = bearing * .pi / 180
        let φ1 = start.latitude * .pi / 180, λ1 = start.longitude * .pi / 180
        let φ2 = asin(sin(φ1) * cos(d) + cos(φ1) * sin(d) * cos(θ))
        let λ2 = λ1 + atan2(sin(θ) * sin(d) * cos(φ1), cos(d) - sin(φ1) * sin(φ2))
        return CLLocationCoordinate2D(latitude: φ2 * 180 / .pi, longitude: (λ2 * 180 / .pi + 540).truncatingRemainder(dividingBy: 360) - 180)
    }

    static func interpolate(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D, fraction f: Double) -> CLLocationCoordinate2D {
        let φ1 = a.latitude.radians, λ1 = a.longitude.radians
        let φ2 = b.latitude.radians, λ2 = b.longitude.radians
        let δ = distanceKm(a, b) / earthRadiusKm
        guard δ > 1e-9 else { return a }
        let A = sin((1 - f) * δ) / sin(δ)
        let B = sin(f * δ) / sin(δ)
        let x = A * cos(φ1) * cos(λ1) + B * cos(φ2) * cos(λ2)
        let y = A * cos(φ1) * sin(λ1) + B * cos(φ2) * sin(λ2)
        let z = A * sin(φ1) + B * sin(φ2)
        return CLLocationCoordinate2D(latitude: atan2(z, sqrt(x * x + y * y)).degrees,
                                      longitude: atan2(y, x).degrees)
    }

    static func greatCircle(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D, segments: Int = 64) -> [CLLocationCoordinate2D] {
        (0...segments).map { interpolate(a, b, fraction: Double($0) / Double(segments)) }
    }

    /// Spherical mean of coordinates (works across the antimeridian).
    static func centroid(_ coords: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D? {
        guard !coords.isEmpty else { return nil }
        var x = 0.0, y = 0.0, z = 0.0
        for c in coords {
            let φ = c.latitude.radians, λ = c.longitude.radians
            x += cos(φ) * cos(λ); y += cos(φ) * sin(λ); z += sin(φ)
        }
        let n = Double(coords.count)
        x /= n; y /= n; z /= n
        guard x * x + y * y + z * z > 1e-12 else { return coords.first }
        return CLLocationCoordinate2D(latitude: atan2(z, sqrt(x * x + y * y)).degrees, longitude: atan2(y, x).degrees)
    }

    /// A map rect that comfortably contains every coordinate.
    static func boundingRect(_ coords: [CLLocationCoordinate2D], paddingFraction: Double = 0.35) -> MKMapRect? {
        guard !coords.isEmpty else { return nil }
        var rect = MKMapRect.null
        for c in coords {
            let p = MKMapPoint(c)
            rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0, height: 0))
        }
        let minSide = 200_000.0
        let w = max(rect.width, minSide), h = max(rect.height, minSide)
        return rect.insetBy(dx: -(w * paddingFraction) - (w - rect.width) / 2,
                            dy: -(h * paddingFraction) - (h - rect.height) / 2)
    }
}

extension Double {
    var radians: Double { self * .pi / 180 }
    var degrees: Double { self * 180 / .pi }
}
