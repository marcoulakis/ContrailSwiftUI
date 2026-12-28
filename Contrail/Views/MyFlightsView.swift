//
//  MyFlightsView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct MyFlightsView: View {
    /// "IB 540 · Lisbon → Madrid · 24 Nov, 6:30" per upcoming flight.
    static func shareText(_ flights: [TrackedFlight]) -> String {
        flights.map { f in
            let s = f.snapshot
            let when = [Fmt.day(s.departure.best, in: s.departure.airport.timeZone),
                        Fmt.time(s.departure.best, in: s.departure.airport.timeZone)].filter { !$0.isEmpty }.joined(separator: ", ")
            return "\(FlightNumber.display(s.number)) · \(s.departure.airport.displayCity) → \(s.arrival.airport.displayCity)\(when.isEmpty ? "" : " · \(when)")"
        }
        .joined(separator: "\n")
    }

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
                    ForEach(now, id: \.key) { row($0) }
                }
                if !upcoming.isEmpty {
                    ForEach(upcoming, id: \.key) { row($0) }
                }
            }
            .listStyle(.plain)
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
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(title: "My Flights") {
                    HeaderIconButton(symbol: "square.and.arrow.up", label: "Share upcoming flights") {
                        Sharer.present([Self.shareText(active)])
                    }
                    .disabled(active.isEmpty)
                    HeaderIconButton(symbol: "person.crop.circle", label: "Profile and settings") { appState.showingSettings = true }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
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
            // Full width, on the sheet's own background.
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 10, leading: 8, bottom: 10, trailing: 12))
            // No line above the first flight.
            .listRowSeparator(.hidden, edges: .top)
            // Every flight, the last one too, has its own line underneath.
            .listRowSeparator(.visible, edges: .bottom)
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
                countdown(s, now: ctx.date, notBoarded: flight.notBoarded)
                    .frame(width: 58)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        AirlineLogo(code: s.airlineCode, size: 16)
                        Text(FlightNumber.display(s.number)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        trailingStatus(s, now: ctx.date, notBoarded: flight.notBoarded)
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
                    if s.livePhase(at: ctx.date).isAirborne {
                        ProgressView(value: s.progress(at: ctx.date)).tint(Tone.status(s).color)
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            .padding(.vertical, 6)
        }
    }

    /// Big number + unit until departure; a status icon once the flight is under way or done.
    @ViewBuilder
    private func countdown(_ s: FlightSnapshot, now: Date, notBoarded: Bool = false) -> some View {
        let phase = s.livePhase(at: now)
        // Not boarded: the flight went without you, once it has left.
        let skipped = notBoarded && phase != .upcoming && phase != .canceled
        if let (symbol, label) = skipped ? ("person.slash", "NOT\nBOARDED") : Self.phaseBadge(phase) {
            VStack(spacing: 5) {
                Group {
                    if skipped { NotBoardedIcon() } else { Image(systemName: symbol) }
                }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(skipped ? Color.orange : Color.primary)
                    .frame(width: 34, height: 34)
                    .background(skipped ? Color.orange.opacity(0.15) : Color(.tertiarySystemFill), in: Circle())
                Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.7)
            }
        } else {
            let (value, unit) = Self.countdownParts(to: s.departure.best ?? s.serviceDate, now: now, status: s.status)
            VStack(spacing: 0) {
                Text(value).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(unit).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }

    static func phaseBadge(_ phase: LivePhase) -> (String, String)? {
        switch phase {
        case .upcoming: nil
        case .boarding: ("figure.walk", "BOARDING")
        case .departed: ("airplane.departure", "DEPARTED")
        case .inAir: ("airplane", "IN AIR")
        case .landing: ("airplane.arrival", "LANDING")
        case .arrived: ("checkmark", "ARRIVED")
        case .canceled: ("xmark", "CANCELED")
        case .diverted: ("arrow.triangle.branch", "DIVERTED")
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

    /// "Landing in 1h 7m", "Arrived 16m late", "Departs On Time"…
    @ViewBuilder
    private func trailingStatus(_ s: FlightSnapshot, now: Date, notBoarded: Bool = false) -> some View {
        let phase = s.livePhase(at: now)
        let soon = (s.departure.best ?? .distantFuture).timeIntervalSince(now) < 24 * 3600
        if notBoarded && phase != .canceled {
            Text("Not Boarded").font(.caption.weight(.semibold)).foregroundStyle(.orange)
        } else if phase == .upcoming && !soon {
            Text(Fmt.day(s.departure.scheduled ?? s.serviceDate, in: s.departure.airport.timeZone))
                .font(.caption).foregroundStyle(.secondary)
        } else {
            let (lead, value, color) = trailingParts(s, phase: phase, now: now)
            HStack(spacing: 4) {
                if !lead.isEmpty { Text(lead).foregroundStyle(.secondary) }
                Text(value).fontWeight(.semibold).foregroundStyle(color)
            }
            .font(.caption.weight(.medium))
        }
    }

    private func trailingParts(_ s: FlightSnapshot, phase: LivePhase, now: Date) -> (String, String, Color) {
        let arrTone = Tone.punctuality(s.arrival.delayMinutes), depTone = Tone.punctuality(s.departure.delayMinutes)
        func c(_ t: Tone) -> Color { t == .neutral ? .green : t.color }
        switch phase {
        case .canceled: return ("", "Canceled", .red)
        case .diverted: return ("", "Diverted", .red)
        case .arrived:
            // Only the schedule is known: don't claim it was on time.
            guard let m = s.arrival.actualDelayMinutes else { return ("", "Arrived", .secondary) }
            return ("Arrived", delayWord(m), c(Tone.punctuality(m)))
        case .inAir, .landing:
            let left = max(0, (s.arrival.runway ?? s.arrival.best).map { $0.timeIntervalSince(now) } ?? 0)
            return ("Landing in", Fmt.duration(max(60, left)), c(arrTone))
        case .departed: return ("Departed", delayWord(s.departure.delayMinutes), c(depTone))
        case .boarding: return ("Boarding", delayWord(s.departure.delayMinutes), c(depTone))
        case .upcoming: return ("Departs", delayWord(s.departure.delayMinutes), c(depTone))
        }
    }

    private func delayWord(_ minutes: Int?) -> String {
        guard let d = minutes else { return "On Time" }
        if d <= -5 { return "\(Fmt.duration(Double(-d) * 60)) early" }
        return d < 5 ? "On Time" : "\(Fmt.duration(Double(d) * 60)) late"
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

/// A person walking away (to the left, out of the row) with a stroke
/// through it: the flight went, you didn't.
struct NotBoardedIcon: View {
    var body: some View {
        Image(systemName: "figure.walk")
            .scaleEffect(x: -1, y: 1)
            .overlay {
                Capsule()
                    .frame(width: 2.2, height: 22)
                    .rotationEffect(.degrees(-40))
                    .overlay(Capsule().stroke(Color(.systemBackground), lineWidth: 1.2).frame(width: 2.2, height: 22).rotationEffect(.degrees(-40)))
            }
            .accessibilityLabel("Not boarded")
    }
}
