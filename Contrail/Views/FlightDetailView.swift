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
    @Environment(AppState.self) private var appState
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    @State private var isRefreshing = false
    @State private var editingBooking = false
    @State private var confirmingDelete = false

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 20)) { ctx in
            ScrollView {
                VStack(spacing: CT.Space.m) {
                    topBar(s)
                    hero(s)
                    statusBar(s, now: ctx.date)
                    JourneyCard(snapshot: s, now: ctx.date, units: units)
                    if s.status.isAirborne || s.position != nil {
                        InFlightCard(snapshot: s, now: ctx.date, units: units)
                    }
                    TicketCard(flight: flight) { editingBooking = true }
                    TimesCard(snapshot: s)
                    AircraftCard(snapshot: s)
                    footer(now: ctx.date)
                }
                .padding(.horizontal, CT.Space.l)
                .padding(.bottom, CT.Space.xxl)
            }
        }
        .ctScreen()
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await refresh() }
        .sheet(isPresented: $editingBooking) { BookingEditor(flight: flight) }
        .confirmationDialog("Remove \(FlightNumber.display(s.number)) from your trips?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Remove flight", role: .destructive) {
                appState.selectedFlightKey = nil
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

    // MARK: Sections

    private func topBar(_ s: FlightSnapshot) -> some View {
        HStack(spacing: CT.Space.s) {
            IconButton(systemName: "chevron.left", label: "Back") { appState.selectedFlightKey = nil }
            Spacer()
            ShareLink(item: shareText(s)) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CT.Palette.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(CT.Palette.surfaceRaised, in: Circle())
            }
            .accessibilityLabel("Share flight")
            Menu {
                Button { Task { await refresh() } } label: { Label("Refresh now", systemImage: "arrow.clockwise") }
                Button { editingBooking = true } label: { Label("Edit ticket", systemImage: "ticket") }
                Divider()
                Button(role: .destructive) { confirmingDelete = true } label: { Label("Remove flight", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CT.Palette.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(CT.Palette.surfaceRaised, in: Circle())
            }
            .accessibilityLabel("More")
        }
        .padding(.top, CT.Space.l)
    }

    private func hero(_ s: FlightSnapshot) -> some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            HStack(spacing: CT.Space.m) {
                AirlineMark(code: s.airline.iata ?? String(FlightNumber.display(s.number).prefix(2)))
                VStack(alignment: .leading, spacing: 2) {
                    Overline(text: "\(FlightNumber.display(s.number)) · \(Fmt.day(s.departure.scheduled, in: s.departure.airport.timeZone))")
                    Text(s.airline.name.isEmpty ? "Flight" : s.airline.name)
                        .font(CT.Typography.caption)
                        .foregroundStyle(CT.Palette.textSecondary)
                }
                Spacer()
                StatusChip(snapshot: s)
            }
            Text("\(s.departure.airport.displayCity) → \(s.arrival.airport.displayCity)")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(CT.Palette.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, CT.Space.s)
    }

    private func statusBar(_ s: FlightSnapshot, now: Date) -> some View {
        let showArrivalGate = s.status.isAirborne || s.status == .arrived
        let gate = showArrivalGate ? s.arrival.gate : s.departure.gate
        let belt = s.status == .arrived ? s.arrival.baggageBelt : nil
        let tag: (String, String)? = belt.map { ("Belt", $0) } ?? gate.map { (showArrivalGate ? "Arr. gate" : "Gate", $0) }
        return StatusBar(message: statusMessage(s, now: now), tone: Tone.status(s), tag: tag)
    }

    private func statusMessage(_ s: FlightSnapshot, now: Date) -> String {
        switch s.status {
        case .canceled: return "This flight was canceled"
        case .diverted: return "Diverted to another airport"
        case .arrived: return "Landed \(Fmt.relative(s.arrival.runway ?? s.arrival.best, now: now))"
        case .boarding: return "Boarding now"
        case .gateClosed: return "Doors closing · leaves \(Fmt.relative(s.departure.best, now: now))"
        default:
            if s.status.isAirborne { return "Landing \(Fmt.relative(s.arrival.best, now: now))" }
            if let d = s.departure.delayMinutes, d >= 5 {
                return "Running \(Fmt.duration(Double(d) * 60)) late · leaves \(Fmt.relative(s.departure.best, now: now))"
            }
            return "On schedule · leaves \(Fmt.relative(s.departure.best, now: now))"
        }
    }

    private func footer(now: Date) -> some View {
        VStack(spacing: CT.Space.xs) {
            if isRefreshing {
                ProgressView().controlSize(.small)
            } else if let last = flight.lastRefreshed {
                Text("Updated \(Fmt.relative(last, now: now)) · \(ProviderFactory.current().displayName)")
            }
            if let err = flight.lastRefreshError {
                Text(err).foregroundStyle(CT.Palette.majorDelay).multilineTextAlignment(.center)
            }
        }
        .font(CT.Typography.caption)
        .foregroundStyle(CT.Palette.textTertiary)
        .padding(.top, CT.Space.s)
    }

    private func shareText(_ s: FlightSnapshot) -> String {
        let dep = s.departure, arr = s.arrival
        var lines = [
            "\(FlightNumber.display(s.number)) \(dep.airport.code) → \(arr.airport.code) · \(s.status.label)",
            "Leaves \(Fmt.day(dep.best, in: dep.airport.timeZone)) \(Fmt.time(dep.best, in: dep.airport.timeZone)) local",
            "Lands \(Fmt.time(arr.best, in: arr.airport.timeZone)) local",
        ]
        if let g = dep.gate { lines.append("Gate \(g)") }
        if let b = arr.baggageBelt { lines.append("Baggage belt \(b)") }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Cards

/// Departure and arrival side by side, joined by the progress line.
private struct JourneyCard: View {
    let snapshot: FlightSnapshot
    let now: Date
    let units: DistanceUnit

    var body: some View {
        let s = snapshot
        VStack(spacing: CT.Space.l) {
            HStack(alignment: .top) {
                column(s.departure, title: "Departs", alignment: .leading)
                Spacer()
                column(s.arrival, title: "Arrives", alignment: .trailing)
            }
            RouteProgress(fraction: s.progress(at: now), tone: Tone.status(s))
            HStack {
                if let d = s.blockDuration { label("clock", Fmt.duration(d)) }
                Spacer()
                if let km = s.resolvedDistanceKm { label("point.topleft.down.to.point.bottomright.curvepath", units.format(km: km)) }
            }
            Divider().overlay(CT.Palette.stroke)
            HStack(alignment: .top) {
                place(s.departure, alignment: .leading)
                Spacer()
                place(s.arrival, alignment: .trailing)
            }
        }
        .ctCard()
    }

    private func column(_ e: FlightEndpoint, title: String, alignment: HorizontalAlignment) -> some View {
        let tone = snapshot.status == .canceled ? Tone.canceled : Tone.punctuality(e.delayMinutes)
        return VStack(alignment: alignment, spacing: 2) {
            Overline(text: title)
            Text(e.airport.code).font(CT.Typography.code).foregroundStyle(CT.Palette.textPrimary)
            Text(Fmt.time(e.best, in: e.airport.timeZone)).font(CT.Typography.time).foregroundStyle(tone.color)
            if let scheduled = e.scheduled, let best = e.best, abs(best.timeIntervalSince(scheduled)) >= 60 {
                Text("Sched. \(Fmt.time(scheduled, in: e.airport.timeZone))")
                    .font(CT.Typography.caption)
                    .strikethrough()
                    .foregroundStyle(CT.Palette.textTertiary)
            }
            if let delay = Fmt.delay(e.delayMinutes) {
                Text(delay).font(CT.Typography.captionStrong).foregroundStyle(tone.color)
            }
            Text(Fmt.relative(e.best, now: now)).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
        }
    }

    private func place(_ e: FlightEndpoint, alignment: HorizontalAlignment) -> some View {
        let tz = e.airport.timeZone
        return VStack(alignment: alignment, spacing: 3) {
            Text(e.airport.name)
                .font(CT.Typography.captionStrong)
                .foregroundStyle(CT.Palette.textPrimary)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                .lineLimit(2)
            Text(e.terminalAndGate ?? "Gate pending")
                .font(CT.Typography.caption)
                .foregroundStyle(CT.Palette.textSecondary)
            if let desk = e.checkInDesk {
                Text("Check-in \(desk)").font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
            }
            if let belt = e.baggageBelt {
                Text("Belt \(belt)").font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
            }
            if tz.identifier != TimeZone.current.identifier {
                Text("Local \(tz.abbreviation(for: e.best ?? now) ?? tz.identifier)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(CT.Palette.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .top))
    }

    private func label(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(CT.Typography.captionStrong)
            .foregroundStyle(CT.Palette.textSecondary)
    }
}

private struct InFlightCard: View {
    let snapshot: FlightSnapshot
    let now: Date
    let units: DistanceUnit

    var body: some View {
        let s = snapshot
        let progress = s.progress(at: now)
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "Live", icon: "dot.radiowaves.left.and.right") {
                Text(progress.formatted(.percent.precision(.fractionLength(0))))
                    .font(CT.Typography.captionStrong)
                    .foregroundStyle(CT.Palette.brand)
            }
            HStack {
                if let km = s.resolvedDistanceKm {
                    Metric(label: "Flown", value: units.format(km: km * progress))
                    Metric(label: "To go", value: units.format(km: km * (1 - progress)))
                }
                if let end = s.arrival.runway ?? s.arrival.best {
                    Metric(label: "Time left", value: Fmt.duration(max(0, end.timeIntervalSince(now))))
                }
            }
            if let p = s.position {
                HStack {
                    Metric(label: "Altitude", value: p.altitudeFeet.map { "\(Int($0).formatted()) ft" } ?? "—")
                    Metric(label: "Speed", value: p.groundSpeedKnots.map { "\(Int($0)) kt" } ?? "—")
                    Metric(label: "Track", value: p.headingDegrees.map { "\(Int($0))°" } ?? "—")
                }
            } else {
                Text("Position estimated from the schedule.")
                    .font(CT.Typography.caption)
                    .foregroundStyle(CT.Palette.textSecondary)
            }
        }
        .ctCard()
    }
}

/// The user's own booking details, styled as a ticket stub.
private struct TicketCard: View {
    let flight: TrackedFlight
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: CT.Space.m) {
                CardHeader(title: "Your ticket", icon: "ticket.fill") {
                    Text(hasDetails ? "Edit" : "Add").font(CT.Typography.captionStrong).foregroundStyle(CT.Palette.brand)
                }
                HStack(spacing: CT.Space.s) {
                    InfoTag(label: "Seat", value: flight.seat.isEmpty ? "—" : flight.seat)
                    InfoTag(label: "Cabin", value: flight.cabin.isEmpty ? "—" : flight.cabin)
                    InfoTag(label: "Booking", value: flight.confirmationCode.isEmpty ? "—" : flight.confirmationCode)
                    Spacer(minLength: 0)
                }
                if !flight.notes.isEmpty {
                    Text(flight.notes).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
                }
            }
            .ctCard()
        }
        .buttonStyle(.plain)
    }

    private var hasDetails: Bool { !(flight.seat + flight.cabin + flight.confirmationCode + flight.notes).isEmpty }
}

