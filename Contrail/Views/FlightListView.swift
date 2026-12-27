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
        let past = Array(flights.filter { $0.isPast() }.reversed())

        ScrollView {
            VStack(alignment: .leading, spacing: CT.Space.m) {
                header

                if flights.isEmpty {
                    EmptyStateView(icon: "airplane.departure",
                                   title: "Nothing on the radar",
                                   message: "Add a flight by its number to follow gates, delays and the route live.",
                                   actionTitle: "Add a flight") { appState.showingAddFlight = true }
                        .ctCard()
                }

                if !upcoming.isEmpty {
                    Overline(text: "Upcoming · \(upcoming.count)").padding(.top, CT.Space.s)
                    ForEach(upcoming, id: \.key) { flight in
                        row(flight)
                    }
                }

                if !past.isEmpty {
                    HStack {
                        Overline(text: "Recent")
                        Spacer()
                        Button("Logbook") { appState.showingLogbook = true }
                            .font(CT.Typography.captionStrong)
                            .foregroundStyle(CT.Palette.brand)
                    }
                    .padding(.top, CT.Space.s)
                    ForEach(past.prefix(5), id: \.key) { flight in
                        row(flight)
                    }
                }
            }
            .padding(.horizontal, CT.Space.l)
            .padding(.bottom, CT.Space.xxl)
        }
        .ctScreen()
        .refreshable { await FlightRefresher.refreshAll(flights, force: true) }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(spacing: CT.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Overline(text: Date.now.formatted(.dateTime.weekday(.wide).day().month()))
                Text("Trips").font(CT.Typography.title).foregroundStyle(CT.Palette.textPrimary)
            }
            Spacer()
            IconButton(systemName: "gearshape.fill", label: "Settings") { appState.showingSettings = true }
            IconButton(systemName: "book.closed.fill", label: "Logbook") { appState.showingLogbook = true }
            IconButton(systemName: "plus", label: "Add flight", prominent: true) { appState.showingAddFlight = true }
        }
        .padding(.top, CT.Space.l)
    }

    private func row(_ flight: TrackedFlight) -> some View {
        NavigationLink(value: flight.key) {
            FlightCard(flight: flight)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                if appState.selectedFlightKey == flight.key { appState.selectedFlightKey = nil }
                context.delete(flight)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

/// The flight summary card used in lists.
struct FlightCard: View {
    let flight: TrackedFlight

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            VStack(alignment: .leading, spacing: CT.Space.m) {
                HStack(spacing: CT.Space.s) {
                    AirlineMark(code: s.airline.iata ?? String(FlightNumber.display(s.number).prefix(2)), size: 28)
                    Text(FlightNumber.display(s.number))
                        .font(CT.Typography.bodyStrong)
                        .foregroundStyle(CT.Palette.textPrimary)
                    Text(Fmt.day(s.departure.scheduled, in: s.departure.airport.timeZone))
                        .font(CT.Typography.caption)
                        .foregroundStyle(CT.Palette.textSecondary)
                    Spacer()
                    StatusChip(snapshot: s)
                }

                HStack(alignment: .center, spacing: CT.Space.m) {
                    endpoint(s.departure, alignment: .leading)
                    RouteProgress(fraction: s.status.isAirborne || s.status == .arrived ? s.progress(at: ctx.date) : 0,
                                  tone: Tone.status(s))
                    endpoint(s.arrival, alignment: .trailing)
                }

                HStack {
                    Text(headline(s, now: ctx.date))
                        .font(CT.Typography.caption)
                        .foregroundStyle(CT.Palette.textSecondary)
                    Spacer()
                    if let gate = s.departure.gate, !s.status.isAirborne, !s.status.isFinal {
                        InfoTag(label: "Gate", value: gate)
                    }
                }
            }
            .ctCard()
        }
    }

    private func endpoint(_ e: FlightEndpoint, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(e.airport.code).font(CT.Typography.codeSmall).foregroundStyle(CT.Palette.textPrimary)
            Text(Fmt.time(e.best, in: e.airport.timeZone))
                .font(CT.Typography.timeSmall)
                .foregroundStyle(Tone.punctuality(e.delayMinutes).color)
        }
        .fixedSize()
    }

    private func headline(_ s: FlightSnapshot, now: Date) -> String {
        switch s.status {
        case .canceled: return "Canceled"
        case .diverted: return "Diverted"
        case .arrived: return "Landed \(Fmt.relative(s.arrival.best, now: now))"
        default:
            if s.status.isAirborne { return "Lands \(Fmt.relative(s.arrival.best, now: now))" }
            return "Leaves \(Fmt.relative(s.departure.best, now: now))"
        }
    }
}

#Preview {
    NavigationStack { FlightListView() }
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
