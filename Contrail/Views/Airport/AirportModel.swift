//
//  AirportModel.swift
//  Contrail
//
//  Loads and keeps an airport's boards (per local day) and its METAR.
//

import Foundation
import Observation

@MainActor @Observable
final class AirportModel {
    let airport: AirportInfo
    /// Boards keyed by day offset from today (-1 yesterday, 0 today, 1 tomorrow...).
    private(set) var days: [Int: AirportDay] = [:]
    private(set) var loading: Set<Int> = []
    private(set) var error: String?
    private(set) var metar: Metar?
    private(set) var metarLoaded = false
    private(set) var weekLoading = false

    init(airport: AirportInfo) { self.airport = airport }

    var tz: TimeZone { airport.timeZone }

    func date(_ offset: Int) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        return cal.date(byAdding: .day, value: offset, to: .now) ?? .now
    }

    func ensure(_ offset: Int, force: Bool = false) async {
        guard force || days[offset] == nil, !loading.contains(offset) else { return }
        loading.insert(offset)
        defer { loading.remove(offset) }
        do {
            if let day = try await FlightInsights.shared.board(airport, day: date(offset)) { days[offset] = day }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func loadMetar() async {
        guard let icao = airport.icao else { metarLoaded = true; return }
        metar = try? await FlightInsights.shared.metar(icao: icao)
        metarLoaded = true
    }

    /// Departures for today and the six days after (14 calls the first time).
    func loadWeek() async {
        guard !weekLoading else { return }
        weekLoading = true
        defer { weekLoading = false }
        for i in 0..<7 where days[i] == nil {
            await ensure(i)
            if error != nil { break }
        }
    }

    var week: [BoardFlight]? {
        let all = (0..<7).compactMap { days[$0] }
        return all.count == 7 ? all.flatMap(\.departures) : nil
    }

    var noData: Bool { days.isEmpty && loading.isEmpty }

    /// The user's own flights at this airport on a day, for the "My Flight" tags.
    func isMine(_ f: BoardFlight, tracked: [TrackedFlight]) -> Bool {
        let n = FlightNumber.normalize(f.number)
        return tracked.contains { t in
            t.flightNumber == n && abs((f.isDeparture ? t.snapshot.departure.scheduled : t.snapshot.arrival.scheduled)?
                .timeIntervalSince(f.scheduled) ?? .infinity) < 3 * 3600
        }
    }

    /// Short summary to share.
    func shareText(now: Date = .now) -> String {
        var lines = ["\(airport.code) · \(airport.name)"]
        if let today = days[0] {
            let dep = AirportStats.performance(AirportStats.recent(today.departures, now: now))
            let arr = AirportStats.performance(AirportStats.recent(today.arrivals, now: now))
            if dep.total > 0 { lines.append("Departures: \(dep.percent(dep.onTime)) on time, \(dep.percent(dep.delayed)) delayed 15m+") }
            if arr.total > 0 { lines.append("Arrivals: \(arr.percent(arr.onTime)) on time, \(arr.percent(arr.delayed)) delayed 15m+") }
        }
        if let m = metar {
            lines.append("Weather: \(m.temperatureC.map { "\(Int($0.rounded()))°C " } ?? "")\(m.condition), \(m.rules.code)")
        }
        lines.append("Shared from Contrail")
        return lines.joined(separator: "\n")
    }
}
