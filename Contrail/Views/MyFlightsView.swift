//
//  MyFlightsView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct MyFlightsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        @Bindable var appState = appState
        let active = flights.filter { !$0.isPast() }
        let now = active.filter { $0.isCurrent() }
        let upcoming = active.filter { !$0.isCurrent() }

        NavigationStack(path: $appState.flightsPath) {
            List {
                if !now.isEmpty {
                    Section("Now") {
                        ForEach(now, id: \.key) { row($0) }
                    }
                }
                if !upcoming.isEmpty {
                    Section("Upcoming") {
                        ForEach(upcoming, id: \.key) { row($0) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay {
                if active.isEmpty {
                    ContentUnavailableView {
                        Label("No Upcoming Flights", systemImage: "airplane.departure")
                    } description: {
                        Text("Search for a flight by its number to follow gates, delays and the route live.")
                    } actions: {
                        Button("Search Flights") { appState.selectedTab = .search }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .refreshable { await FlightRefresher.refreshAll(flights, force: true) }
            .navigationTitle("My Flights")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { appState.showingSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: String.self) { key in
                FlightDestination(key: key)
            }
            .navigationDestination(for: SearchRoute.self) { route in
                switch route {
                case .flight(let number): FlightLookupView(number: number)
                case .airport(let code): AirportView(code: code)
                case .route: RouteSearchView()
                }
            }
        }
    }

    private func row(_ flight: TrackedFlight) -> some View {
        NavigationLink(value: flight.key) { FlightRow(flight: flight) }
            .swipeActions {
                Button("Delete", systemImage: "trash", role: .destructive) { context.delete(flight) }
            }
    }
}

/// Looks up a flight by key for navigation destinations.
struct FlightDestination: View {
    let key: String
    @Query private var flights: [TrackedFlight]

    init(key: String) {
        self.key = key
        _flights = Query(filter: #Predicate<TrackedFlight> { $0.key == key })
    }

    var body: some View {
        if let flight = flights.first {
            FlightDetailView(flight: flight)
        } else {
            ContentUnavailableView("Flight Removed", systemImage: "airplane.slash")
        }
    }
}

/// Standard list row for a flight.
struct FlightRow: View {
    let flight: TrackedFlight

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            HStack(alignment: .center, spacing: 12) {
                countdown(s, now: ctx.date)
                    .frame(width: 58)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        AirlineLogo(code: s.airlineCode, size: 16)
                        Text(FlightNumber.display(s.number)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        trailingStatus(s, now: ctx.date)
                    }
                    (Text(s.departure.airport.displayCity).fontWeight(.semibold)
                     + Text(" to ").foregroundStyle(.secondary)
                     + Text(s.arrival.airport.displayCity).fontWeight(.semibold))
                        .font(.body)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 10) {
                        endpoint(s, isDeparture: true, now: ctx.date)
                        endpoint(s, isDeparture: false, now: ctx.date)
                    }
                    if s.status.isAirborne {
                        ProgressView(value: s.progress(at: ctx.date)).tint(Tone.status(s).color)
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    /// Big number + unit until departure (or landing while in the air).
    private func countdown(_ s: FlightSnapshot, now: Date) -> some View {
        let target = s.status.isAirborne ? (s.arrival.runway ?? s.arrival.best) : (s.departure.best ?? s.serviceDate)
        let (value, unit) = Self.countdownParts(to: target, now: now, status: s.status)
        return VStack(spacing: 0) {
            Text(value).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(unit).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
    }

    static func countdownParts(to target: Date?, now: Date, status: FlightStatus) -> (String, String) {
        if status == .canceled { return ("—", "CANCELED") }
        if status == .arrived { return ("✓", "LANDED") }
        guard let target else { return ("—", "") }
        let seconds = target.timeIntervalSince(now)
        if seconds <= 0 { return status.isAirborne ? ("0", "MIN LEFT") : ("Now", "") }
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes < 60 { return ("\(minutes)", status.isAirborne ? "MIN LEFT" : minutes == 1 ? "MINUTE" : "MINUTES") }
        let hours = Int(seconds / 3600)
        if hours < 24 { return ("\(hours)", hours == 1 ? "HOUR" : "HOURS") }
        var cal = Calendar.current; cal.timeZone = .current
        let days = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: target)).day ?? 1)
        return ("\(days)", days == 1 ? "DAY" : "DAYS")
    }

    @ViewBuilder
    private func trailingStatus(_ s: FlightSnapshot, now: Date) -> some View {
        let soon = (s.departure.best ?? .distantFuture).timeIntervalSince(now) < 24 * 3600
        if s.status.isAirborne || s.status.isFinal || soon {
            let tone = Tone.status(s)
            HStack(spacing: 4) {
                Text(s.status.isAirborne ? "Lands" : s.status.isFinal ? "" : "Departs").foregroundStyle(.secondary)
                Text(statusWord(s)).foregroundStyle(tone == .neutral ? .green : tone.color)
            }
            .font(.caption.weight(.medium))
        } else {
            Text(Fmt.day(s.departure.scheduled ?? s.serviceDate, in: s.departure.airport.timeZone))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func statusWord(_ s: FlightSnapshot) -> String {
        switch s.status {
        case .canceled: return "Canceled"
        case .diverted: return "Diverted"
        case .arrived: return "Landed"
        default:
            let d = s.status.isAirborne ? s.arrival.delayMinutes : s.departure.delayMinutes
            guard let d else { return "On Time" }
            if d <= -5 { return "Early" }
            return d < 5 ? "On Time" : "\(Fmt.duration(Double(d) * 60)) Late"
        }
    }

    private func endpoint(_ s: FlightSnapshot, isDeparture: Bool, now: Date) -> some View {
        let e = isDeparture ? s.departure : s.arrival
        let live = (s.departure.best ?? .distantFuture).timeIntervalSince(now) < 24 * 3600 || s.status.isAirborne
        let tone = Tone.punctuality(e.delayMinutes)
        let color: Color = live ? (tone == .neutral ? .green : tone.color) : .secondary
        return HStack(spacing: 6) {
            DirectionBadge(isDeparture: isDeparture, tint: color)
            Text(e.airport.code).foregroundStyle(.secondary)
            Text(e.best.map { Fmt.time($0, in: e.airport.timeZone) } ?? "—")
                .foregroundStyle(live ? color : .primary)
                .monospacedDigit()
        }
        .font(.caption.weight(.medium))
    }
}

#Preview {
    MyFlightsView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
