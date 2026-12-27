//
//  FlightRefresher.swift
//  Contrail
//
//  Decides when a tracked flight needs fresh data and applies updates.
//  The free AeroDataBox tier is small (a few hundred calls a month), so the
//  live provider refreshes sparingly; the simulator refreshes freely.
//

import Foundation
import SwiftData

@MainActor
enum FlightRefresher {
    /// How stale a flight may get before an automatic refresh, or nil to skip.
    static func refreshInterval(for flight: TrackedFlight, providerIsLive: Bool, now: Date = .now) -> TimeInterval? {
        if flight.isPast(now: now) { return nil }
        let dep = flight.snapshot.departure.best ?? flight.departureDate
        let arr = flight.arrivalDate
        let untilDeparture = dep.timeIntervalSince(now)
        let active = untilDeparture < 3 * 3600 && now < arr.addingTimeInterval(3600)

        if !providerIsLive { return active ? 30 : 15 * 60 }
        // Around takeoff and landing things change fast: gates, pushback, wheels up.
        let arrivalSoon = abs(arr.timeIntervalSince(now)) < 45 * 60
        if abs(untilDeparture) < 45 * 60 || arrivalSoon { return 2 * 60 }
        if active { return 5 * 60 }                 // the rest of the flight
        if untilDeparture < 24 * 3600 { return 60 * 60 }
        return 12 * 3600                            // far-out flights: twice a day
    }

    static func needsRefresh(_ flight: TrackedFlight, providerIsLive: Bool, now: Date = .now) -> Bool {
        guard let interval = refreshInterval(for: flight, providerIsLive: providerIsLive, now: now) else { return false }
        // Imported or simulated flights get live data as soon as a live source is on.
        if providerIsLive && flight.liveRefreshedAt == nil { return true }
        guard let last = flight.lastRefreshed else { return true }
        return now.timeIntervalSince(last) >= interval
    }

    /// Fetches the latest data for `flight` and writes it back. Returns true on success.
    @discardableResult
    static func refresh(_ flight: TrackedFlight, using provider: FlightDataProvider) async -> Bool {
        // The simulator invents routes; never let it overwrite a real imported flight.
        if flight.isImported && provider is SimulatedFlightProvider { return false }
        let current = flight.snapshot
        let localDay = localDepartureDay(of: current, fallback: flight.departureDate)
        do {
            let results = try await provider.flights(number: flight.flightNumber, on: localDay)
            guard let match = bestMatch(for: current, in: results) else {
                flight.lastRefreshError = "No data returned for this flight."
                flight.lastRefreshed = .now
                return false
            }
            let updated = merged(match, keeping: current)
            // Only tell the user about changes in data we already trusted.
            if flight.liveRefreshedAt != nil || provider is SimulatedFlightProvider {
                let changes = FlightAlerts.changes(from: current, to: updated)
                flight.logUpdates(changes.map { FlightUpdate(date: .now, title: $0.title, detail: $0.body) })
                FlightAlerts.post(changes, flightKey: flight.key)
            }
            flight.snapshot = updated
            FlightAlerts.scheduleReminders(for: flight)
            flight.lastRefreshed = .now
            flight.lastRefreshError = nil
            if !(provider is SimulatedFlightProvider) { flight.liveRefreshedAt = .now }
            await LiveActivities.update(flight)
            return true
        } catch {
            flight.lastRefreshError = error.localizedDescription
            // Back off: count a failed attempt as a refresh so we don't hammer the API.
            flight.lastRefreshed = .now
            return false
        }
    }

    static func refreshAll(_ flights: [TrackedFlight], force: Bool = false) async {
        let provider = ProviderFactory.current()
        let live = !(provider is SimulatedFlightProvider)
        for flight in flights where force ? !flight.isPast() : needsRefresh(flight, providerIsLive: live) {
            await refresh(flight, using: provider)
        }
        await LiveActivities.sync(flights)
    }

    /// Providers sometimes drop fields they sent before (the plane, gates).
    /// Keep what we already knew when the new data is silent about it.
    nonisolated static func merged(_ new: FlightSnapshot, keeping old: FlightSnapshot) -> FlightSnapshot {
        var s = new
        let sameLeg = new.departure.airport.code == old.departure.airport.code
        guard sameLeg else { return s }
        if s.registration == nil { s.registration = old.registration }
        if s.aircraftModel == nil { s.aircraftModel = old.aircraftModel }
        if s.callSign == nil { s.callSign = old.callSign }
        if s.departure.terminal == nil { s.departure.terminal = old.departure.terminal }
        if s.departure.gate == nil { s.departure.gate = old.departure.gate }
        if s.arrival.terminal == nil { s.arrival.terminal = old.arrival.terminal }
        if s.arrival.gate == nil { s.arrival.gate = old.arrival.gate }
        if s.arrival.baggageBelt == nil { s.arrival.baggageBelt = old.arrival.baggageBelt }
        return s
    }

    /// The same leg among a provider's results: same departure airport, nearest schedule.
    nonisolated static func bestMatch(for current: FlightSnapshot, in results: [FlightSnapshot]) -> FlightSnapshot? {
        let origin = current.departure.airport.code
        // When we know where the flight leaves from, only accept that leg.
        let pool = origin.isEmpty || origin == "—" ? results : results.filter { $0.departure.airport.code == origin }
        guard let target = current.departure.scheduled ?? current.serviceDate else { return pool.first }
        return pool.min { a, b in
            abs((a.departure.scheduled ?? .distantFuture).timeIntervalSince(target)) <
            abs((b.departure.scheduled ?? .distantFuture).timeIntervalSince(target))
        }
    }

    /// The calendar date of departure in the origin's time zone, re-expressed in the
    /// user's calendar so providers that take a "local date" get the right day.
    nonisolated static func localDepartureDay(of snapshot: FlightSnapshot, fallback: Date) -> Date {
        guard let scheduled = snapshot.departure.scheduled else { return fallback }
        var originCal = Calendar(identifier: .gregorian)
        originCal.timeZone = snapshot.departure.airport.timeZone
        let c = originCal.dateComponents([.year, .month, .day], from: scheduled)
        return Calendar.current.date(from: DateComponents(year: c.year, month: c.month, day: c.day, hour: 12)) ?? fallback
    }
}
