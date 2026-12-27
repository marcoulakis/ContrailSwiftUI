//
//  AirportOverview.swift
//  Contrail
//
//  The airport's overview page: operations status, departure and arrival
//  performance with their delay trends, the official weather, the whole
//  day's numbers, the user's own regulars, and airport stats.
//

import SwiftUI
import SwiftData
import Charts

struct AirportOverview: View {
    let model: AirportModel
    @Query(sort: \TrackedFlight.departureDate) private var tracked: [TrackedFlight]

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 60)) { ctx in
                    let now = ctx.date
                    let today = model.days[0]
                    let dep = AirportStats.performance(AirportStats.recent(today?.departures ?? [], now: now))
                    let arr = AirportStats.performance(AirportStats.recent(today?.arrivals ?? [], now: now))
                    VStack(alignment: .leading, spacing: 0) {
                        if today != nil || model.metar != nil {
                            OperationsCard(departures: dep, arrivals: arr, metar: model.metar, hasBoards: today != nil) {
                                withAnimation { reader.scrollTo("performance", anchor: .top) }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 20)
                        }

                        if let today {
                            PerformanceSection(title: "Departure Performance", trendTitle: "Takeoff Delay Trend",
                                               performance: dep, flights: today.departures, now: now, tz: model.tz)
                                .id("performance")
                            SectionDivider()
                            PerformanceSection(title: "Arrival Performance", trendTitle: "Landing Delay Trend",
                                               performance: arr, flights: today.arrivals, now: now, tz: model.tz)
                        } else {
                            BoardUnavailable(model: model).padding(.horizontal, 20)
                        }

                        if let metar = model.metar {
                            SectionDivider()
                            WeatherSection(metar: metar, airport: model.airport, now: now)
                        }

                        SectionDivider()
                        DailyPerformanceSection(model: model)

                        SectionDivider()
                        RunwayRegulars(airport: model.airport, tracked: tracked)

                        SectionDivider()
                        AirportStatsSection(model: model)

                        Text("Flights from AeroDataBox. Weather from the official METAR (aviationweather.gov).")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 24)
                    }
                }
            }
        }
    }
}

struct SectionDivider: View {
    var body: some View {
        Divider().padding(.vertical, 28)
    }
}

// MARK: - Operations

struct OperationsCard: View {
    let departures: AirportStats.Performance
    let arrivals: AirportStats.Performance
    let metar: Metar?
    let hasBoards: Bool
    let showReport: () -> Void

    var body: some View {
        let level = AirportStats.operations(departures: departures, arrivals: arrivals, metar: metar)
        let tint: Color = switch level { case .normal: AirportPalette.onTime; case .minor: AirportPalette.late15; case .major: AirportPalette.late45 }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Circle().fill(tint).frame(width: 14, height: 14)
                    .padding(7).background(tint.opacity(0.25), in: Circle())
                Text(title(level)).font(.title2.weight(.bold))
            }
            .padding(.bottom, 18)

            row(symbol: "airplane", title: "Arrivals & Departures", text: flightsLine)
            Divider().overlay(tint.opacity(0.4)).padding(.leading, 46)
            if let metar {
                row(symbol: metar.symbol(isNight: false), title: "Weather", text: weatherLine(metar))
                Divider().overlay(tint.opacity(0.4)).padding(.leading, 46)
            }
            if hasBoards {
                Button(action: showReport) {
                    HStack(spacing: 6) {
                        Text("View Full Operational Report")
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
            }
        }
        .padding(20)
        .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }

    private func title(_ level: AirportStats.Level) -> String {
        switch level {
        case .normal: "Normal Operations"
        case .minor: "Some Delays"
        case .major: "Major Disruptions"
        }
    }

    private var flightsLine: String {
        guard hasBoards else { return "Connect AeroDataBox in Settings to see delays." }
        let worst = departures.disruptedShare >= arrivals.disruptedShare ? ("departures", departures) : ("arrivals", arrivals)
        guard worst.1.total > 0 else { return "No flights in the last two hours." }
        if worst.1.disruptedShare < 0.25 { return "No operational issues reported." }
        return "\(worst.1.percent(worst.1.delayed + worst.1.canceled)) of recent \(worst.0) are 15+ minutes late or canceled."
    }