private struct TimesCard: View {
    let snapshot: FlightSnapshot

    var body: some View {
        let d = snapshot.departure, a = snapshot.arrival
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "Timeline", icon: "clock.fill")
            VStack(spacing: 0) {
                step("Pushback", d.scheduled, d.revised ?? d.predicted, d.airport.timeZone, done: snapshot.status.isAirborne || snapshot.status == .arrived)
                step("Wheels up", nil, d.runway, d.airport.timeZone, done: snapshot.status.isAirborne || snapshot.status == .arrived)
                step("Touchdown", nil, a.runway, a.airport.timeZone, done: snapshot.status == .arrived)
                step("At gate", a.scheduled, a.revised ?? a.predicted, a.airport.timeZone, done: snapshot.status == .arrived, last: true)
            }
        }
        .ctCard()
    }

    private func step(_ title: String, _ scheduled: Date?, _ actual: Date?, _ tz: TimeZone, done: Bool, last: Bool = false) -> some View {
        HStack(alignment: .top, spacing: CT.Space.m) {
            VStack(spacing: 0) {
                Circle()
                    .fill(done ? CT.Palette.brand : CT.Palette.surfaceRaised)
                    .overlay(Circle().stroke(CT.Palette.brand, lineWidth: 1.5))
                    .frame(width: 11, height: 11)
                    .padding(.top, 4)
                if !last {
                    Rectangle().fill(done ? CT.Palette.brand : CT.Palette.stroke).frame(width: 2).frame(minHeight: 26)
                }
            }
            Text(title).font(CT.Typography.body).foregroundStyle(CT.Palette.textPrimary)
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(actual.map { Fmt.time($0, in: tz) } ?? "—")
                    .font(CT.Typography.timeSmall)
                    .foregroundStyle(CT.Palette.textPrimary)
                if let scheduled {
                    Text("sched. \(Fmt.time(scheduled, in: tz))")
                        .font(CT.Typography.caption)
                        .foregroundStyle(CT.Palette.textTertiary)
                }
            }
            .padding(.bottom, last ? 0 : CT.Space.s)
        }
    }
}

