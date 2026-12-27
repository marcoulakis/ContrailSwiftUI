//
//  FlightStats.swift
//  Contrail
//
//  Lifetime / per-year statistics for the Passport screen.
//

import Foundation

struct FlightStats: Equatable {
    struct Ranked: Equatable, Identifiable {
        var id: String { key }
        var key: String
        var label: String
        var count: Int
    }

    var flightCount = 0
    var canceledCount = 0
    var distanceKm: Double = 0
    var airborneSeconds: TimeInterval = 0
    var totalDelayMinutes = 0
    var onTimeCount = 0
    var airports: [Ranked] = []
    var airlines: [Ranked] = []
    var aircraft: [Ranked] = []
    var routes: [Ranked] = []
    var countries: Set<String> = []
    var longest: FlightSnapshot?
    var shortest: FlightSnapshot?

    var onTimeRate: Double? { flightCount == 0 ? nil : Double(onTimeCount) / Double(flightCount) }
    var averageDelayMinutes: Double? { flightCount == 0 ? nil : Double(totalDelayMinutes) / Double(flightCount) }
    /// Equatorial circumference: a fun yardstick.
    var timesAroundEarth: Double { distanceKm / 40_075 }

    /// `onTimeThreshold` follows the industry convention: arriving < 15 minutes late.
    init(snapshots: [FlightSnapshot], onTimeThreshold: Int = 15) {
        var airportCounts: [String: (String, Int)] = [:]
        var airlineCounts: [String: (String, Int)] = [:]
        var aircraftCounts: [String: Int] = [:]
        var routeCounts: [String: Int] = [:]

        for s in snapshots {
            if s.status == .canceled { canceledCount += 1; continue }
            flightCount += 1
            let km = s.resolvedDistanceKm ?? 0
            distanceKm += km
            if let d = s.blockDuration { airborneSeconds += d }

            let arrivalDelay = max(0, s.arrival.delayMinutes ?? 0)
            totalDelayMinutes += arrivalDelay
            if arrivalDelay < onTimeThreshold { onTimeCount += 1 }

            for ap in [s.departure.airport, s.arrival.airport] where !ap.code.isEmpty {
                airportCounts[ap.code, default: (ap.displayCity, 0)].1 += 1
                if let cc = ap.countryCode { countries.insert(cc) }
            }
            // Count by brand, so LATAM Brasil (JJ) and LATAM (LA) are one airline.
            let brand = s.airline.iata.flatMap(Directory.airline(iata:))
            let airlineKey = brand?.iata ?? s.airline.iata ?? s.airline.name
            if !airlineKey.isEmpty {
                let label = brand?.name ?? (s.airline.name.isEmpty ? airlineKey : s.airline.name)
                airlineCounts[airlineKey, default: (label, 0)].1 += 1
            }
            if let model = s.aircraftModel, !model.isEmpty { aircraftCounts[model, default: 0] += 1 }
            routeCounts["\(s.departure.airport.code) → \(s.arrival.airport.code)", default: 0] += 1

            if km > (longest?.resolvedDistanceKm ?? -1) { longest = s }
            if km > 0, km < (shortest?.resolvedDistanceKm ?? .infinity) { shortest = s }
        }

        func ranked(_ d: [String: (String, Int)]) -> [Ranked] {
            d.map { Ranked(key: $0.key, label: $0.value.0, count: $0.value.1) }
                .sorted { $0.count != $1.count ? $0.count > $1.count : $0.key < $1.key }
        }
        airports = ranked(airportCounts)
        airlines = ranked(airlineCounts)
        aircraft = ranked(aircraftCounts.mapValues { ("", $0) }).map { Ranked(key: $0.key, label: $0.key, count: $0.count) }
        routes = ranked(routeCounts.mapValues { ("", $0) }).map { Ranked(key: $0.key, label: $0.key, count: $0.count) }
    }

    static func years(in snapshots: [FlightSnapshot]) -> [Int] {
        Set(snapshots.compactMap { $0.departure.scheduled.map { Calendar.current.component(.year, from: $0) } })
            .sorted(by: >)
    }
}