    private func weatherLine(_ m: Metar) -> String {
        switch m.rules {
        case .vfr: return m.condition == "Clear" || m.condition == "Mostly Clear" ? "Clear skies." : "\(m.condition), good visibility."
        case .mvfr: return "\(m.condition), clouds at \(m.ceilingText)."
        case .ifr, .lifr: return "\(m.condition), visibility \(m.visibilityText), ceiling \(m.ceilingText)."
        }
    }

    private func row(symbol: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.title3).frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.body).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
    }
}

// MARK: - Performance

struct PerformanceSection: View {
    let title: String
    let trendTitle: String
    let performance: AirportStats.Performance
    let flights: [BoardFlight]
    let now: Date
    let tz: TimeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionTitle(title: title, subtitle: "Current performance and future trend")
            HStack(alignment: .top) {
                column("On Time", performance.onTime, AirportPalette.onTime)
                Spacer()
                column("Delayed 15m+", performance.delayed, AirportPalette.late45)
                Spacer()
                column("Canceled", performance.canceled, AirportPalette.late45)
            }
            PerformanceBar(performance: performance)
            SectionTitle(title: trendTitle, subtitle: "Actual and estimated delays",
                         info: "Average gate delay of the flights due in each 10 minutes. Bars after now are estimates.")
                .padding(.top, 8)
            DelayTrendChart(bars: AirportStats.trend(flights, now: now), now: now, tz: tz)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
    }

    private func column(_ label: String, _ count: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 3, height: 18)
                Text(label).font(.body.weight(.medium))
            }
            Text(performance.percent(count)).font(.system(size: 34, weight: .bold)).monospacedDigit()
            Text("\(count)").font(.title3.weight(.medium)).foregroundStyle(.secondary)
        }
    }
}

struct DelayTrendChart: View {
    let bars: [AirportStats.TrendBar]
    let now: Date
    let tz: TimeZone

