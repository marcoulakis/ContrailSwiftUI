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
                if !active.isEmpty {
                    Section {
                        FlightMapView(flights: active, interactive: false)
                            .frame(height: 220)
                            .listRowInsets(EdgeInsets())
                    }
                }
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
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(FlightNumber.display(s.number)).font(.subheadline.weight(.semibold))
                    Text(Fmt.day(s.departure.scheduled, in: s.departure.airport.timeZone))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    StatusBadge(snapshot: s)
                }
                HStack(alignment: .firstTextBaseline) {
                    endpoint(s.departure, alignment: .leading)
                    Spacer()
                    Image(systemName: "airplane").font(.footnote).foregroundStyle(.tertiary)
                    Spacer()
                    endpoint(s.arrival, alignment: .trailing)
                }
                if s.status.isAirborne {
                    ProgressView(value: s.progress(at: ctx.date)).tint(Tone.status(s).color)
                }
                Text(headline(s, now: ctx.date))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private func endpoint(_ e: FlightEndpoint, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(e.airport.code).font(.title2.weight(.bold)).fontDesign(.rounded)
            Text(Fmt.time(e.best, in: e.airport.timeZone))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Tone.punctuality(e.delayMinutes).color)
        }
    }

    private func headline(_ s: FlightSnapshot, now: Date) -> String {
        switch s.status {
        case .canceled: return "Canceled"
        case .diverted: return "Diverted"
        case .arrived: return "Landed \(Fmt.relative(s.arrival.best, now: now))"
        default:
            if s.status.isAirborne { return "Lands \(Fmt.relative(s.arrival.best, now: now))" }
            var parts = ["Departs \(Fmt.relative(s.departure.best, now: now))"]
            if let gate = s.departure.gate { parts.append("Gate \(gate)") }
            return parts.joined(separator: " · ")
        }
    }
}

#Preview {
    MyFlightsView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
