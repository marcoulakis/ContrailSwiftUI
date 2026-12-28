//
//  LiveActivities.swift
//  Contrail
//
//  Starts, updates and ends a Live Activity for flights happening soon.
//  Without a push server, updates happen whenever Contrail refreshes
//  (in the app or during background refresh); countdowns tick on their own.
//

import Foundation
import ActivityKit

@MainActor
enum LiveActivities {
    static let enabledKey = "alerts.liveActivity"
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    /// Updates the running Live Activity for one flight right after it refreshes.
    static func update(_ flight: TrackedFlight, now: Date = .now) async {
        guard let activity = Activity<FlightActivityAttributes>.activities.first(where: { $0.attributes.flightKey == flight.key }) else { return }
        let state = contentState(for: flight, now: now)
        guard activity.content.state != state else { return }
        await activity.update(ActivityContent(state: state, staleDate: now.addingTimeInterval(30 * 60)))
    }

    /// Brings Live Activities in line with the flights: start for flights in
    /// the window, update the running ones, end the finished ones.
    /// Ends every flight's Live Activity right away (flights deleted).
    static func endAll() async {
        for a in Activity<FlightActivityAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }

    static func sync(_ flights: [TrackedFlight], now: Date = .now) async {
        let running = Activity<FlightActivityAttributes>.activities
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            for a in running { await a.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let wanted = flights.filter { inWindow($0, now: now) }
        let wantedKeys = Set(wanted.map(\.key))

        for activity in running {
            guard let flight = wanted.first(where: { $0.key == activity.attributes.flightKey }) else {
                if !wantedKeys.contains(activity.attributes.flightKey) {
                    await activity.end(nil, dismissalPolicy: .after(now.addingTimeInterval(20 * 60)))
                }
                continue
            }
            let state = contentState(for: flight, now: now)
            let ended = [.landed, .canceled, .diverted].contains(state.phase)
            let content = ActivityContent(state: state, staleDate: now.addingTimeInterval(30 * 60))
            if ended, flight.arrivalDate.addingTimeInterval(45 * 60) < now {
                await activity.end(content, dismissalPolicy: .after(now.addingTimeInterval(15 * 60)))
            } else if activity.content.state != state {
                await activity.update(content)
            }
        }

        let runningKeys = Set(running.map(\.attributes.flightKey))
        for flight in wanted where !runningKeys.contains(flight.key) {
            let s = flight.snapshot
            let attributes = FlightActivityAttributes(
                flightNumber: FlightNumber.display(s.number), airlineCode: Directory.brandCode(for: s.airlineCode), airlineName: s.airline.name,
                originCode: s.departure.airport.code, originCity: s.departure.airport.displayCity,
                originTimeZoneID: s.departure.airport.timeZone.identifier,
                destinationCode: s.arrival.airport.code, destinationCity: s.arrival.airport.displayCity,
                destinationTimeZoneID: s.arrival.airport.timeZone.identifier, flightKey: flight.key)
            _ = try? Activity.request(attributes: attributes,
                                      content: ActivityContent(state: contentState(for: flight, now: now),
                                                               staleDate: now.addingTimeInterval(30 * 60)))
        }
    }

    /// From 4 hours before departure until 45 minutes after arrival.
    static func inWindow(_ f: TrackedFlight, now: Date) -> Bool {
        let s = f.snapshot
        guard let dep = s.departure.best ?? s.departure.scheduled else { return false }
        if s.status == .canceled { return dep > now.addingTimeInterval(-3600) && dep < now.addingTimeInterval(4 * 3600) }
        let arr = s.arrival.best ?? f.arrivalDate
        return dep.timeIntervalSince(now) < 4 * 3600 && arr.addingTimeInterval(45 * 60) > now
    }

    /// State for a tracked flight, including the seat the traveller entered.
    static func contentState(for flight: TrackedFlight, now: Date) -> FlightActivityAttributes.ContentState {
        var state = contentState(for: flight.snapshot, now: now)
        state.seat = flight.seat.isEmpty ? nil : flight.seat
        state.seatSymbol = flight.seat.isEmpty && flight.seatType.isEmpty ? nil : BookingOptions.seatSymbol(flight.seatType)
        state.bookingCode = flight.confirmationCode.isEmpty ? nil : flight.confirmationCode
        return state
    }

    static func contentState(for s: FlightSnapshot, now: Date) -> FlightActivityAttributes.ContentState {
        typealias Phase = FlightActivityAttributes.ContentState.Phase
        let phase: Phase
        switch s.livePhase(at: now) {
        case .upcoming: phase = .beforeDeparture
        case .boarding: phase = .boarding
        case .departed: phase = .taxiing
        case .inAir, .landing: phase = .inAir
        case .arrived: phase = .landed
        case .canceled: phase = .canceled
        case .diverted: phase = .diverted
        }

        let headline: String
        switch phase {
        case .beforeDeparture:
            headline = [s.departure.terminal.map { "Terminal \($0)" }, s.departure.gate.map { "Gate \($0)" }]
                .compactMap { $0 }.joined(separator: " · ").ifEmpty("Gate not assigned yet")
        case .boarding: headline = s.departure.gate.map { "Boarding at gate \($0)" } ?? "Boarding now"
        case .taxiing: headline = "Leaving \(s.departure.airport.displayCity)"
        case .inAir: headline = "Flying to \(s.arrival.airport.displayCity)" + (s.arrival.gate.map { " · gate \($0)" } ?? "")
        case .landed: headline = s.arrival.baggageBelt.map { "Bags at belt \($0)" } ?? "Welcome to \(s.arrival.airport.displayCity)"
        case .canceled: headline = "Check with \(s.airline.name.isEmpty ? "the airline" : s.airline.name) for options"
        case .diverted: headline = "Diverted from \(s.arrival.airport.code)"
        }

        return .init(phase: phase,
                     departureTime: s.departure.best, arrivalTime: s.arrival.best,
                     departureDelayMinutes: s.departure.delayMinutes, arrivalDelayMinutes: s.arrival.delayMinutes,
                     departureGate: s.departure.gate, departureTerminal: s.departure.terminal,
                     arrivalGate: s.arrival.gate, baggageBelt: s.arrival.baggageBelt,
                     progress: phase == .landed ? 1 : s.progress(at: now),
                     headline: headline, updatedAt: s.fetchedAt)
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