    var body: some View {
        let current = bars.last { !$0.isFuture }
        let top = max(60, (bars.map(\.minutes).max() ?? 0).rounded(.up))
        Chart {
            ForEach(bars) { b in
                BarMark(x: .value("Time", b.start.addingTimeInterval(300)), y: .value("Delay", min(b.minutes, top)), width: .fixed(9))
                    .foregroundStyle(AirportPalette.delay(b.minutes).opacity(b.isFuture ? 0.35 : 1))
                    .clipShape(RoundedRectangle(cornerRadius: 2))
            }
            RuleMark(x: .value("Now", now))
                .foregroundStyle(Color.secondary.opacity(0.7))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .annotation(position: .top, spacing: 6) {
                    if let current {
                        HStack(spacing: 5) {
                            Circle().fill(AirportPalette.delay(current.minutes)).frame(width: 7, height: 7)
                                .padding(3).background(AirportPalette.delay(current.minutes).opacity(0.25), in: Circle())
                            Text(Self.label(current.minutes)).font(.title3.weight(.semibold))
                                .foregroundStyle(AirportPalette.delay(current.minutes))
                        }
                    }
                }
        }
        .chartXScale(domain: now.addingTimeInterval(-2 * 3600)...now.addingTimeInterval(2 * 3600))
        .chartYScale(domain: 0...top)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0, top / 3, top * 2 / 3, top]) { v in
                AxisGridLine()
                AxisValueLabel { if let m = v.as(Double.self) { Text(Self.axis(m)) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour)) { _ in
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .environment(\.timeZone, tz)
        .frame(height: 210)
        .overlay {
            if bars.isEmpty {
                Text("No flights in these four hours").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    static func label(_ m: Double) -> String {
        let v = Int(m.rounded())
        return v >= 60 ? "\(v / 60)h \(v % 60)m" : "\(v)m"
    }

    static func axis(_ m: Double) -> String {
        let v = Int(m.rounded())
        return v >= 60 && v % 60 == 0 ? "\(v / 60)h" : "\(v)m"
    }
}

// MARK: - Weather

struct WeatherSection: View {
    let metar: Metar
    let airport: AirportInfo
    let now: Date
    @State private var showRaw = false

    var body: some View {
        let night = isNight
        VStack(alignment: .leading, spacing: 20) {
            SectionTitle(title: "Current Weather", subtitle: "Official report from \(airport.code)")
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    if let t = metar.temperatureC {
                        HStack(alignment: .top, spacing: 2) {
                            Text("\(Int(t.rounded()))").font(.system(size: 84, weight: .regular))
                            Text("°C").font(.system(size: 44, weight: .regular)).padding(.top, 8)
                        }
                    }
                    Text(metar.condition).font(.title2.weight(.semibold))
                }
                Spacer()
                Image(systemName: metar.symbol(isNight: night))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 84))
                    .padding(.top, 8)
            }

            rulesCard

            HStack(alignment: .top, spacing: 16) {
                windColumn("Wind", metar.windKmh)
                windColumn("Gusts", metar.gustKmh)
            }

            Divider()
            Button { withAnimation { showRaw.toggle() } } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("METAR REPORTED \(Self.ago(metar.observed, now: now))")
                        Image(systemName: showRaw ? "chevron.down" : "chevron.right")
                    }
                    .font(.footnote.monospaced().weight(.medium))
                    .foregroundStyle(.secondary)
                    if showRaw {
                        Text(metar.raw).font(.footnote.monospaced()).foregroundStyle(.primary).textSelection(.enabled)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
    }

    private var isNight: Bool {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = airport.timeZone
        let h = cal.component(.hour, from: now)
        return h < 7 || h >= 19
    }

    private var rulesCard: some View {
        let r = metar.rules
        let color = AirportPalette.rules(r)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(r.code).font(.headline.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(r.name).font(.title3.weight(.medium)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(spacing: 5) {
                Text(r.summary)
                InfoButton(text: "Flight rules come from the cloud ceiling and visibility. VFR: above 3,000 ft and 5 mi. MVFR: 1,000–3,000 ft or 3–5 mi. IFR: 500–1,000 ft or 1–3 mi. LIFR: below 500 ft or 1 mi.")
            }
            .font(.body).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 20) {
                RulesScale(symbol: "cloud", title: "Cloud Ceiling", value: metar.ceilingText, rules: metar.ceilingRules)
                RulesScale(symbol: "eye", title: "Visibility", value: metar.visibilityText, rules: metar.visibilityRules)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(Color(.secondarySystemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func windColumn(_ title: String, _ kmh: Double?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "wind")
                Text(title)
                if title == "Wind" {
                    Spacer()
                    WindArrow(direction: metar.windDirection)
                }
            }
            .font(.title3).foregroundStyle(.secondary)
            Text(kmh.map { "\(Int($0.rounded())) km/h" } ?? "—").font(.title2.weight(.semibold))
            TickBar(fraction: (kmh ?? 0) / 100)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func ago(_ date: Date, now: Date) -> String {
        let m = max(0, Int(now.timeIntervalSince(date) / 60))
        return m < 60 ? "\(m)M AGO" : "\(m / 60)H \(m % 60)M AGO"
    }
}

struct RulesScale: View {
    let symbol: String
    let title: String
    let value: String
    let rules: Metar.Rules

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.title3).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.title2.weight(.semibold))
            HStack(spacing: 4) {
                ForEach(Metar.Rules.allCases, id: \.self) { r in
                    Capsule().fill(AirportPalette.rules(r)).frame(height: 4)
                        .overlay(alignment: .trailing) {
                            if r == rules {
                                Circle().strokeBorder(AirportPalette.rules(r), lineWidth: 2.5)
                                    .background(Circle().fill(Color(.systemBackground)))
                                    .frame(width: 12, height: 12)
                            }
                        }
                }
            }
            .padding(.top, 6)
            Text(rules.code).font(.subheadline.weight(.semibold)).foregroundStyle(AirportPalette.rules(rules))
                .frame(maxWidth: .infinity, alignment: alignment)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var alignment: Alignment {
        switch rules { case .vfr: .trailing; case .lifr: .leading; default: .center }
    }
}

struct TickBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { g in
            let count = max(10, Int(g.size.width / 5))
            let lit = Int((min(1, max(0, fraction)) * Double(count)).rounded(.up))
            HStack(spacing: 2.5) {
                ForEach(0..<count, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(i < max(1, lit) ? Color.blue : Color(.tertiarySystemFill))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 14)
    }
}

struct WindArrow: View {
    let direction: Int?

    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.blue.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [1.5, 2.5]))
            if let d = direction {
                // METAR gives where the wind comes from; the arrow shows where it blows.
                Image(systemName: "location.north.fill").font(.system(size: 12)).foregroundStyle(.blue)
                    .rotationEffect(.degrees(Double(d) + 180))
            } else {
                Text("VRB").font(.system(size: 8, weight: .bold)).foregroundStyle(.blue)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityLabel(direction.map { "Wind from \($0) degrees" } ?? "Variable wind")
    }
}

