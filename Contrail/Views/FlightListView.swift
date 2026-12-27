//
//  FlightListView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct FlightListView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        let upcoming = flights.filter { !$0.isPast() }
        let past = flights.filter { $0.isPast() }.reversed()

        List {
            if flights.isEmpty {
                emptyState
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if !upcoming.isEmpty {
                Section("Upcoming") {
                    ForEach(upcoming, id: \.key) { flight in
                        NavigationLink(value: flight.key) { FlightRow(flight: flight) }
                            .swipeActions { deleteButton(flight) }
                    }
                }
            }

            if !past.isEmpty {
                Section {
                    ForEach(Array(past.prefix(5)), id: \.key) { flight in
                        NavigationLink(value: flight.key) { FlightRow(flight: flight) }
                            .swipeActions { deleteButton(flight) }
                    }
                    if past.count > 5 {
                        Button("See all \(past.count) past flights") { appState.showingPassport = true }
                    }
                } header: {
                    Text("Past")
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await FlightRefresher.refreshAll(flights, force: true) }
        .navigationTitle("My Flights")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { appState.showingSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { appState.showingPassport = true } label: { Image(systemName: "chart.bar.xaxis") }
                    .accessibilityLabel("Flight stats")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { appState.showingAddFlight = true } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                    .accessibilityLabel("Add flight")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "airplane.departure")
                .font(.system(size: 44))
                .foregroundStyle(Theme.route)
            Text("No flights yet").font(.title3.weight(.semibold))
            Text("Add a flight by its number to follow gates, delays and the route in real time.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                appState.showingAddFlight = true
            } label: {
                Label("Add a flight", systemImage: "plus")
                    .fontWeight(.semibold)
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func deleteButton(_ flight: TrackedFlight) -> some View {
        Button(role: .destructive) {
            if appState.selectedFlightKey == flight.key { appState.selectedFlightKey = nil }
            context.delete(flight)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

struct FlightRow: View {
    let flight: TrackedFlight

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(FlightNumber.display(s.number)) • \(Fmt.day(s.departure.scheduled, in: s.departure.airport.timeZone))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    Spacer()
                    StatusPill(snapshot: s)
                }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.departure.airport.code).font(.title2.weight(.bold)).fontDesign(.rounded)
                        Text(Fmt.time(s.departure.best, in: s.departure.airport.timeZone))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.punctuality(s.departure.delayMinutes))
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Image(systemName: "airplane").foregroundStyle(.tertiary)
                        ProgressView(value: s.progress(at: ctx.date))
                            .frame(width: 70)
                            .tint(Theme.route)
                            .opacity(s.status.isAirborne ? 1 : 0)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(s.arrival.airport.code).font(.title2.weight(.bold)).fontDesign(.rounded)
                        Text(Fmt.time(s.arrival.best, in: s.arrival.airport.timeZone))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.punctuality(s.arrival.delayMinutes))
                    }
                }
                Text(headline(s, now: ctx.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private func headline(_ s: FlightSnapshot, now: Date) -> String {
        switch s.status {
        case .canceled: return "Canceled"
        case .arrived: return "Landed \(Fmt.relative(s.arrival.best, now: now))"
        case .diverted: return "Diverted"
        default:
            if s.status.isAirborne { return "Arrives \(Fmt.relative(s.arrival.best, now: now))" }
            var parts = ["Departs \(Fmt.relative(s.departure.best, now: now))"]
            if let gate = s.departure.gate { parts.append("Gate \(gate)") }
            return parts.joined(separator: " • ")
        }
    }
}

struct StatusPill: View {
    let snapshot: FlightSnapshot
    var body: some View {
        let color = Theme.status(snapshot)
        Text(label)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var label: String {
        let s = snapshot
        if !s.status.isFinal, !s.status.isAirborne, let d = s.departure.delayMinutes, d >= 5 {
            return "Delayed \(Fmt.duration(Double(d) * 60))"
        }
        return s.status.label
    }
}

#Preview {
    NavigationStack { FlightListView() }
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