private struct AircraftCard: View {
    let snapshot: FlightSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "Aircraft", icon: "airplane")
            HStack {
                Metric(label: "Type", value: snapshot.aircraftModel ?? "—")
                Metric(label: "Tail", value: snapshot.registration ?? "—")
                Metric(label: "Callsign", value: snapshot.callSign ?? "—")
            }
            if snapshot.isCodeshare {
                Text("Codeshare: another airline operates this flight.")
                    .font(CT.Typography.caption)
                    .foregroundStyle(CT.Palette.textSecondary)
            }
        }
        .ctCard()
    }
}

// MARK: - Booking modal

private struct BookingEditor: View {
    @Bindable var flight: TrackedFlight
    @Environment(\.dismiss) private var dismiss
    private let cabins = ["Economy", "Premium", "Business", "First"]

    var body: some View {
        VStack(spacing: 0) {
            ModalHeader(title: "Your ticket", subtitle: "Only stored on this device") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: CT.Space.l) {
                    field("Seat", text: $flight.seat, placeholder: "14C")
                    VStack(alignment: .leading, spacing: CT.Space.s) {
                        Overline(text: "Cabin")
                        HStack {
                            ForEach(cabins, id: \.self) { cabin in
                                ChoiceChip(title: cabin, selected: flight.cabin == cabin) {
                                    flight.cabin = flight.cabin == cabin ? "" : cabin
                                }
                            }
                        }
                    }
                    field("Booking code", text: $flight.confirmationCode, placeholder: "ABC123")
                    VStack(alignment: .leading, spacing: CT.Space.s) {
                        Overline(text: "Notes")
                        TextField("Lounge, meal, connection…", text: $flight.notes, axis: .vertical)
                            .lineLimit(3...6)
                            .ctInputField()
                    }
                    Button("Done") { dismiss() }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.top, CT.Space.s)
                }
                .padding(CT.Space.l + 4)
            }
        }
        .ctModal(detents: [.medium, .large])
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: CT.Space.s) {
            Overline(text: title)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(CT.Typography.headline)
                .ctInputField()
        }
    }
}

extension View {
    /// Filled text input used inside modals.
    func ctInputField() -> some View {
        padding(.horizontal, CT.Space.l)
            .padding(.vertical, CT.Space.m)
            .background(CT.Palette.surface, in: RoundedRectangle(cornerRadius: CT.Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CT.Radius.control, style: .continuous).stroke(CT.Palette.stroke, lineWidth: 0.5))
    }
}