// MARK: - Daily performance

struct DailyPerformanceSection: View {
    let model: AirportModel
    @State private var kind: Kind = .departures
    @State private var dayOffset = 0
    @State private var moreRoutes = false
    @State private var moreAirlines = false

    enum Kind: Hashable { case departures, arrivals, totals }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionTitle(title: "Daily Performance", subtitle: "Operational overview of the entire day")
            HStack {
                PillTabs(options: [(Kind.departures, "Departures"), (.arrivals, "Arrivals"), (.totals, "Totals")], selection: $kind)
                Spacer(minLength: 4)
                DayMenu(offset: $dayOffset)
            }
            if let day = model.days[dayOffset] {
                let flights = flights(day)
                let p = AirportStats.performance(flights)
                summaryCard(p)
                disruption(title: "Which routes are most disrupted?", rows: AirportStats.disruptedRoutes(flights),
                           showAll: $moreRoutes, airline: false)
                disruption(title: "Which airlines are most disrupted?", rows: AirportStats.disruptedAirlines(flights),
                           showAll: $moreAirlines, airline: true)
            } else {
                BoardUnavailable(model: model)
            }
        }
        .padding(.horizontal, 20)
        .task(id: dayOffset) { await model.ensure(dayOffset) }
    }

    private func flights(_ day: AirportDay) -> [BoardFlight] {
        switch kind {
        case .departures: day.departures
        case .arrivals: day.arrivals
        case .totals: day.departures + day.arrivals
        }
    }

    private var noun: String {
        switch kind { case .departures: "Departures"; case .arrivals: "Arrivals"; case .totals: "Flights" }
    }

    private func summaryCard(_ p: AirportStats.Performance) -> some View {
        var style = Date.FormatStyle().weekday(.wide).day().month(.wide)
        style.timeZone = model.tz
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.date(dayOffset).formatted(style)).font(.title3.weight(.medium)).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(p.total)").font(.system(size: 52, weight: .bold)).monospacedDigit()
                    Text(noun).font(.system(size: 36, weight: .bold))
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
            PerformanceBar(performance: p).padding(.vertical, 6)
            VStack(spacing: 12) {
                summaryRow("On Time", p.onTime, p, AirportPalette.onTime)
                summaryRow("Delayed 15+", p.delayed, p, AirportPalette.late45)
                summaryRow("Canceled", p.canceled, p, AirportPalette.late45)
            }
        }
        .padding(20)
        .background(Color(.secondarySystemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func summaryRow(_ label: String, _ n: Int, _ p: AirportStats.Performance, _ color: Color) -> some View {
        HStack {
            RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 3, height: 20)
            Text(label).font(.title3.weight(.medium))
            Spacer()
            Text(p.percent(n)).font(.title3.weight(.medium)).monospacedDigit().frame(width: 70, alignment: .leading)
            Text("\(n)").font(.title3.weight(.medium)).foregroundStyle(.secondary).monospacedDigit().frame(width: 56, alignment: .leading)
        }
    }

    private func disruption(title: String, rows: [AirportStats.Disruption], showAll: Binding<Bool>, airline: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold)).padding(.top, 10)
            HStack(spacing: 20) {
                legend(AnyView(RoundedRectangle(cornerRadius: 4).fill(AirportPalette.late45)), "Delayed")
                legend(AnyView(HatchFill().clipShape(RoundedRectangle(cornerRadius: 4))), "Canceled")
            }
            if rows.isEmpty {
                Text("Nothing disrupted so far.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                let shown = Array(rows.prefix(showAll.wrappedValue ? 15 : 5))
                let top = max(1, rows.map(\.total).max() ?? 1)
                ForEach(shown) { r in DisruptionRow(row: r, maxTotal: top, airline: airline) }
                if rows.count > 5 {
                    Button(showAll.wrappedValue ? "Show Less" : "Show More") { withAnimation { showAll.wrappedValue.toggle() } }
                        .font(.body.weight(.semibold))
                }
            }
        }
    }

    private func legend(_ swatch: AnyView, _ label: String) -> some View {
        HStack(spacing: 8) {
            swatch.frame(width: 18, height: 18)
            Text(label).font(.body.weight(.medium)).foregroundStyle(.secondary)
        }
    }
}

