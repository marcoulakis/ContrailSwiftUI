//
//  FlightDetailView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct FlightDetailView: View {
    @Bindable var flight: TrackedFlight
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    @State private var isRefreshing = false
    @State private var editingTicket = false
    @State private var confirmingDelete = false

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 20)) { ctx in
            List {
                Section {
                    FlightMapView(flights: [flight])
                        .frame(height: 280)
                        .overlay(alignment: .bottomLeading) { mapStatus(s, now: ctx.date) }
                        .listRowInsets(EdgeInsets())
                }

                Section { header(s) }

                Section("Departure") { EndpointRows(endpoint: s.departure, snapshot: s, isDeparture: true, now: ctx.date) }
                Section("Arrival") { EndpointRows(endpoint: s.arrival, snapshot: s, isDeparture: false, now: ctx.date) }

                if s.status.isAirborne || s.position != nil {
                    Section("In Flight") { inFlight(s, now: ctx.date) }
                }

                Section("Timeline") { timeline(s) }

                Section {
                    LabeledContent("Seat", value: flight.seat.isEmpty ? "—" : flight.seat)
                    LabeledContent("Cabin", value: flight.cabin.isEmpty ? "—" : flight.cabin)
                    LabeledContent("Confirmation", value: flight.confirmationCode.isEmpty ? "—" : flight.confirmationCode)
                    if !flight.notes.isEmpty { Text(flight.notes).foregroundStyle(.secondary) }
                    Button("Edit Ticket") { editingTicket = true }
                } header: {
                    Text("Ticket")
                }

                Section {
                    LabeledContent("Aircraft", value: s.aircraftModel ?? "—")
                    LabeledContent("Registration", value: s.registration ?? "—")
                    LabeledContent("Callsign", value: s.callSign ?? "—")
                    if let km = s.resolvedDistanceKm { LabeledContent("Distance", value: units.format(km: km)) }
                    if let d = s.blockDuration { LabeledContent("Duration", value: Fmt.duration(d)) }
                } header: {
                    Text("Aircraft")
                } footer: {
                    footer(now: ctx.date)
                }

                Section {
                    Button("Remove Flight", role: .destructive) { confirmingDelete = true }
                }
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle(FlightNumber.display(s.number))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareText(s)) { Image(systemName: "square.and.arrow.up") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await refresh() } }
                    Button("Edit Ticket", systemImage: "ticket") { editingTicket = true }
                    Divider()
                    Button("Remove Flight", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .refreshable { await refresh() }
        .sheet(isPresented: $editingTicket) { TicketEditor(flight: flight) }
        .confirmationDialog("Remove \(FlightNumber.display(s.number))?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Remove Flight", role: .destructive) {
                dismiss()
                context.delete(flight)
            }
        }
        .task(id: flight.key) {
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

    // MARK: Pieces

    private func mapStatus(_ s: FlightSnapshot, now: Date) -> some View {
        Label(statusMessage(s, now: now), systemImage: statusIcon(s))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Tone.status(s).color)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassCapsule()
            .padding(12)
    }

    private func header(_ s: FlightSnapshot) -> some View {
        HStack(spacing: 12) {
            AirlineLogo(code: s.airlineCode, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(s.departure.airport.displayCity) to \(s.arrival.airport.displayCity)")
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                Text([s.airline.name, Fmt.day(s.departure.scheduled, in: s.departure.airport.timeZone)]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            StatusBadge(snapshot: s)
        }
        .padding(.vertical, 4)
    }

    private func inFlight(_ s: FlightSnapshot, now: Date) -> some View {
        let progress = s.progress(at: now)
        return Group {
            ProgressView(value: progress) {
                HStack {
                    Text("\(s.departure.airport.code) → \(s.arrival.airport.code)")
                    Spacer()
                    Text(progress.formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            .tint(Tone.status(s).color)
            if let km = s.resolvedDistanceKm {
                LabeledContent("Flown", value: units.format(km: km * progress))
                LabeledContent("Remaining", value: units.format(km: km * (1 - progress)))
            }
            if let end = s.arrival.runway ?? s.arrival.best {
                LabeledContent("Time to Landing", value: Fmt.duration(max(0, end.timeIntervalSince(now))))
            }
            if let p = s.position {
                if let alt = p.altitudeFeet { LabeledContent("Altitude", value: "\(Int(alt).formatted()) ft") }
                if let kt = p.groundSpeedKnots { LabeledContent("Ground Speed", value: "\(Int(kt)) kt") }
                if let hdg = p.headingDegrees { LabeledContent("Heading", value: "\(Int(hdg))°") }
            } else {
                Text("Position estimated from the schedule.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func timeline(_ s: FlightSnapshot) -> some View {
        let d = s.departure, a = s.arrival
        return Group {
            timeRow("Gate Departure", d.scheduled, d.revised ?? d.predicted, d.airport.timeZone)
            timeRow("Takeoff", nil, d.runway, d.airport.timeZone)
            timeRow("Landing", nil, a.runway, a.airport.timeZone)
            timeRow("Gate Arrival", a.scheduled, a.revised ?? a.predicted, a.airport.timeZone)
        }
    }

    private func timeRow(_ title: String, _ scheduled: Date?, _ actual: Date?, _ tz: TimeZone) -> some View {
        LabeledContent(title) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(actual.map { Fmt.time($0, in: tz) } ?? "—").monospacedDigit().foregroundStyle(.primary)
                if let scheduled {
                    Text("Scheduled \(Fmt.time(scheduled, in: tz))").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func footer(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if isRefreshing {
                Text("Updating…")
            } else if let last = flight.lastRefreshed {
                Text("Updated \(Fmt.relative(last, now: now)) from \(ProviderFactory.current().displayName).")
            }
            if let err = flight.lastRefreshError { Text(err).foregroundStyle(.red) }
            if s(flight).isCodeshare { Text("This is a codeshare; another airline operates the flight.") }
        }
    }

    private func s(_ f: TrackedFlight) -> FlightSnapshot { f.snapshot }

    private func statusIcon(_ s: FlightSnapshot) -> String {
        switch Tone.status(s) {
        case .canceled: "xmark.circle.fill"
        case .minorDelay, .majorDelay: "clock.badge.exclamationmark.fill"
        default: s.status.isAirborne ? "airplane" : "checkmark.circle.fill"
        }
    }

    private func statusMessage(_ s: FlightSnapshot, now: Date) -> String {
        switch s.status {
        case .canceled: return "Canceled"
        case .diverted: return "Diverted"
        case .arrived:
            if let belt = s.arrival.baggageBelt { return "Landed · Bags at Belt \(belt)" }
            return "Landed \(Fmt.relative(s.arrival.runway ?? s.arrival.best, now: now))"
        case .boarding: return "Boarding Now"
        case .gateClosed: return "Gate Closed"
        default:
            if s.status.isAirborne { return "Lands \(Fmt.relative(s.arrival.best, now: now))" }
            if let d = s.departure.delayMinutes, d >= 5 { return "Delayed \(Fmt.duration(Double(d) * 60))" }
            return "On Time · Departs \(Fmt.relative(s.departure.best, now: now))"
        }
    }

    private func shareText(_ s: FlightSnapshot) -> String {
        let dep = s.departure, arr = s.arrival
        var lines = [
            "\(FlightNumber.display(s.number)) \(dep.airport.code) → \(arr.airport.code) · \(s.status.label)",
            "Departs \(Fmt.day(dep.best, in: dep.airport.timeZone)) \(Fmt.time(dep.best, in: dep.airport.timeZone)) local",
            "Arrives \(Fmt.time(arr.best, in: arr.airport.timeZone)) local",
        ]
        if let g = dep.gate { lines.append("Gate \(g)") }
        if let b = arr.baggageBelt { lines.append("Baggage belt \(b)") }
        return lines.joined(separator: "\n")
    }
}

/// Rows for one end of the flight: big code and time, then terminal/gate details.
private struct EndpointRows: View {
    let endpoint: FlightEndpoint
    let snapshot: FlightSnapshot
    let isDeparture: Bool
    let now: Date

    var body: some View {
        let e = endpoint
        let tz = e.airport.timeZone
        let tone = snapshot.status == .canceled ? Tone.canceled : Tone.punctuality(e.delayMinutes)

        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(e.airport.code).font(.largeTitle.weight(.bold)).fontDesign(.rounded)
                Text(e.airport.name).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.time(e.best, in: tz))
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(tone.color)
                if let scheduled = e.scheduled, let best = e.best, abs(best.timeIntervalSince(scheduled)) >= 60 {
                    Text(Fmt.time(scheduled, in: tz)).font(.footnote).strikethrough().foregroundStyle(.secondary)
                }
                Text([Fmt.delay(e.delayMinutes), Fmt.relative(e.best, now: now)].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(tone == .neutral ? .secondary : tone.color)
            }
        }
        .padding(.vertical, 4)

        LabeledContent("Terminal", value: e.terminal ?? "—")
        LabeledContent("Gate", value: e.gate ?? "—")
        if isDeparture, let desk = e.checkInDesk { LabeledContent("Check-in", value: desk) }
        if !isDeparture { LabeledContent("Baggage Belt", value: e.baggageBelt ?? "—") }
        if tz.identifier != TimeZone.current.identifier {
            LabeledContent("Local Time Zone", value: tz.abbreviation(for: e.best ?? now) ?? tz.identifier)
        }
    }
}

/// Standard form sheet for the user's own booking details.
private struct TicketEditor: View {
    @Bindable var flight: TrackedFlight
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Seat", text: $flight.seat).textInputAutocapitalization(.characters)
                    Picker("Cabin", selection: $flight.cabin) {
                        Text("None").tag("")
                        ForEach(["Economy", "Premium Economy", "Business", "First"], id: \.self) { Text($0).tag($0) }
                    }
                }
                Section {
                    TextField("Confirmation Code", text: $flight.confirmationCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                Section("Notes") {
                    TextField("Notes", text: $flight.notes, axis: .vertical).lineLimit(3...8)
                }
            }
            .navigationTitle("Ticket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
