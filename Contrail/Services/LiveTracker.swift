//
//  LiveTracker.swift
//  Contrail
//
//  Live position of flights in the air, from adsb.lol (free, no key;
//  data under the Open Database License). AeroDataBox keeps providing
//  schedules, gates, belts and predictions; this only follows the plane.
//
//  Between reports the plane is moved along its track at its ground speed,
//  so it glides on the map instead of jumping every few seconds.
//

import CoreLocation
import Foundation
import Observation

@MainActor @Observable
final class LiveTracker {
    static let shared = LiveTracker()

    struct Fix: Equatable {
        var position: LivePosition
        var receivedAt: Date
    }

    private(set) var fixes: [String: Fix] = [:]
    private var lastAttempt: [String: Date] = [:]
    private static let pollInterval: TimeInterval = 10

    /// Position and nose direction now: the live fix moved forward by speed and
    /// track, or nil when there's no recent fix (callers fall back to the estimate).
    func position(for key: String, now: Date = .now) -> (coordinate: CLLocationCoordinate2D, heading: Double)? {
        guard let fix = fixes[key] else { return nil }
        let p = fix.position
        let reported = p.reportedAt ?? fix.receivedAt
        let age = now.timeIntervalSince(reported)
        guard age < 10 * 60 else { return nil }
        guard let track = p.headingDegrees else { return (p.coordinate, 0) }
        // Dead reckoning for at most 2 minutes; past that, stay put.
        if let knots = p.groundSpeedKnots, knots > 50 {
            let meters = knots * 0.514444 * min(age, 120)
            return (GeoMath.destination(from: p.coordinate, bearing: track, meters: meters), track)
        }
        return (p.coordinate, track)
    }

    func latest(for key: String) -> LivePosition? { fixes[key]?.position }

    /// Polls every airborne flight (call this on a timer while the app is open).
    func poll(_ flights: [TrackedFlight], now: Date = .now) async {
        for flight in flights {
            let s = flight.snapshot
            guard s.livePhase(at: now).isAirborne || s.livePhase(at: now) == .departed else {
                fixes[flight.key] = nil
                continue
            }
            if let last = lastAttempt[flight.key], now.timeIntervalSince(last) < Self.pollInterval { continue }
            lastAttempt[flight.key] = now
            if let p = await Self.fetch(callsigns: Self.callsigns(for: s), registration: s.registration) {
                fixes[flight.key] = Fix(position: p, receivedAt: now)
            }
        }
    }

    /// "AEE701" from the provider's callsign, else airline ICAO + flight digits.
    static func callsigns(for s: FlightSnapshot) -> [String] {
        var out: [String] = []
        if let cs = s.callSign?.replacingOccurrences(of: " ", with: "").uppercased(), !cs.isEmpty { out.append(cs) }
        let digits = String(FlightNumber.display(s.number).drop(while: { !$0.isNumber }).prefix(while: \.isNumber))
        let trimmed = String(digits.drop(while: { $0 == "0" }))
        let icao = s.airline.icao ?? s.airline.iata.flatMap(Directory.airline(iata:))?.icao
        if let icao, !trimmed.isEmpty { out.append(icao + trimmed) }
        return Array(NSOrderedSet(array: out)) as? [String] ?? out
    }

    // MARK: adsb.lol

    private struct Response: Decodable {
        struct Aircraft: Decodable {
            var flight: String?
            var r: String?
            var lat: Double?
            var lon: Double?
            var track: Double?
            var true_heading: Double?
            var gs: Double?
            var alt_baro: AltBaro?
            var seen_pos: Double?
        }
        enum AltBaro: Decodable {
            case feet(Double), ground
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let v = try? c.decode(Double.self) { self = .feet(v) } else { self = .ground }
            }
            var feet: Double? { if case .feet(let v) = self { v } else { 0 } }
        }
        var ac: [Aircraft]?
        var now: Double?
    }

    private static func fetch(callsigns: [String], registration: String?) async -> LivePosition? {
        var urls = callsigns.compactMap { URL(string: "https://api.adsb.lol/v2/callsign/\($0)") }
        if let reg = registration?.replacingOccurrences(of: " ", with: "").uppercased(), !reg.isEmpty,
           let url = URL(string: "https://api.adsb.lol/v2/reg/\(reg)") { urls.append(url) }
        for url in urls {
            var request = URLRequest(url: url, timeoutInterval: 10)
            request.setValue("Contrail iOS", forHTTPHeaderField: "User-Agent")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let decoded = try? JSONDecoder().decode(Response.self, from: data) else { continue }
            let best = (decoded.ac ?? [])
                .filter { $0.lat != nil && $0.lon != nil }
                .min { ($0.seen_pos ?? 99) < ($1.seen_pos ?? 99) }
            guard let a = best, let lat = a.lat, let lon = a.lon else { continue }
            let serverNow = decoded.now.map { Date(timeIntervalSince1970: $0 / 1000) } ?? .now
            return LivePosition(latitude: lat, longitude: lon,
                                altitudeFeet: a.alt_baro?.feet,
                                groundSpeedKnots: a.gs,
                                headingDegrees: a.track ?? a.true_heading,
                                reportedAt: serverNow.addingTimeInterval(-(a.seen_pos ?? 0)))
        }
        return nil
    }
}