struct DisruptionRow: View {
    let row: AirportStats.Disruption
    let maxTotal: Int
    let airline: Bool

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if airline {
                    HStack(spacing: 8) {
                        AirlineLogo(code: row.key, size: 22)
                        Text(row.title).font(.title3.weight(.semibold))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.title).font(.title3.weight(.semibold))
                        Text(row.subtitle).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .frame(width: airline ? 86 : 72, alignment: .leading)
            Rectangle().fill(Color(.separator)).frame(width: 1, height: 40)
            GeometryReader { g in
                let w = g.size.width
                let full = w * CGFloat(row.total) / CGFloat(maxTotal)
                let red = full * CGFloat(row.delayed) / CGFloat(max(1, row.total))
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color(.separator).opacity(0.5)).frame(height: 1)
                    HStack(spacing: 0) {
                        if row.delayed > 0 { Rectangle().fill(AirportPalette.late45).frame(width: red) }
                        if row.canceled > 0 { HatchFill().frame(width: full - red) }
                    }
                    .frame(width: max(14, full), height: 22, alignment: .leading)
                    .clipShape(Capsule())
                }
                .frame(height: g.size.height)
            }
            .frame(height: 40)
            Text("\(row.total)").font(.title3.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
                .frame(width: 34, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title): \(row.delayed) delayed, \(row.canceled) canceled")
    }
}

// MARK: - Runway regulars

/// The user's own most-flown airlines through this airport, on a podium.
struct RunwayRegulars: View {
    let airport: AirportInfo
    let tracked: [TrackedFlight]

    var body: some View {
        let mine = tracked.filter {
            $0.isPast() && [$0.snapshot.departure.airport.code, $0.snapshot.arrival.airport.code].contains(airport.code)
        }
        let ranked = Dictionary(grouping: mine) { Directory.brandCode(for: $0.snapshot.airlineCode) }
            .map { ($0.key, $0.value.count) }
            .sorted { ($0.1, $1.0) > ($1.1, $0.0) }
        VStack(alignment: .leading, spacing: 20) {
            SectionTitle(title: "Runway Regulars", subtitle: "Your airlines here, again and again")
            HStack(alignment: .bottom, spacing: 12) {
                step(place: "2nd", entry: ranked.count > 1 ? ranked[1] : nil, height: 150)
                step(place: "1st", entry: ranked.first, height: 190)
                step(place: "3rd", entry: ranked.count > 2 ? ranked[2] : nil, height: 150)
            }
            Text(mine.isEmpty ? "You haven't flown through this airport yet"
                              : "You've flown through \(airport.code) \(mine.count) time\(mine.count == 1 ? "" : "s")")
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
    }

    private func step(place: String, entry: (String, Int)?, height: CGFloat) -> some View {
        VStack(spacing: 10) {
            if let entry {
                AirlineLogo(code: entry.0, size: 34)
                Text("\(entry.1)×").font(.headline).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                Text(place).font(.system(size: 30, weight: .bold)).foregroundStyle(.secondary).padding(.top, 18)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                LinearGradient(colors: [Color(.secondarySystemBackground), Color(.secondarySystemBackground).opacity(0)],
                               startPoint: .top, endPoint: .bottom),
                in: UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6, style: .continuous)
            )
        }
    }
}

// MARK: - Airport stats

struct AirportStatsSection: View {
    let model: AirportModel
    @State private var range: Range = .today
    @State private var moreAirlines = false
    @State private var moreRoutes = false

