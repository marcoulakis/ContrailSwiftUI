//
//  FlightDetailView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct FlightDetailView: View {
    @Bindable var flight: TrackedFlight
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    @State private var isRefreshing = false
    @State private var editingBooking = false
    @State private var confirmingDelete = false

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 20)) { ctx in
            ScrollView {
                VStack(spacing: 14) {
                    header(s)
                    StatusBanner(snapshot: s, now: ctx.date)
                    RouteTimeline(snapshot: s, now: ctx.date, units: units)
                        .card()
                    if s.status.isAirborne || s.position != nil {
                        InFlightCard(snapshot: s, now: ctx.date, units: units).card()
                    }
                    TimesCard(snapshot: s).card()
                    AircraftCard(snapshot: s).card()
                    bookingCard
                    footer(now: ctx.date)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(FlightNumber.display(s.number))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: shareText(s)) { Image(systemName: "square.and.arrow.up") }
                Menu {
                    Button { Task { await refresh() } } label: { Label("Refresh now", systemImage: "arrow.clockwise") }
                    Button { editingBooking = true } label: { Label("Edit seat & booking", systemImage: "ticket") }
                    Divider()
                    Button(role: .destructive) { confirmingDelete = true } label: { Label("Delete flight", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .refreshable { await refresh() }
        .sheet(isPresented: $editingBooking) { BookingEditor(flight: flight) }
        .confirmationDialog("Delete \(FlightNumber.display(s.number))?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete flight", role: .destructive) {
                appState.selectedFlightKey = nil
                context.delete(flight)
            }
        }
        .task(id: flight.key) {
            // Refresh on open when stale.
            let provider = ProviderFactory.current()
            if FlightRefresher.needsRefresh(flight, providerIsLive: !(provider is SimulatedFlightProvider)) {
                await refresh()
            }
        }
    }

    private func refresh() async {
        isRefreshing = true
        await FlightRefresher.refresh(flight, using: ProviderFactory.current())
        isRefreshing = false
    }

    private func header(_ s: FlightSnapshot) -> some View {
        HStack(spacing: 12) {
            AirlineBadge(airline: s.airline, number: s.number)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(FlightNumber.display(s.number)) • \(Fmt.day(s.departure.scheduled, in: s.departure.airport.timeZone))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Text("\(s.departure.airport.displayCity) to \(s.arrival.airport.displayCity)")
                    .font(.title2.weight(.semibold))
                    .fontDesign(.rounded)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if !s.airline.name.isEmpty {
                    Text(s.airline.name).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
    }

    private var bookingCard: some View {
        Button { editingBooking = true } label: {
            HStack(spacing: 0) {
                bookingField("Seat", flight.seat)
                Divider().frame(height: 34)
                bookingField("Cabin", flight.cabin)
                Divider().frame(height: 34)
                bookingField("Confirmation", flight.confirmationCode)
            }
        }
        .buttonStyle(.plain)
        .card()
    }

    private func bookingField(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.isEmpty ? "Add" : value)
                .font(.headline)
                .foregroundStyle(value.isEmpty ? Theme.route : .primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func footer(now: Date) -> some View {
        VStack(spacing: 4) {
            if isRefreshing {
                ProgressView().controlSize(.small)
            } else if let last = flight.lastRefreshed {
                Text("Updated \(Fmt.relative(last, now: now)) • \(ProviderFactory.current().displayName)")
            }
            if let err = flight.lastRefreshError {
                Text(err).foregroundStyle(Theme.majorDelay).multilineTextAlignment(.center)
            }
            if !flight.notes.isEmpty {
                Text(flight.notes).padding(.top, 6)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func shareText(_ s: FlightSnapshot) -> String {
        let dep = s.departure, arr = s.arrival
        var lines = [
            "\(FlightNumber.display(s.number)) \(dep.airport.code) → \(arr.airport.code) — \(s.status.label)",
            "Departs \(Fmt.day(dep.best, in: dep.airport.timeZone)) \(Fmt.time(dep.best, in: dep.airport.timeZone)) local",
            "Arrives \(Fmt.time(arr.best, in: arr.airport.timeZone)) local",
        ]
        if let g = dep.gate { lines.append("Departure gate \(g)") }
        if let b = arr.baggageBelt { lines.append("Baggage belt \(b)") }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Sections

private struct StatusBanner: View {
    let snapshot: FlightSnapshot
    let now: Date

    var body: some View {
        let color = Theme.status(snapshot)
        HStack {
            Text(message)
                .fontWeight(.semibold)
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let gate = snapshot.status.isAirborne || snapshot.status == .arrived ? snapshot.arrival.gate : snapshot.departure.gate {
                Label(gate, systemImage: "figure.walk")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.gateTag, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(color.opacity(0.35), lineWidth: 0.75))
    }

    private var message: String {
        let s = snapshot
        switch s.status {
        case .canceled: return "This flight was canceled"
        case .diverted: return "Diverted"
        case .arrived:
            if let belt = s.arrival.baggageBelt { return "Landed • Bags at belt \(belt)" }
            return "Landed \(Fmt.relative(s.arrival.runway ?? s.arrival.best, now: now))"
        case .boarding: return "Boarding now"
        case .gateClosed: return "Gate closed • Departs \(Fmt.relative(s.departure.best, now: now))"
        default:
            if s.status.isAirborne {
                return "Arrives \(Fmt.relative(s.arrival.best, now: now))"
            }
            if let d = s.departure.delayMinutes, d >= 5 {
                return "Delayed \(Fmt.duration(Double(d) * 60)) • Departs \(Fmt.relative(s.departure.best, now: now))"
            }
            return "Departs \(Fmt.relative(s.departure.best, now: now))"
        }
    }
}

private struct RouteTimeline: View {
    let snapshot: FlightSnapshot
    let now: Date
    let units: DistanceUnit

    var body: some View {
        let s = snapshot
        VStack(alignment: .leading, spacing: 0) {
            endpointRow(s.departure, isDeparture: true)
            HStack(spacing: 12) {
                Rectangle().fill(.quaternary).frame(width: 2).padding(.leading, 11)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
                Spacer()
            }
            endpointRow(s.arrival, isDeparture: false)
        }
    }

    private var summary: String {
        var parts: [String] = []
        if let d = snapshot.blockDuration { parts.append("Total \(Fmt.duration(d))") }
        if let km = snapshot.resolvedDistanceKm { parts.append(units.format(km: km)) }
        return parts.joined(separator: " • ")
    }

    private func endpointRow(_ e: FlightEndpoint, isDeparture: Bool) -> some View {
        let tz = e.airport.timeZone
        let done = isDeparture ? (snapshot.status.isAirborne || snapshot.status == .arrived) : snapshot.status == .arrived
        let color = snapshot.status == .canceled ? Theme.canceled : Theme.punctuality(e.delayMinutes)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: isDeparture ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white, done ? color : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(e.airport.code).font(.title.weight(.bold)).fontDesign(.rounded)
                    Spacer()
                    if let scheduled = e.scheduled, let best = e.best, abs(best.timeIntervalSince(scheduled)) >= 60 {
                        Text(Fmt.time(scheduled, in: tz))
                            .strikethrough()
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text(Fmt.time(e.best, in: tz))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(color)
                }
                HStack {
                    Text(e.airport.name).lineLimit(1)
                    Spacer()
                    if let delay = Fmt.delay(e.delayMinutes) { Text(delay).fontWeight(.semibold).foregroundStyle(color) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                HStack {
                    Text(e.terminalAndGate ?? "Gate not yet assigned").fontWeight(.semibold)
                    Spacer()
                    Text(Fmt.relative(e.best, now: now))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !isDeparture, let belt = e.baggageBelt {
                    Label("Baggage belt \(belt)", systemImage: "suitcase.rolling.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if isDeparture, let desk = e.checkInDesk {
                    Label("Check-in \(desk)", systemImage: "person.badge.clock")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if tz.identifier != TimeZone.current.identifier {
                    Text("Local time (\(tz.abbreviation(for: e.best ?? now) ?? tz.identifier))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }
}

private struct InFlightCard: View {
    let snapshot: FlightSnapshot
    let now: Date
    let units: DistanceUnit

    var body: some View {
        let s = snapshot
        let progress = s.progress(at: now)
        VStack(alignment: .leading, spacing: 12) {
            Text("In flight").font(.headline)
            ProgressView(value: progress).tint(Theme.route)
            HStack {
                if let km = s.resolvedDistanceKm {
                    metric("Flown", units.format(km: km * progress))
                    metric("Remaining", units.format(km: km * (1 - progress)))
                }
                if let end = s.arrival.runway ?? s.arrival.best {
                    metric("Time left", Fmt.duration(max(0, end.timeIntervalSince(now))))
                }
            }
            if let p = s.position {
                HStack {
                    if let alt = p.altitudeFeet { metric("Altitude", "\(Int(alt).formatted()) ft") }
                    if let kt = p.groundSpeedKnots { metric("Ground speed", "\(Int(kt)) kt") }
                    if let hdg = p.headingDegrees { metric("Heading", "\(Int(hdg))°") }
                }
            } else {
                Text("Position estimated from schedule.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TimesCard: View {
    let snapshot: FlightSnapshot

    var body: some View {
        let d = snapshot.departure, a = snapshot.arrival
        VStack(alignment: .leading, spacing: 10) {
            Text("Times").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("")
                    Text("Scheduled").gridColumnAlignment(.trailing)
                    Text("Actual / est.").gridColumnAlignment(.trailing)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                row("Gate departure", d.scheduled, d.revised ?? d.predicted, d.airport.timeZone)
                row("Takeoff", nil, d.runway, d.airport.timeZone)
                row("Landing", nil, a.runway, a.airport.timeZone)
                row("Gate arrival", a.scheduled, a.revised ?? a.predicted, a.airport.timeZone)
            }
        }
    }

    private func row(_ title: String, _ scheduled: Date?, _ actual: Date?, _ tz: TimeZone) -> some View {
        GridRow {
            Text(title).font(.subheadline)
            Text(scheduled == nil ? "—" : Fmt.time(scheduled, in: tz)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            Text(actual == nil ? "—" : Fmt.time(actual, in: tz)).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}

private struct AircraftCard: View {
    let snapshot: FlightSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Aircraft").font(.headline)
            HStack {
                item("Type", snapshot.aircraftModel)
                item("Registration", snapshot.registration)
                item("Callsign", snapshot.callSign)
            }
            if snapshot.isCodeshare {
                Text("This is a codeshare; another airline operates the flight.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func item(_ title: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value ?? "—").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AirlineBadge: View {
    let airline: AirlineInfo
    let number: String

    var body: some View {
        let code = airline.iata ?? String(FlightNumber.display(number).prefix(2))
        let hue = Double(SimulatedFlightProvider.stableHash(code) % 360) / 360
        Text(code)
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(Color(hue: hue, saturation: 0.55, brightness: 0.62).gradient, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel(airline.name)
    }
}

private struct BookingEditor: View {
    @Bindable var flight: TrackedFlight
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Seat") {
                    TextField("Seat, e.g. 14C", text: $flight.seat).textInputAutocapitalization(.characters)
                    Picker("Cabin", selection: $flight.cabin) {
                        Text("Not set").tag("")
                        ForEach(["Economy", "Premium Economy", "Business", "First"], id: \.self) { Text($0).tag($0) }
                    }
                }
                Section("Booking") {
                    TextField("Confirmation code", text: $flight.confirmationCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                Section("Notes") {
                    TextField("Notes", text: $flight.notes, axis: .vertical).lineLimit(3...8)
                }
            }
            .navigationTitle("Booking")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
