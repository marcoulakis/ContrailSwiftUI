//
//  AirportBoardView.swift
//  Contrail
//
//  Departures or arrivals board: filters, flights per hour, then every
//  flight with its scheduled and revised time, status and gate.
//

import SwiftUI
import SwiftData
import Charts

struct AirportBoardView: View {
    let model: AirportModel
    let isDeparture: Bool
    @Query(sort: \TrackedFlight.departureDate) private var tracked: [TrackedFlight]
    @State private var dayOffset = 0
    @State private var airportFilter: String?
    @State private var airlineFilter: String?
    @State private var showEarlier = false

    var body: some View {
        VStack(spacing: 0) {
            filters
            Divider()
            ScrollView {
                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    content(now: ctx.date)
                }
            }
        }
        .task(id: dayOffset) { await model.ensure(dayOffset) }
        .onChange(of: isDeparture) { airportFilter = nil; airlineFilter = nil; showEarlier = false }
    }

    private var all: [BoardFlight] { model.days[dayOffset]?.flights(departures: isDeparture) ?? [] }

    private var filtered: [BoardFlight] {
        all.filter { f in
            (airportFilter == nil || f.other.code == airportFilter) && (airlineFilter == nil || f.airlineCode == airlineFilter)
        }
    }

    // MARK: Filters

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ShareLink(item: model.shareText()) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Color.accentColor, in: Capsule())
                }
                DayMenu(offset: $dayOffset, bordered: true)
                filterMenu(title: airportFilter ?? (isDeparture ? "To" : "From"),
                           symbol: isDeparture ? "airplane.departure" : "airplane.arrival",
                           options: AirportStats.routes(all).map { ($0.key, "\($0.key) · \($0.name)") },
                           selection: $airportFilter)
                filterMenu(title: airlineFilter ?? "Airline", symbol: "airplane.circle.fill",
                           options: AirportStats.airlines(all).map { ($0.key, $0.name.isEmpty ? $0.key : "\($0.key) · \($0.name)") },
                           selection: $airlineFilter)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func filterMenu(title: String, symbol: String, options: [(String, String)], selection: Binding<String?>) -> some View {
        Menu {
            Button { selection.wrappedValue = nil } label: {
                if selection.wrappedValue == nil { Label("All", systemImage: "checkmark") } else { Text("All") }
            }
            ForEach(options, id: \.0) { key, label in
                Button { selection.wrappedValue = key } label: {
                    if selection.wrappedValue == key { Label(label, systemImage: "checkmark") } else { Text(label) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                Text(title)
                Image(systemName: "chevron.down").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            .font(.body.weight(.medium))
            .foregroundStyle(selection.wrappedValue == nil ? Color.primary : Color.accentColor)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .overlay(Capsule().strokeBorder(selection.wrappedValue == nil ? Color(.separator) : Color.accentColor, lineWidth: 1))
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(now: Date) -> some View {
        let flights = filtered
        if model.days[dayOffset] == nil {
            BoardUnavailable(model: model).padding(.top, 20)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HourlyChart(flights: flights, isDeparture: isDeparture, now: now, tz: model.tz,
                            mine: flights.first { model.isMine($0, tracked: tracked) }?.scheduled)
                    .padding(.horizontal, 20)
                    .padding(.top, 20)

                let cutoff = now.addingTimeInterval(-60 * 60)
                let hidesEarlier = dayOffset == 0 && !showEarlier
                let shown = hidesEarlier ? flights.filter { $0.best >= cutoff || !$0.isDone(now: now) && $0.best >= cutoff.addingTimeInterval(-3600) } : flights
                HStack {
                    Text(isDeparture ? "Departures" : "Arrivals").font(.title.weight(.bold))
                    Spacer()
                    if dayOffset == 0, shown.count < flights.count || showEarlier {
                        Button(showEarlier ? "Hide Earlier Flights" : "Show Earlier Flights") {
                            withAnimation { showEarlier.toggle() }
                        }
                        .font(.body.weight(.medium))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 28)
                .padding(.bottom, 10)

                if shown.isEmpty {
                    Text("No flights match.").foregroundStyle(.secondary).padding(20)
                }
                LazyVStack(spacing: 0) {
                    let nowIndex = dayOffset == 0 ? (shown.firstIndex { $0.scheduled > now } ?? shown.count) : -1
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, f in
                        if i == nowIndex { nowRow(now) }
                        NavigationLink(value: BoardRoute(number: f.number, date: f.isDeparture ? f.scheduled : f.scheduled.addingTimeInterval(-3 * 3600))) {
                            BoardRow(flight: f, now: now, tz: model.tz, isMine: model.isMine(f, tracked: tracked))
                        }
                        .buttonStyle(.plain)
                        .background(i % 2 == 1 ? Color.primary.opacity(0.045) : .clear)
                    }
                    if nowIndex == shown.count, !shown.isEmpty { nowRow(now) }
                }
                Text("Flights from AeroDataBox. Tap one to track it.")
                    .font(.caption).foregroundStyle(.tertiary)
                    .padding(20)
            }
        }
    }

    private func nowRow(_ now: Date) -> some View {
        HStack(spacing: 12) {
            Text(Fmt.time(now, in: model.tz))
            Text("LOCAL TIME")
            Spacer()
            Text("NOW")
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }
}

// MARK: - Row

struct BoardRow: View {
    let flight: BoardFlight
    let now: Date
    let tz: TimeZone
    let isMine: Bool

    var body: some View {
        let f = flight
        let canceled = f.status == .canceled
        let d = f.delayMinutes
        let done = f.isDone(now: now)
        let showRevised = !canceled && f.revised != nil && (done ? d != 0 : (d >= 15 || d < 0))
        VStack(alignment: .leading, spacing: 8) {
            if isMine {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 28)).foregroundStyle(.secondary)
                    Text("My Flight").font(.body.weight(.medium))
                }
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.time(f.scheduled, in: tz))
                        .strikethrough(showRevised || canceled)
                        .foregroundStyle(canceled ? AirportPalette.late45 : showRevised ? .secondary : .primary)
                    if showRevised {
                        Text(Fmt.time(f.best, in: tz)).foregroundStyle(revisedColor(d))
                    }
                }
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .frame(width: 110, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(f.other.displayCity).font(.title3.weight(.semibold))
                        .foregroundStyle(canceled ? AirportPalette.late45 : .primary)
                        .lineLimit(1)
                    status(done: done)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(f.number).font(.title3.weight(.semibold))
                        .foregroundStyle(canceled ? AirportPalette.late45 : .primary)
                    Text(f.gate ?? f.terminal.map { "T\($0)" } ?? "").font(.title3).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func revisedColor(_ d: Int) -> Color {
        d < 0 ? AirportPalette.onTime : d < 15 ? .primary : d < 45 ? AirportPalette.late15 : AirportPalette.late45
    }

    @ViewBuilder
    private func status(done: Bool) -> some View {
        let (text, color, emphasized) = statusText(done: done)
        HStack(spacing: 7) {
            if flight.status == .canceled {
                Image(systemName: "xmark.circle.fill").foregroundStyle(AirportPalette.late45)
            } else {
                Circle().fill(color).frame(width: 10, height: 10)
            }
            Text(text).foregroundStyle(emphasized ? color : .secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.body)
    }

    /// Status line, its dot color, and whether the text takes the color too.
    private func statusText(done: Bool) -> (String, Color, Bool) {
        let f = flight
        let d = f.delayMinutes
        let tone = AirportPalette.band(f.band == .canceled || f.band == .diverted ? .late45 : f.band)
        let verb = f.isDeparture ? "Departed" : "Arrived"
        switch f.status {
        case .canceled: return ("Canceled", AirportPalette.late45, true)
        case .diverted: return ("Diverted", AirportPalette.late45, true)
        default: break
        }
        if done {
            if d == 0 { return ("\(verb) On Time", AirportPalette.onTime, true) }
            if d < 0 { return ("\(verb) \(-d)m Early", AirportPalette.onTime, false) }
            return ("\(verb) \(Self.span(d)) Late", tone, d >= 15)
        }
        if f.isDeparture, f.status == .boarding { return ("Boarding", tone, d >= 15) }
        if f.isDeparture, f.status == .gateClosed { return ("Gate Closed", tone, d >= 15) }
        if f.best < now { return (f.isDeparture ? "Departure Overdue" : "Arrival Overdue", tone, false) }
        if d >= 15 { return ("\(Self.span(d)) Late", tone, true) }
        if f.revised != nil, d != 0 { return ("Estimated \(Fmt.time(f.best, in: tz))", tone, false) }
        return ("On Time", AirportPalette.onTime, true)
    }

    static func span(_ m: Int) -> String { m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m" }
}

// MARK: - Per-hour chart

struct HourlyChart: View {
    let flights: [BoardFlight]
    let isDeparture: Bool
    let now: Date
    let tz: TimeZone
    let mine: Date?

    var body: some View {
        let bars = AirportStats.hourly(flights, tz: tz)
        let bands = BoardFlight.Band.allCases
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(isDeparture ? "Gate Departures Per Hour" : "Gate Arrivals Per Hour").font(.title2.weight(.bold))
                InfoButton(text: "Flights scheduled in each hour, colored by how late they left the gate or are expected to. Times are local to the airport.")
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(bands, id: \.self) { b in
                        HStack(spacing: 6) {
                            Group {
                                if b == .canceled { HatchFill() } else { AirportPalette.band(b) }
                            }
                            .frame(width: 13, height: 13)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            Text(b.label).foregroundStyle(.secondary)
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
            }
            Chart {
                ForEach(bars) { bar in
                    BarMark(x: .value("Hour", bar.hour, unit: .hour), y: .value("Flights", bar.count), width: .ratio(0.55))
                        .foregroundStyle(by: .value("Status", bar.band.label))
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                }
                if dayRange.contains(now) {
                    RuleMark(x: .value("Now", now))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .annotation(position: .top, spacing: 4) {
                            Text("NOW").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .overlay(Capsule().strokeBorder(Color(.separator)))
                        }
                }
                if let mine {
                    RuleMark(x: .value("My flight", mine))
                        .foregroundStyle(Color.secondary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                        .annotation(position: .top, spacing: 4) {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 20)).foregroundStyle(.secondary)
                        }
                }
            }
            .chartForegroundStyleScale(domain: bands.map(\.label), range: bands.map { AirportPalette.band($0) })
            .chartLegend(.hidden)
            .chartXScale(domain: dayRange)
            .chartYAxis { AxisMarks(position: .trailing) }
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.hour(.defaultDigits(amPM: .omitted)))
                }
            }
            .environment(\.timeZone, tz)
            .frame(height: 230)
        }
    }

    /// Midnight to midnight, local to the airport.
    private var dayRange: ClosedRange<Date> {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let ref = flights.first?.scheduled ?? now
        let start = cal.startOfDay(for: ref)
        return start...start.addingTimeInterval(24 * 3600)
    }
}