    enum Range: Hashable { case today, week }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SectionTitle(title: "Airport Stats", subtitle: "This airport by the numbers")
            PillTabs(options: [(Range.today, "Today"), (.week, "Next 7 Days")], selection: $range)
            if let flights {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 28) {
                    stat(flights.count, "Departures")
                    stat(AirportStats.airlines(flights).count, "Airlines")
                    stat(AirportStats.routes(flights).count, "Airports Served")
                    stat(AirportStats.countries(flights), "Countries Served")
                }
                busiestAirlines(AirportStats.airlines(flights), total: flights.count)
                busiestRoutes(AirportStats.routes(flights))
            } else if range == .week && model.weekLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading seven days of departures…").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 24)
            } else {
                BoardUnavailable(model: model)
            }
        }
        .padding(.horizontal, 20)
        .task(id: range) { if range == .week { await model.loadWeek() } }
    }

    private var flights: [BoardFlight]? {
        range == .today ? model.days[0]?.departures : model.week
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(n.formatted()).font(.system(size: 40, weight: .semibold)).monospacedDigit()
            Text(label).font(.title3.weight(.medium))
        }
    }

    private static let blues: [Color] = [
        Color(red: 0.09, green: 0.24, blue: 0.73), Color(red: 0.30, green: 0.56, blue: 0.96),
        Color(red: 0.55, green: 0.80, blue: 0.99), Color(red: 0.80, green: 0.86, blue: 0.99),
        Color(red: 0.93, green: 0.95, blue: 1.0),
    ]

    private func busiestAirlines(_ airlines: [AirportStats.Count], total: Int) -> some View {
        let top = Array(airlines.prefix(4))
        let other = total - top.map(\.count).reduce(0, +)
        var parts = top.map { ($0.key, $0.count) }
        if other > 0 { parts.append(("Other", other)) }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Busiest Airlines").font(.title2.weight(.bold))
            GeometryReader { g in
                let gap: CGFloat = 5
                let avail = g.size.width - gap * CGFloat(max(0, parts.count - 1))
                let raw = parts.map { max(44, avail * CGFloat($0.1) / CGFloat(max(1, total))) }
                let scale = avail / max(1, raw.reduce(0, +))
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 0) {
                                Rectangle().fill(Color.primary.opacity(0.8)).frame(width: 1.5)
                                VStack(alignment: .leading, spacing: 2) {
                                    if part.0 == "Other" {
                                        Text("Other").font(.headline).lineLimit(1)
                                    } else {
                                        AirlineLogo(code: part.0, size: 22)
                                    }
                                    Text("\(Int((Double(part.1) / Double(max(1, total)) * 100).rounded()))%")
                                        .font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                                }
                                .padding(.leading, 6)
                                Spacer(minLength: 0)
                            }
                            .frame(height: 56)
                            Rectangle().fill(Self.blues[min(i, Self.blues.count - 1)]).frame(height: 34)
                            Text("\(part.1)").font(.title3).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                                .minimumScaleFactor(0.6).padding(.leading, 6)
                        }
                        .frame(width: raw[i] * scale)
                    }
                }
            }
            .frame(height: 130)
            if moreAirlines {
                ForEach(airlines) { a in
                    HStack(spacing: 10) {
                        AirlineLogo(code: a.key, size: 24)
                        Text(a.name.isEmpty ? a.key : a.name).lineLimit(1)
                        Spacer()
                        Text("\(a.count)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.body)
                }
            }
            if airlines.count > 4 {
                Button(moreAirlines ? "Show Less" : "Show More") { withAnimation { moreAirlines.toggle() } }
                    .font(.body.weight(.semibold))
            }
        }
    }

    private func busiestRoutes(_ routes: [AirportStats.Count]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Busiest Routes").font(.title2.weight(.bold)).padding(.bottom, 6)
            ForEach(Array(routes.prefix(moreRoutes ? 20 : 5).enumerated()), id: \.element.id) { i, r in
                HStack(spacing: 12) {
                    CodeTag(text: r.key)
                    Text(r.name).font(.title3.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(r.count)").font(.title3.weight(.semibold)).monospacedDigit()
                        Text("FLIGHTS").font(.caption.weight(.bold))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(i % 2 == 1 ? Color(.secondarySystemBackground).opacity(0.6) : .clear,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, -12)
            }
            if routes.count > 5 {
                Button(moreRoutes ? "Show Less" : "Show More") { withAnimation { moreRoutes.toggle() } }
                    .font(.body.weight(.semibold))
                    .padding(.top, 6)
            }
        }
    }
}
