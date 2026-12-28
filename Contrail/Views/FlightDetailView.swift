//
//  FlightDetailView.swift
//  Contrail
//
//  A flight's page: status banner, departure and arrival, booking, leave
//  planner, detailed times, airline, route history, on-time record, the
//  plane and its inbound leg, airport conditions and notes.
//

import SwiftUI
import SwiftData
import UIKit

struct FlightDetailView: View {
    @Bindable var flight: TrackedFlight
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles
    @Query(sort: \TrackedFlight.departureDate) private var allFlights: [TrackedFlight]

    @State private var isRefreshing = false
    @State private var confirmingDelete = false
    @State private var editingField: EditField?
    @State private var copied = false
    @State private var planningLeave = false

    @State private var aircraft: AircraftDetails?
    @State private var inbound: InboundLeg?
    @State private var record: PunctualityRecord?
    @State private var depConditions: AirportConditions?
    @State private var arrConditions: AirportConditions?
    @State private var depWeather: Weather?
    @State private var arrWeather: Weather?
    @State private var insightError: String?

    enum EditField: String, Identifiable { case booking, seat; var id: String { rawValue } }

    var body: some View {
        let s = flight.snapshot
        TimelineView(.periodic(from: .now, by: 20)) { ctx in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    banner(s, now: ctx.date)
                    endpoint(s, isDeparture: true, now: ctx.date)
                    routeDivider(s)
                    endpoint(s, isDeparture: false, now: ctx.date)
                    bookingCards
                    leaveCard(s)
                    goodToKnow(s)
                    planeCard(s, now: ctx.date)
                    timesCard(s)
                    airlineCard(s)
                    routeHistoryCard(s)
                    updatesCard(s, now: ctx.date)
                    notesCard
                    footer(now: ctx.date)
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Remove Flight", systemImage: "trash").frame(maxWidth: .infinity)
                    }
                    .padding(.vertical, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .safeAreaInset(edge: .top, spacing: 0) { header(s) }
            .contrailBackground()
        }
        .toolbar(.hidden, for: .navigationBar)
        .expandsSheet()
        .refreshable { await refresh(); await loadInsights() }
        .sheet(isPresented: $planningLeave) { LeavePlannerView(snapshot: s, flightKey: flight.key).contrailSheetBackground() }
        .sheet(item: $editingField) { field in
            BookingDetailsView(flight: flight, focusSeat: field == .seat).contrailSheetBackground()
        }
        .confirmationDialog("Remove \(FlightNumber.display(s.number))?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Remove Flight", role: .destructive) {
                dismiss()
                FlightAlerts.cancelReminders(for: flight.key)
                context.delete(flight)
            }
        }
        .task(id: flight.key) {
            let provider = ProviderFactory.current()
            if FlightRefresher.needsRefresh(flight, providerIsLive: !(provider is SimulatedFlightProvider)) {
                await refresh()
            }
            await loadInsights()
        }
    }

    // MARK: Data

    private func refresh() async {
        isRefreshing = true
        await FlightRefresher.refresh(flight, using: ProviderFactory.current())
        isRefreshing = false
    }

    /// Weather always (free); AeroDataBox extras only with live data on. Cached.
    private func loadInsights() async {
        let s = flight.snapshot
        let insights = FlightInsights.shared
        depWeather = try? await insights.weather(s.departure.airport)
        arrWeather = try? await insights.weather(s.arrival.airport)
        guard ProviderFactory.isLive else { return }
        do {
            if let reg = s.registration { aircraft = try await insights.aircraft(registration: reg) }
            if !s.status.isFinal { inbound = try await insights.inbound(for: s) }
            record = try await insights.punctuality(number: s.number, originICAO: s.departure.airport.icao)
            if let icao = s.departure.airport.icao { depConditions = try await insights.conditions(icao: icao) }
            if let icao = s.arrival.airport.icao { arrConditions = try await insights.conditions(icao: icao) }
            insightError = nil
        } catch {
            insightError = error.localizedDescription
        }
    }

    // MARK: Header & banner

    private func header(_ s: FlightSnapshot) -> some View {
        HStack(spacing: 16) {
            AirlineLogo(code: s.airlineCode, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(FlightNumber.display(s.number)) · \(dayLabel(s))".uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("\(s.departure.airport.displayCity) to \(s.arrival.airport.displayCity)")
                    .font(.title3.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            Menu {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await refresh(); await loadInsights() } }
                ShareLink(item: shareText(s)) { Label("Share", systemImage: "square.and.arrow.up") }
                Divider()
                Button("Remove Flight", systemImage: "trash", role: .destructive) { confirmingDelete = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .glassCircle()
            }
            .accessibilityLabel("More")
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .glassCircle()
            }
            .accessibilityLabel("Close")
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .contrailBackground()
        .overlay(alignment: .bottom) { Divider() }
    }

    private func banner(_ s: FlightSnapshot, now: Date) -> some View {
        let done = s.status == .arrived && !flight.notBoarded
        let tone = done ? Tone.punctuality(s.arrival.actualDelayMinutes) : Tone.status(s)
        let color: Color = flight.notBoarded && s.status != .canceled ? .orange
            : done && s.arrival.actualDelayMinutes == nil ? .secondary
            : tone == .neutral ? .green : tone.color
        let (title, detail) = bannerText(s, now: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            if let detail { Text(detail).font(.subheadline.weight(.medium)).opacity(0.85) }
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(color.opacity(0.35)))
        .padding(.top, 14)
    }

    private func bannerText(_ s: FlightSnapshot, now: Date) -> (String, String?) {
        let inboundLine: String? = inbound.map { leg in
            if leg.status == .arrived { return "Your plane is already here from \(leg.from.displayCity)" }
            if leg.status.isAirborne { return "Your plane is on its way from \(leg.from.displayCity)" }
            if let d = leg.delayMinutes, d >= 15 { return "Your plane's previous flight is \(Fmt.duration(Double(d) * 60)) late" }
            return "Your plane comes in from \(leg.from.displayCity) first"
        }
        if flight.notBoarded && s.status != .canceled {
            return ("Not Boarded", ["The flight went without you", totalLine(s)].compactMap { $0 }.joined(separator: " · "))
        }
        switch s.status {
        case .canceled: return ("Canceled", "Check with the airline for rebooking options")
        case .diverted: return ("Diverted", totalLine(s))
        case .arrived:
            // "Arrived 1h 44m Late" / "Arrived 13m Early" / "Arrived On Time";
            // just "Arrived" when only the schedule is known.
            let title: String = switch s.arrival.actualDelayMinutes {
            case nil: "Arrived"
            case let m? where m >= 5: "Arrived \(Fmt.duration(Double(m) * 60)) Late"
            case let m? where m <= -5: "Arrived \(Fmt.duration(Double(-m) * 60)) Early"
            default: "Arrived On Time"
            }
            // Bags only matter just after landing.
            let landed = s.arrival.runway ?? s.arrival.best
            let bags = landed.map { now.timeIntervalSince($0) < 3 * 3600 } == true ? s.arrival.baggageBelt.map { "Bags at belt \($0)" } : nil
            let detail = [totalLine(s), bags].compactMap { $0 }.joined(separator: " · ")
            return (title, detail.isEmpty ? nil : detail)
        case .boarding: return ("Boarding now", s.departure.gate.map { "Gate \($0)" })
        case .gateClosed: return ("Gate closed", nil)
        default:
            if s.status.isAirborne {
                return ("In the air · lands \(Fmt.relative(s.arrival.runway ?? s.arrival.best, now: now))",
                        s.arrival.gate.map { "Arriving at gate \($0)" })
            }
            if let d = s.departure.delayMinutes, d >= 5 {
                return ("Delayed \(Fmt.duration(Double(d) * 60)) · leaves \(Fmt.relative(s.departure.best, now: now))", inboundLine)
            }
            return ("Leaves the gate \(Fmt.relative(s.departure.best, now: now))", inboundLine)
        }
    }

    /// "Total 14h 47m • 10.557 km": gate to gate, actual times when known.
    private func totalLine(_ s: FlightSnapshot) -> String? {
        let dep = s.departure.revised ?? s.departure.scheduled, arr = s.arrival.revised ?? s.arrival.scheduled
        let time = (dep != nil && arr != nil && arr! > dep!) ? Fmt.duration(arr!.timeIntervalSince(dep!)) : nil
        let distance = s.resolvedDistanceKm.map { units.format(km: $0) }
        let parts = [time, distance].compactMap { $0 }
        return parts.isEmpty ? nil : "Total " + parts.joined(separator: " • ")
    }

    // MARK: Departure / arrival

    private func endpoint(_ s: FlightSnapshot, isDeparture: Bool, now: Date) -> some View {
        let e = isDeparture ? s.departure : s.arrival
        let tz = e.airport.timeZone
        // A finished flight with only its schedule: no punctuality to show.
        let scheduleOnly = s.status.isFinal && e.actualDelayMinutes == nil
        let tone = s.status == .canceled ? Tone.canceled : Tone.punctuality(e.delayMinutes)
        let timeColor: Color = e.best == nil || scheduleOnly ? .secondary : (tone == .neutral ? .green : tone.color)
        let verb = isDeparture ? (s.status.isAirborne || s.status.isFinal ? "Departed" : "Departs")
                               : (s.status == .arrived ? "Arrived" : "Arrives")

        return VStack(alignment: .leading, spacing: 6) {
            Button { appState.openAirport(e.airport) } label: {
                HStack(spacing: 8) {
                    DirectionBadge(isDeparture: isDeparture, tint: .primary)
                    Text("\(e.airport.code) · \(e.airport.name)").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            HStack(alignment: .center) {
                Text(Fmt.time(e.best, in: tz))
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(timeColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    // After the flight, empty chips ("--") are just noise.
                    let over = s.status.isFinal
                    HStack(spacing: 8) {
                        if isDeparture {
                            if !over || e.gate != nil { InfoChip(symbol: "arrow.up.right", value: e.gate) }
                        } else {
                            if !over || e.baggageBelt != nil { InfoChip(symbol: "suitcase.cart.fill", value: e.baggageBelt) }
                            if !over || e.gate != nil { InfoChip(value: e.gate) }
                        }
                    }
                    if let t = e.terminal { Text("Terminal \(t)").font(.subheadline).foregroundStyle(.secondary) }
                }
            }

            HStack(spacing: 6) {
                Text(scheduleOnly ? "Scheduled time" : punctualityLabel(e, status: s.status)).foregroundStyle(timeColor)
                Text("·").foregroundStyle(.secondary)
                Text("\(verb) \(when(e.runway ?? e.best, in: tz, now: now))").foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))

            if let sched = e.scheduled, let best = e.best, abs(best.timeIntervalSince(sched)) >= 60 {
                Text("Planned \(Fmt.time(sched, in: tz))").font(.subheadline).strikethrough().foregroundStyle(.secondary)
            }
        }
        .padding(.top, 8)
    }

    /// "2h ago" / "in 3h" when close; the date once it's more than two days away.
    private func when(_ date: Date?, in tz: TimeZone, now: Date) -> String {
        guard let date else { return "" }
        if abs(date.timeIntervalSince(now)) < 2 * 86_400 { return Fmt.relative(date, now: now) }
        let f = DateFormatter()
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate(Calendar.current.isDate(date, equalTo: now, toGranularity: .year) ? "EEE d MMM" : "d MMM yyyy")
        return "on " + f.string(from: date)
    }

    private func punctualityLabel(_ e: FlightEndpoint, status: FlightStatus) -> String {
        if status == .canceled { return "Canceled" }
        guard let d = e.delayMinutes else { return e.best == nil ? "No time yet" : "Scheduled" }
        if d <= -5 { return "\(Fmt.duration(Double(-d) * 60)) early" }
        if d < 5 { return "On time" }
        return "\(Fmt.duration(Double(d) * 60)) late"
    }

    private func routeDivider(_ s: FlightSnapshot) -> some View {
        HStack(spacing: 10) {
            Label([s.blockDuration.map(Fmt.duration), s.resolvedDistanceKm.map { units.format(km: $0) }]
                    .compactMap { $0 }.joined(separator: " · "), systemImage: "clock")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .fixedSize()
            Rectangle().fill(Color(.separator)).frame(height: 1)
        }
        .padding(.vertical, 4)
    }

    // MARK: Booking & leave

    private var bookingCards: some View {
        HStack(alignment: .top, spacing: 14) {
            Button { editingField = .booking } label: {
                Card(padding: 14) {
                    HStack {
                        Image(systemName: "ticket.fill").font(.body)
                        Spacer()
                        let empty = flight.confirmationCode.isEmpty
                        Button(empty ? "PASTE" : (copied ? "COPIED" : "COPY")) {
                            if empty {
                                if let p = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                                   !p.isEmpty, p.count <= 12 {
                                    flight.confirmationCode = p.uppercased()
                                }
                            } else {
                                UIPasteboard.general.string = flight.confirmationCode
                                copied = true
                                Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
                    }
                    .frame(height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(flight.confirmationCode.isEmpty ? "Add Code" : flight.confirmationCode)
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Text("Booking Code").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Button { editingField = .seat } label: {
                Card(padding: 14) {
                    Image(systemName: BookingOptions.seatSymbol(flight.seatType)).font(.body).frame(height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(flight.seat.isEmpty ? "Add Seat" : "Seat \(flight.seat)")
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Text(seatSubtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
    }

    private var seatSubtitle: String {
        let parts = [flight.seatType, flight.cabin == "First" ? "First Class" : flight.cabin].filter { !$0.isEmpty }
        return parts.isEmpty ? (flight.seat.isEmpty ? "Tap to Add" : "Tap to Edit") : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func leaveCard(_ s: FlightSnapshot) -> some View {
        if !s.status.isFinal, !s.status.isAirborne {
            Button { planningLeave = true } label: {
                Card {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "figure.walk.departure").font(.title3)
                            Text("Leave for the Airport").font(.headline)
                            Text("Travel time and when to head out").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ZStack {
                            Circle().fill(Color.accentColor.opacity(0.25)).frame(width: 46, height: 46)
                            ThemedPlane(size: 26, heading: 90)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Times in detail

    private func timesCard(_ s: FlightSnapshot) -> some View {
        let d = s.departure, a = s.arrival
        let dtz = d.airport.timeZone, atz = a.airport.timeZone
        let taxiOut = d.runway.flatMap { r in (d.revised ?? d.scheduled).map { r.timeIntervalSince($0) } }
        let taxiIn = a.runway.flatMap { r in (a.revised ?? a.scheduled).map { $0.timeIntervalSince(r) } }
        let airTime = d.runway.flatMap { t in a.runway.map { $0.timeIntervalSince(t) } }
        let plannedTotal = d.scheduled.flatMap { t in a.scheduled.map { $0.timeIntervalSince(t) } }
        let latestTotal = d.best.flatMap { t in a.best.map { $0.timeIntervalSince(t) } }
        let departed = s.status.isAirborne || s.status.isFinal

        return Card(title: "Times in Detail", subtitle: "Planned and latest, local to each airport") {
            groupLabel("Departure")
            timeRow("Leaves gate", d.scheduled.map { Fmt.time($0, in: dtz) }, latestLabel(d, final: departed),
                    (d.revised ?? d.predicted).map { Fmt.time($0, in: dtz) }, punctualityColor(d.delayMinutes))
            if let taxiOut, taxiOut > 0 { timeRow("Taxi out", nil, "Actual", Fmt.duration(taxiOut), .primary) }
            if let r = d.runway { timeRow("Takeoff", nil, departed ? "Actual" : "Estimated", Fmt.time(r, in: dtz), .primary) }
            Divider()
            groupLabel("Arrival")
            if let r = a.runway { timeRow("Landing", nil, s.status == .arrived ? "Actual" : "Estimated", Fmt.time(r, in: atz), .primary) }
            if let taxiIn, taxiIn > 0 { timeRow("Taxi in", nil, "Actual", Fmt.duration(taxiIn), .primary) }
            timeRow("Reaches gate", a.scheduled.map { Fmt.time($0, in: atz) }, latestLabel(a, final: s.status == .arrived),
                    (a.revised ?? a.predicted).map { Fmt.time($0, in: atz) }, punctualityColor(a.delayMinutes))
            Divider()
            groupLabel("Totals")
            if let airTime { timeRow("In the air", nil, "Actual", Fmt.duration(airTime), .primary) }
            timeRow("Gate to gate", plannedTotal.map(Fmt.duration), "Latest", latestTotal.map(Fmt.duration),
                    (latestTotal ?? 0) > (plannedTotal ?? .infinity) + 300 ? .orange : .green)
        }
    }

    private func punctualityColor(_ minutes: Int?) -> Color {
        let t = Tone.punctuality(minutes)
        return t == .neutral ? .green : t.color
    }

    private func latestLabel(_ e: FlightEndpoint, final: Bool) -> String {
        if final { return "Actual" }
        return e.revised == nil && e.predicted != nil ? "Predicted" : "Estimated"
    }

    private func groupLabel(_ text: String) -> some View {
        Text(text.uppercased()).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
    }

    private func timeRow(_ title: String, _ planned: String?, _ latestTitle: String, _ latest: String?, _ color: Color) -> some View {
        HStack(alignment: .center) {
            Text(title).font(.subheadline.weight(.medium))
            Spacer()
            timeColumn("Planned", planned ?? "—", .primary)
            timeColumn(latestTitle, latest ?? "—", latest == nil ? .secondary : color)
        }
    }

    private func timeColumn(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(color)
        }
        .frame(width: 80, alignment: .leading)
    }

    // MARK: Airline, route history

    private func airlineCard(_ s: FlightSnapshot) -> some View {
        let entry = s.airline.iata.flatMap(Directory.airline(iata:))
        let contacts = AirlineContacts.forAirline(entry?.iata ?? s.airlineCode)
        return Card {
            HStack(spacing: 14) {
                AirlineLogo(code: s.airlineCode, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry?.name ?? (s.airline.name.isEmpty ? s.airlineCode : s.airline.name)).font(.title3.weight(.bold))
                    if let alliance = entry?.alliance { Text(alliance).font(.subheadline.weight(.medium)).foregroundStyle(.secondary) }
                }
            }
            let links = contactLinks(entry: entry, contacts: contacts)
            if !links.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(links, id: \.kind) { link in
                        Link(destination: link.url) {
                            Text(link.title)
                                .font(.subheadline.weight(.regular))
                                .tracking(0.5)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            HStack(alignment: .top) {
                codeColumn("ATC Callsign", contacts?.callsign?.capitalized ?? s.callSign ?? "—")
                codeColumn("ICAO", s.airline.icao ?? entry?.icao ?? "—")
                codeColumn("IATA", s.airline.iata ?? "—")
            }
        }
    }

    private struct ContactLink { let kind: String; let title: String; let url: URL }

    private func contactLinks(entry: AirlineEntry?, contacts: AirlineContacts?) -> [ContactLink] {
        var out: [ContactLink] = []
        if let url = entry?.website ?? contacts?.website.flatMap({ URL(string: $0) }) {
            out.append(.init(kind: "web", title: "WEBSITE", url: url))
        }
        if let phone = contacts?.phone, let url = URL(string: "tel:" + phone.filter { $0.isNumber || $0 == "+" }) {
            out.append(.init(kind: "phone", title: "PHONE", url: url))
        } else if let name = entry?.name,
                  let q = "\(name) customer service phone number".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://duckduckgo.com/?q=\(q)") {
            // No verified number: look it up instead of guessing one.
            out.append(.init(kind: "phone", title: "PHONE", url: url))
        }
        if let x = contacts?.x, let url = URL(string: "https://x.com/\(x)") {
            out.append(.init(kind: "x", title: "TWITTER", url: url))
        }
        if let ig = contacts?.instagram, let url = URL(string: "https://www.instagram.com/\(ig)") {
            out.append(.init(kind: "instagram", title: "INSTAGRAM", url: url))
        }
        return out
    }

    private func codeColumn(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func routeHistoryCard(_ s: FlightSnapshot) -> some View {
        let dep = s.departure.airport.code, arr = s.arrival.airport.code
        let past = allFlights.filter {
            $0.key != flight.key && $0.isPast() && $0.snapshot.status != .canceled
                && $0.snapshot.departure.airport.code == dep && $0.snapshot.arrival.airport.code == arr
        }
        let km = past.compactMap { $0.snapshot.resolvedDistanceKm }.reduce(0, +)
        let time = past.compactMap { $0.snapshot.blockDuration }.reduce(0, +)
        return Card(title: "Your Trips on This Route", subtitle: "\(dep) → \(arr)") {
            HStack {
                StatColumn(title: "Flights", symbol: "airplane", value: "\(past.count)")
                StatColumn(title: "Distance", symbol: "arrow.left.and.right", value: units.format(km: km, compact: true))
                StatColumn(title: "In the Air", symbol: "clock", value: Fmt.duration(time))
            }
            Text(past.isEmpty ? "First time on this route" : "Last flown \(Fmt.day(past.last?.departureDate, in: s.departure.airport.timeZone))")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    // MARK: Pro: on-time record, the plane

    private func recordCard(_ s: FlightSnapshot) -> some View {
        Card(title: "On-Time Record", subtitle: "How \(FlightNumber.display(s.number)) has done lately", accessory: { ProTag() }) {
            ProGate(pitch: "See how often this flight runs late, and by how much.") {
                if let record {
                    HStack {
                        StatColumn(title: "Late", symbol: "clock.badge.exclamationmark",
                                   value: record.lateShare.formatted(.percent.precision(.fractionLength(0))))
                        StatColumn(title: "Typical", symbol: "stopwatch",
                                   value: record.medianDelayMinutes.map { Fmt.duration(Double(max(0, $0)) * 60) } ?? "—")
                        StatColumn(title: "Flights", symbol: "airplane", value: "\(record.observed)")
                    }
                    VStack(spacing: 10) {
                        ForEach(record.buckets, id: \.label) { b in
                            HStack(spacing: 12) {
                                Text(b.label).font(.subheadline.weight(.medium)).frame(width: 116, alignment: .leading)
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color(.tertiarySystemFill))
                                        Capsule().fill(bucketColor(b.tone)).frame(width: max(b.share > 0 ? 8 : 0, g.size.width * b.share))
                                    }
                                }
                                .frame(height: 14)
                                Text(b.share.formatted(.percent.precision(.fractionLength(0))))
                                    .font(.subheadline.weight(.medium)).monospacedDigit().frame(width: 44, alignment: .trailing)
                            }
                        }
                    }
                } else {
                    insightPlaceholder("Not enough recent flights to build a record.")
                }
            }
        }
    }

    private func bucketColor(_ tone: Int) -> Color { [Color.teal, .green, .yellow, .orange, .red][min(4, tone)] }

    private func planeCard(_ s: FlightSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your Plane").font(.title3.weight(.bold))
                    let line = [aircraft?.model ?? s.aircraftModel, s.registration].compactMap { $0 }.joined(separator: " · ")
                    if !line.isEmpty { Text(line).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.75)) }
                    if let a = aircraft, let first = a.firstFlight {
                        Text("In service since \(first.formatted(.dateTime.month(.abbreviated).year()))\(a.ageYears.map { " · \(Int($0.rounded())) years old" } ?? "")")
                            .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                Spacer()
                ProTag()
            }
            ProGate(pitch: "See the plane's age and where it's flying in from before your flight.") {
                LiveryImage(airline: s.airline.iata ?? s.airlineCode, aircraft: aircraft?.model ?? s.aircraftModel)
                    .padding(.vertical, 4)
                if let inbound {
                    inboundTimeline(s, inbound)
                } else {
                    insightPlaceholder(planeMessage(s))
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(20)
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.05, green: 0.07, blue: 0.22), Color(red: 0.02, green: 0.02, blue: 0.08)],
                               startPoint: .top, endPoint: .bottom)
                StarField()
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(.separator)))
    }

    private func inboundTimeline(_ s: FlightSnapshot, _ leg: InboundLeg) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(leg.status == .arrived ? "Plane is at \(leg.to.code)"
                  : leg.status.isAirborne ? "Plane is flying to \(leg.to.code)" : "Plane is at \(leg.from.code)",
                  systemImage: "airplane.arrival")
                .font(.headline)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(leg.from.displayCity) to \(leg.to.displayCity) · \(FlightNumber.display(leg.number))").font(.headline)
                HStack {
                    Text("\(leg.status == .arrived ? "Arrived" : "Arrives") \(Fmt.time(leg.bestArrival, in: leg.to.timeZone))")
                    Spacer()
                    if let d = leg.delayMinutes {
                        Text(d <= -5 ? "\(Fmt.duration(Double(-d) * 60)) early" : d < 5 ? "On time" : "\(Fmt.duration(Double(d) * 60)) late")
                            .foregroundStyle(punctualityColor(d))
                    }
                }
                .font(.body.weight(.medium))
            }
            .padding(14)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text("Then your flight: \(s.departure.airport.code) → \(s.arrival.airport.code) at \(Fmt.time(s.departure.best, in: s.departure.airport.timeZone))")
                .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.7))
        }
    }

    // MARK: Airports right now

    private func goodToKnow(_ s: FlightSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Good to Know").font(.title3.weight(.bold)).padding(.top, 8)
            weatherCard("Departure Weather", airport: s.departure.airport, weather: depWeather)
            weatherCard("Arrival Weather", airport: s.arrival.airport, weather: arrWeather)
            if let change = timeZoneChange(s) {
                Card {
                    HStack(spacing: 16) {
                        Image(systemName: "clock.arrow.2.circlepath").font(.title3).frame(width: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(change.title).font(.headline)
                            Text(change.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            arrivalForecast(s)
            recordCard(s)
            airportConditions(s.departure.airport, conditions: depConditions, weather: nil, isDeparture: true)
        }
    }

    private func weatherCard(_ title: String, airport: AirportInfo, weather: Weather?) -> some View {
        Card {
            HStack(spacing: 16) {
                Image(systemName: weather?.symbol ?? "cloud")
                    .symbolRenderingMode(.multicolor)
                    .font(.title3).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(weather.map { "\(Int($0.temperatureC.rounded()))°C and \($0.summary.lowercased()) in \(airport.displayCity)" }
                         ?? "Weather for \(airport.displayCity) isn't available yet")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// When the plane should reach the gate, and how arrivals are going there.
    private func arrivalForecast(_ s: FlightSnapshot) -> some View {
        let arr = s.arrival, tz = arr.airport.timeZone
        let delay = arr.delayMinutes ?? 0
        let color: Color = s.status == .canceled ? .red : delay >= 15 ? .red : delay >= 5 ? .orange : .green
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image(systemName: "airplane.arrival").font(.title3).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Arrival Forecast").font(.headline)
                    if s.status == .canceled {
                        Text("This flight was canceled").font(.subheadline).foregroundStyle(.red)
                    } else {
                        (Text(Fmt.time(arr.best, in: tz)).foregroundStyle(color).bold()
                         + Text(" at the gate · \(punctualityLabel(arr, status: s.status).lowercased())").foregroundStyle(.secondary))
                            .font(.subheadline)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            Divider()
            Button { appState.openAirport(arr.airport) } label: {
                HStack(spacing: 16) {
                    Image(systemName: "chart.bar.fill").font(.title3).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Arrivals at \(arr.airport.code)").font(.headline)
                        Text(delayLine(arrConditions?.arrivalMedianDelayMinutes, isDeparture: false))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .buttonStyle(.plain)
        }
        .background(Color(.secondarySystemBackground).opacity(0.35), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(.separator)))
    }

    private func airportConditions(_ airport: AirportInfo, conditions: AirportConditions?, weather: Weather?, isDeparture: Bool) -> some View {
        let delay = isDeparture ? conditions?.departureMedianDelayMinutes : conditions?.arrivalMedianDelayMinutes
        let trouble = (delay ?? 0) >= 30 || (conditions?.delayIndex ?? 0) >= 3 || weather?.isDisruptive == true
        let minor = (delay ?? 0) >= 15
        let dot: Color = trouble ? .red : minor ? .orange : .green
        return VStack(spacing: 0) {
            Button { appState.openAirport(airport) } label: {
                HStack {
                    Circle().fill(dot).frame(width: 10, height: 10).padding(4).background(dot.opacity(0.2), in: Circle())
                    Text(airport.code).font(.headline)
                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                    Spacer()
                    Text(trouble ? "Disruptions" : minor ? "Some delays" : "Running smoothly").foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            Divider()
            conditionRow(symbol: isDeparture ? "airplane.departure" : "airplane.arrival", multicolor: false,
                         title: isDeparture ? "Departures" : "Arrivals", detail: delayLine(delay, isDeparture: isDeparture))
            if let weather {
                Divider()
                conditionRow(symbol: weather.symbol, multicolor: true, title: "Weather in \(airport.displayCity)",
                             detail: "\(Int(weather.temperatureC.rounded()))°C, \(weather.summary.lowercased())")
            }
        }
        .background(Color(.secondarySystemBackground).opacity(0.35), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(.separator)))
    }

    private func conditionRow(symbol: String, multicolor: Bool, title: String, detail: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .symbolRenderingMode(multicolor ? .multicolor : .monochrome)
                .font(.title3)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private func delayLine(_ minutes: Int?, isDeparture: Bool) -> String {
        guard ProviderFactory.isLive else { return "Live delay data needs AeroDataBox" }
        guard let minutes else { return "No delay data right now" }
        if minutes < 5 { return isDeparture ? "Flights are leaving on time" : "Flights are landing on time" }
        return "\(isDeparture ? "Departures" : "Arrivals") are running about \(Fmt.duration(Double(minutes) * 60)) late"
    }

    private func timeZoneChange(_ s: FlightSnapshot) -> (title: String, detail: String)? {
        let at = s.departure.best ?? .now
        let diff = s.arrival.airport.timeZone.secondsFromGMT(for: at) - s.departure.airport.timeZone.secondsFromGMT(for: at)
        guard diff != 0, let arrival = s.arrival.best else { return nil }
        let hours = Double(diff) / 3600
        let h = hours.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(abs(hours))) : String(format: "%.1f", abs(hours))
        return ("Clocks go \(hours > 0 ? "forward" : "back") \(h) hour\(abs(hours) == 1 ? "" : "s")",
                "Landing at \(Fmt.time(arrival, in: s.arrival.airport.timeZone)) local is \(Fmt.time(arrival, in: s.departure.airport.timeZone)) in \(s.departure.airport.displayCity)")
    }

    // MARK: Updates

    private func updatesCard(_ s: FlightSnapshot, now: Date) -> some View {
        let list = flight.updates
        return Card(title: "Updates", subtitle: flight.lastRefreshed.map { "Checked \(Fmt.relative($0, now: now))" } ?? "Not checked yet") {
            if list.isEmpty {
                Text("No changes yet. Gate, delay and status changes will show up here.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(list.prefix(12).enumerated()), id: \.offset) { i, u in
                        HStack(alignment: .top, spacing: 12) {
                            Circle().fill(i == 0 ? Color.accentColor : Color(.tertiaryLabel)).frame(width: 8, height: 8).padding(.top, 6)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(u.title.components(separatedBy: " · ").first ?? u.title).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(Fmt.time(u.date, in: .current)).font(.caption).foregroundStyle(.secondary)
                                }
                                Text(u.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Notes & footer

    private var notesCard: some View {
        Card(title: "Notes") {
            Divider()
            TextField("Tap to write", text: $flight.notes, axis: .vertical)
                .lineLimit(3...10)
        }
    }

    private func footer(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if isRefreshing {
                Text("Updating…")
            } else if let last = flight.lastRefreshed {
                Text("Updated \(Fmt.relative(last, now: now)) from \(ProviderFactory.current().displayName). Weather from Open-Meteo.")
            }
            if let fix = LiveTracker.shared.latest(for: flight.key) {
                Text("Live position \(Fmt.relative(fix.reportedAt, now: now)) from adsb.lol (ODbL)"
                     + (fix.altitudeFeet.map { " · \(Int($0).formatted()) ft" } ?? "")
                     + (fix.groundSpeedKnots.map { " · \(Int($0)) kt" } ?? ""))
            }
            if let err = flight.lastRefreshError { Text(err).foregroundStyle(.red) }
            if let insightError { Text(insightError).foregroundStyle(.orange) }
            if flight.snapshot.isCodeshare { Text("This is a codeshare; another airline operates the flight.") }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private func planeMessage(_ s: FlightSnapshot) -> String {
        if flight.liveRefreshedAt == nil { return "Pull down to load live data for this flight." }
        if s.registration == nil { return "\(ProviderFactory.current().displayName) hasn't reported which plane flies this yet. Pull down to check again." }
        if s.status.isFinal { return "This flight has landed." }
        return "No earlier flight today for this plane."
    }

    private func insightPlaceholder(_ text: String) -> some View {
        Text(ProviderFactory.isLive ? text : "Connect AeroDataBox in Settings to see this.")
            .font(.subheadline).foregroundStyle(.secondary)
    }

    private func dayLabel(_ s: FlightSnapshot) -> String {
        guard let d = s.departure.scheduled ?? s.serviceDate else { return "" }
        let f = DateFormatter()
        f.timeZone = s.departure.airport.timeZone
        f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return f.string(from: d)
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

/// Fixed scattered dots for the night-sky plane card.
private struct StarField: View {
    var body: some View {
        Canvas { ctx, size in
            var state: UInt64 = 7
            func next() -> Double {
                state &+= 0x9E3779B97F4A7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
                z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
                return Double((z ^ (z >> 31)) % 10_000) / 10_000
            }
            for _ in 0..<70 {
                let x = next() * size.width, y = next() * size.height
                let r = next() * 1.4 + 0.4
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(next() * 0.6 + 0.2)))
            }
        }
        .allowsHitTesting(false)
    }
}
