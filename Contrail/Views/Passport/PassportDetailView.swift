//
//  PassportDetailView.swift
//  Contrail
//
//  "Contrail Passport": the map and passport page, then every flight stat:
//  flights, distance, time, airports, airlines, routes and countries.
//

import SwiftUI
import Charts

struct PassportDetailView: View {
    let flights: [TrackedFlight]
    @State var year: Int?
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    @State private var perWeekday = true
    @State private var airlinesByDistance = false
    @State private var routesByDistance = false
    @State private var more: Set<String> = []

    private var years: [Int] { FlightStats.years(in: flights.map(\.snapshot)) }
    private var selected: [FlightSnapshot] {
        flights.filter { f in year.map { Calendar.current.component(.year, from: f.departureDate) == $0 } ?? true }.map(\.snapshot)
    }

    var body: some View {
        let stats = PassportStats(snapshots: selected)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    PassportPage(stats: stats, year: year, showsMap: true)
                        .holographic(cornerRadius: 28, topOnly: true)
                        .padding(.top, 4)
                    ScrollChevron()
                        .background(PassportPalette.purpleDeep)
                    VStack(spacing: 0) {
                        flightsSection(stats)
                        distanceSection(stats)
                        timeSection(stats)
                        airportsSection(stats)
                        airlinesSection(stats)
                        routesSection(stats)
                        countriesSection(stats)
                    }
                    .background(PassportPalette.page)
                }
            }
            .modifier(DebugScrollTarget(proxy: proxy))
        }
        .background(PassportPalette.page.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportHeader(years: years, year: $year, pillFill: Color.white.opacity(0.12),
                         onClose: { dismiss() },
                         onShare: { Sharer.share(PassportPage(stats: stats, year: year, showsMap: true).background(PassportPalette.purple)) }) {
                Label("Contrail Passport", image: "passport")
                    .font(.title3.weight(.bold))
                    .labelStyle(.titleOnly)
            }
            .background(PassportPalette.purple.ignoresSafeArea())
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    private func toggle(_ key: String) -> Binding<Bool> {
        Binding(get: { more.contains(key) }, set: { if $0 { more.insert(key) } else { more.remove(key) } })
    }

    // MARK: Flights

    private func flightsSection(_ s: PassportStats) -> some View {
        ReportSection(title: "Flights", share: { Sharer.share(flightsSection(s).background(PassportPalette.page)) }) {
            BigFigure(value: "\(s.flightCount)", size: 52)
            VStack(alignment: .leading, spacing: 2) {
                countLine(s.domestic, "domestic")
                countLine(s.international, "international")
                countLine(s.longHaul, "long haul")
            }
            HStack(spacing: 6) {
                Text("FLIGHTS PER").font(.headline).padding(.trailing, 10)
                pill("Month", !perWeekday) { perWeekday = false }
                pill("Weekday", perWeekday) { perWeekday = true }
            }
            .padding(.top, 12)
            perChart(s)
        }
    }

    private func countLine(_ n: Int, _ label: String) -> some View {
        (Text("\(n) ").fontWeight(.semibold) + Text(label).foregroundStyle(.white.opacity(0.6))).font(.title3)
    }

    private func pill(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Text(title).font(.body.weight(.medium))
                .foregroundStyle(.white.opacity(on ? 1 : 0.55))
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background { if on { Capsule().fill(Color.white.opacity(0.1)) } }
        }
        .buttonStyle(.plain)
    }

    private func perChart(_ s: PassportStats) -> some View {
        let labels = perWeekday ? Calendar(identifier: .gregorian).shortWeekdaySymbols : Calendar(identifier: .gregorian).veryShortMonthSymbols
        let values = perWeekday ? s.perWeekday : s.perMonth
        return Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                BarMark(x: .value("When", "\(i)"), y: .value("Flights", v), width: .ratio(0.5))
                    .foregroundStyle(PassportPalette.bar)
                    .cornerRadius(6)
            }
        }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let i = value.as(String.self).flatMap(Int.init), i < labels.count {
                        Text(labels[i]).font(.body).foregroundStyle(.white)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(.white.opacity(0.2))
                AxisValueLabel().font(.body).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(height: 200)
    }

    // MARK: Distance

    private func distanceSection(_ s: PassportStats) -> some View {
        let other: DistanceUnit = units == .miles ? .kilometers : .miles
        return ReportSection(title: "Flight Distance", share: { Sharer.share(distanceSection(s).background(PassportPalette.page)) }) {
            VStack(alignment: .leading, spacing: 4) {
                BigFigure(value: units.format(km: s.distanceKm).components(separatedBy: " ").first ?? "",
                          caption: units == .miles ? "mi" : "km", size: 52)
                Text(other.format(km: s.distanceKm)).font(.title2).foregroundStyle(.white.opacity(0.55))
                Text("Average distance: \(units.format(km: s.averageKm))").font(.body)
            }
            VStack(spacing: 14) {
                YardstickBar(kind: .earth, times: s.timesAroundEarth)
                YardstickBar(kind: .moon, times: s.timesToMoon)
                YardstickBar(kind: .sun, times: s.timesAroundSun)
            }
            .padding(.top, 6)
            records(s.byDistance, key: "distance") { units.format(km: $0.resolvedDistanceKm ?? 0) }
        }
    }

    @ViewBuilder
    private func records(_ sorted: [FlightSnapshot], key: String, value: @escaping (FlightSnapshot) -> String) -> some View {
        if let first = sorted.first, let last = sorted.last {
            Divider().overlay(Color.white.opacity(0.1)).padding(.vertical, 6)
            recordBlock("Shortest flight", Array(sorted.prefix(5)), first: first, key: key + ".short", value: value)
            if sorted.count > 1 {
                Divider().overlay(Color.white.opacity(0.1)).padding(.vertical, 6)
                recordBlock("Longest flight", Array(sorted.reversed().prefix(5)), first: last, key: key + ".long", value: value)
            }
        }
    }

    private func recordBlock(_ title: String, _ list: [FlightSnapshot], first: FlightSnapshot, key: String,
                             value: @escaping (FlightSnapshot) -> String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.title3)
            ForEach(more.contains(key) ? list : [first], id: \.id) { RecordRow(flight: $0, value: value($0)) }
            if list.count > 1 { ShowMoreButton(expanded: toggle(key)) }
        }
    }

    // MARK: Time

    private func timeSection(_ s: PassportStats) -> some View {
        ReportSection(title: "Flight Time", share: { Sharer.share(timeSection(s).background(PassportPalette.page)) }) {
            DurationText(seconds: s.flightSeconds, size: 60)
            let days = s.flightSeconds / 86_400
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 18) {
                GridRow {
                    figure("Days", Text(PassportFormat.multiple(days)))
                    figure("Weeks", Text(PassportFormat.multiple(days / 7)))
                }
                GridRow {
                    figure("Months", Text(PassportFormat.multiple(days / 30.44)))
                    figure("Years", Text(PassportFormat.multiple(days / 365.25)))
                }
                GridRow {
                    figure("Avg. Flight Time", DurationText(seconds: s.averageSeconds))
                    if s.runwayTimedFlights > 0 { figure("In Air", DurationText(seconds: s.inAirSeconds)) }
                }
                if s.runwayTimedFlights > 0 {
                    GridRow { figure("Taxiing", DurationText(seconds: s.taxiSeconds)) }
                }
            }
            .padding(.top, 8)
            records(s.byDuration, key: "time") { f in
                let m = Int(((f.blockDuration ?? 0) / 60).rounded())
                return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
            }
        }
    }

    private func figure<V: View>(_ title: String, _ value: V) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.body).foregroundStyle(.white.opacity(0.55))
            value.font(.system(size: 26, weight: .light)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Airports, airlines, routes

    private func airportsSection(_ s: PassportStats) -> some View {
        let shown = more.contains("airports") ? s.airports : Array(s.airports.prefix(8))
        let top = Double(s.airports.first?.count ?? 1)
        return ReportSection(title: "Top Visited Airports", share: { Sharer.share(airportsSection(s).background(PassportPalette.page)) }) {
            BigFigure(value: "\(s.airports.count)", caption: "total airport\(s.airports.count == 1 ? "" : "s")", size: 52)
            Text("Connections under 8 hours count as one visit instead of two.")
                .font(.body).foregroundStyle(.white.opacity(0.55))
            VStack(spacing: 12) {
                ForEach(shown) { a in
                    RankBar(fraction: Double(a.count) / top, value: "\(a.count)", labelWidth: 64) {
                        Text(a.key).font(.body.weight(.semibold))
                    }
                }
            }
            .padding(.top, 8)
            if s.airports.count > 8 { ShowMoreButton(expanded: toggle("airports")) }
        }
    }

    private func airlinesSection(_ s: PassportStats) -> some View {
        let list = airlinesByDistance ? s.airlines.sorted { $0.value > $1.value } : s.airlines
        let top = max(1, airlinesByDistance ? (list.first?.value ?? 1) : Double(list.first?.count ?? 1))
        return ReportSection(title: "Top Airlines", share: { Sharer.share(airlinesSection(s).background(PassportPalette.page)) }) {
            BigFigure(value: "\(s.airlines.count)", caption: "total airline\(s.airlines.count == 1 ? "" : "s")", size: 52)
            HStack(spacing: 6) {
                pill("Flights", !airlinesByDistance) { airlinesByDistance = false }
                pill("Distance", airlinesByDistance) { airlinesByDistance = true }
            }
            VStack(spacing: 14) {
                ForEach(more.contains("airlines") ? list : Array(list.prefix(8))) { a in
                    RankBar(fraction: (airlinesByDistance ? a.value : Double(a.count)) / top,
                            value: airlinesByDistance ? units.format(km: a.value, compact: true) : "\(a.count)") {
                        AirlineLogo(code: a.key, size: 29)
                    }
                }
            }
            .padding(.top, 8)
            if list.count > 8 { ShowMoreButton(expanded: toggle("airlines")) }
        }
    }

    private func routesSection(_ s: PassportStats) -> some View {
        let list = routesByDistance ? s.routes.sorted { $0.value > $1.value } : s.routes
        let top = max(1, routesByDistance ? (list.first?.value ?? 1) : Double(list.first?.count ?? 1))
        return ReportSection(title: "Top Routes", share: { Sharer.share(routesSection(s).background(PassportPalette.page)) }) {
            BigFigure(value: "\(s.routes.count)", caption: "total route\(s.routes.count == 1 ? "" : "s")", size: 52)
            HStack(spacing: 6) {
                pill("Flights", !routesByDistance) { routesByDistance = false }
                pill("Distance", routesByDistance) { routesByDistance = true }
            }
            VStack(spacing: 12) {
                ForEach(more.contains("routes") ? list : Array(list.prefix(8))) { r in
                    RankBar(fraction: (routesByDistance ? r.value : Double(r.count)) / top,
                            value: routesByDistance ? units.format(km: r.value, compact: true) : "\(r.count)", labelWidth: 108) {
                        Text(r.key).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
            .padding(.top, 8)
            if list.count > 8 { ShowMoreButton(expanded: toggle("routes")) }
        }
    }

    // MARK: Countries

    private func countriesSection(_ s: PassportStats) -> some View {
        let shown = more.contains("countries") ? s.countries : Array(s.countries.prefix(3))
        return ReportSection(title: "Countries & Territories", share: { Sharer.share(countriesSection(s).background(PassportPalette.page)) }) {
            BigFigure(value: "\(s.countries.count)", caption: "total", size: 52)
            VStack(spacing: 0) {
                ForEach(shown) { c in
                    HStack(spacing: 18) {
                        FlagCircle(code: c.key, size: 29)
                        Text(c.label).font(.title3.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Text("\(c.count) flight\(c.count == 1 ? "" : "s")").font(.title3).foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.vertical, 16)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.white.opacity(0.12)).frame(height: 0.5).padding(.leading, 46)
                    }
                }
            }
            if s.countries.count > 3 { ShowMoreButton(expanded: toggle("countries")) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(s.regions, id: \.region) { r in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.region.rawValue).font(.headline).foregroundStyle(.white.opacity(0.6)).lineLimit(1).minimumScaleFactor(0.7)
                        HStack(alignment: .lastTextBaseline) {
                            Text("\(r.visited)").font(.title3.weight(.semibold))
                            Spacer()
                            Text(PassportFormat.percent(r.share)).font(.body).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                    .padding(12)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.18)))
                }
            }
            .padding(.top, 10)
        }
    }
}

/// "0,3x Around Earth" bar with the body's picture on the left.
struct YardstickBar: View {
    enum Kind { case earth, moon, sun }
    let kind: Kind
    let times: Double

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule().fill(PassportPalette.bar)
                    .frame(width: h + (g.size.width - h) * min(1, times))
                    .opacity(times > 0.005 ? 1 : 0)
                icon.frame(width: h - 8, height: h - 8).padding(.leading, 4)
                HStack(spacing: 6) {
                    Spacer()
                    Text("\(PassportFormat.multiple(times))x").fontWeight(.semibold)
                    Text(title).foregroundStyle(.white.opacity(0.75))
                }
                .font(.title3)
                .padding(.trailing, 22)
            }
        }
        .frame(height: 42)
    }

    private var title: String {
        switch kind {
        case .earth: "Around Earth"
        case .moon: "To the Moon"
        case .sun: "Around the Sun"
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch kind {
        case .earth:
            Image(systemName: "globe.europe.africa.fill")
                .resizable().scaledToFit()
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.green, Color(red: 0.2, green: 0.45, blue: 0.85))
                .background(Circle().fill(Color(red: 0.2, green: 0.45, blue: 0.85)).padding(2))
                .overlay(Circle().strokeBorder(Color(red: 0.75, green: 0.85, blue: 1), lineWidth: 3))
        case .moon:
            Circle().fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    ZStack {
                        Circle().fill(Color(white: 0.5)).frame(width: 12, height: 12).offset(x: -8, y: -6)
                        Circle().fill(Color(white: 0.55)).frame(width: 8, height: 8).offset(x: 9, y: 6)
                        Circle().fill(Color(white: 0.5)).frame(width: 6, height: 6).offset(x: 2, y: 12)
                    }
                }
        case .sun:
            Image(systemName: "sun.max.fill")
                .resizable().scaledToFit()
                .foregroundStyle(Color(red: 0.96, green: 0.72, blue: 0.25))
                .shadow(color: .orange, radius: 1)
        }
    }
}

/// The passport page: map, flags and the "MY CONTRAIL PASSPORT" card.
struct PassportPage: View {
    let stats: PassportStats
    let year: Int?
    var showsMap = false
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    var body: some View {
        VStack(spacing: 0) {
            if showsMap {
                VStack(spacing: 24) {
                    PlaneStrip(home: stats.home ?? "")
                    WorldMapView(flights: stats.flights)
                        .padding(.horizontal, 12)
                    flags
                }
                .padding(.top, 14)
                .padding(.bottom, 28)
                Line()
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .foregroundStyle(.white.opacity(0.25))
                    .frame(height: 1)
            }
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(year.map(String.init) ?? "MY") CONTRAIL PASSPORT")
                            .font(PassportType.title)
                            .tracking(1.2)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        PassportKindLine(font: PassportType.kind)
                            .foregroundStyle(PassportType.lavender)
                    }
                    Spacer(minLength: 12)
                    HoloBadge()
                }
                PassportFigures(stats: stats).id("figures")
                MachineReadableZone(stats: stats, year: year)
                    .padding(.horizontal, -12)
            }
            .padding(.horizontal, 26)
            .padding(.top, 30)
            .padding(.bottom, 10)
        }
        .background(
            LinearGradient(colors: [PassportPalette.purple, PassportPalette.purpleDeep], startPoint: .top, endPoint: .bottom)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: showsMap ? 28 : 0, topTrailingRadius: showsMap ? 28 : 0))
        )
        .foregroundStyle(.white)
    }

    private var flags: some View {
        let codes = stats.countries.map(\.key).prefix(12)
        return HStack(spacing: -12) {
            ForEach(Array(codes), id: \.self) { FlagCircle(code: $0, size: 32).overlay(Circle().strokeBorder(PassportPalette.purple, lineWidth: 2)) }
        }
    }
}

/// Flights / distance / time / airports / airlines in passport type:
/// two halves, the right half of the second row split in two.
struct PassportFigures: View {
    let stats: PassportStats
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 16) {
                cell("FLIGHTS", PassportNumber(value: "\(stats.flightCount)"))
                cell("FLIGHT DISTANCE", PassportNumber(distance: units.format(km: stats.distanceKm)))
            }
            HStack(alignment: .top, spacing: 16) {
                cell("FLIGHT TIME", PassportNumber(seconds: stats.flightSeconds))
                HStack(alignment: .top, spacing: 12) {
                    cell("AIRPORTS", PassportNumber(value: "\(stats.airports.count)"))
                    cell("AIRLINES", PassportNumber(value: "\(stats.airlines.count)"))
                }
            }
        }
    }

    private func cell<V: View>(_ title: String, _ value: V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(PassportType.label).tracking(1.1).foregroundStyle(PassportType.lavender)
                .lineLimit(1).minimumScaleFactor(0.6)
            value
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Passport type: tall narrow caps for titles and labels, heavy numbers
/// with hairline units ("12.614 km", "17h 39m").
enum PassportType {
    static let lavender = Color(red: 0.72, green: 0.68, blue: 1)
    static let title = Font.system(size: 24, weight: .medium).width(.condensed)
    static let kind = Font.system(size: 14, weight: .semibold).width(.condensed)
    static let label = Font.system(size: 15, weight: .regular).width(.condensed)
    static let mrz = Font.system(size: 13, weight: .light, design: .monospaced)
}

struct PassportNumber: View {
    var parts: [(String, Bool)]
    var size: CGFloat = 34

    init(value: String, size: CGFloat = 34) { parts = [(value, true)]; self.size = size }
    /// "130.393 km" → bold number, thin unit.
    init(distance: String, size: CGFloat = 34) {
        if let i = distance.lastIndex(of: " ") {
            parts = [(String(distance[..<i]), true), (" " + distance[distance.index(after: i)...], false)]
        } else { parts = [(distance, true)] }
        self.size = size
    }
    init(seconds: TimeInterval, size: CGFloat = 34) {
        let total = Int((seconds / 60).rounded())
        let h = total / 60, m = total % 60
        parts = h > 0 ? [("\(h)", true), ("h ", false), ("\(m)", true), ("m", false)] : [("\(m)", true), ("m", false)]
        self.size = size
    }

    var body: some View {
        parts.reduce(Text("")) { text, part in
            text + Text(part.0).font(.system(size: size, weight: part.1 ? .bold : .thin))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

/// Iridescent square with a plane, top right of the page.
struct HoloBadge: View {
    var size: CGFloat = 40
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.95), Color(red: 0.82, green: 0.78, blue: 1),
                                          Color(red: 0.72, green: 0.9, blue: 0.98), Color(red: 0.95, green: 0.92, blue: 1)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(
                Image(systemName: "airplane")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .rotationEffect(.degrees(-45))
                    .foregroundStyle(.white)
                    .shadow(color: Color(red: 0.5, green: 0.4, blue: 0.9).opacity(0.5), radius: 2)
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The machine-readable zone at the foot of the page, the first line
/// under a holographic security strip.
struct MachineReadableZone: View {
    let stats: PassportStats
    let year: Int?
    static let width = 44

    var body: some View {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "ddMMMyy"
        let today = f.string(from: .now).uppercased()
        let line1 = pad("\(year.map { "Y\($0)" } ?? "ALLTIME")<<<<MEMBER\(today)<<F\(stats.flightCount)<<A\(stats.airports.count)")
        let head = "ISSUED\(today)\(stats.home ?? "")", tail = "CONTRAIL"
        let line2 = head + String(repeating: "<", count: max(2, Self.width - head.count - tail.count)) + tail
        return VStack(alignment: .leading, spacing: 6) {
            Text(line1)
                .overlay { SecurityStrip().padding(.horizontal, -10).frame(height: 40) }
            Text(line2)
        }
        .font(PassportType.mrz)
        .foregroundStyle(.white.opacity(0.8))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityHidden(true)
    }

    private func pad(_ s: String) -> String {
        s.count >= Self.width ? String(s.prefix(Self.width)) : s + String(repeating: "<", count: Self.width - s.count)
    }
}

/// Cyan-to-magenta foil strip: chevrons at the ends, a dotted top edge,
/// a centre line and little marks, like the stripe on a banknote.
struct SecurityStrip: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, mid = h / 2
            let shade = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Color(red: 0.4, green: 0.9, blue: 1), Color(red: 0.6, green: 0.5, blue: 1), Color(red: 1, green: 0.4, blue: 0.9), Color(red: 0.6, green: 0.9, blue: 1)]),
                startPoint: .zero, endPoint: CGPoint(x: w, y: 0))
            var lines = Path()
            // Chevrons.
            for k in 0..<3 {
                let o = CGFloat(k) * 6
                lines.move(to: CGPoint(x: o, y: mid - 14)); lines.addLine(to: CGPoint(x: o + 14, y: mid)); lines.addLine(to: CGPoint(x: o, y: mid + 14))
                lines.move(to: CGPoint(x: w - o, y: mid - 14)); lines.addLine(to: CGPoint(x: w - o - 14, y: mid)); lines.addLine(to: CGPoint(x: w - o, y: mid + 14))
            }
            // Frame posts and the centre rule.
            for x in [30.0, w - 30] { lines.move(to: CGPoint(x: x, y: mid - 16)); lines.addLine(to: CGPoint(x: x, y: mid + 16)) }
            lines.move(to: CGPoint(x: 24, y: mid + 2)); lines.addLine(to: CGPoint(x: w - 24, y: mid + 2))
            ctx.stroke(lines, with: shade, lineWidth: 1.2)
            // Dotted edge along the top and dashes underneath.
            var dots = Path(), dashes = Path()
            var x: CGFloat = 36
            while x < w - 36 { dots.addRect(CGRect(x: x, y: mid - 15, width: 1.2, height: 1.2)); x += 7 }
            x = 40
            while x < w - 40 { dashes.addRect(CGRect(x: x, y: mid - 6, width: 9, height: 1)); x += 15 }
            ctx.fill(dots, with: shade)
            ctx.fill(dashes, with: shade)
            // Marks: bars, a block and stacked ticks.
            var marks = Path()
            for (fx, kind) in [(0.14, 0), (0.33, 1), (0.48, 1), (0.6, 2), (0.76, 0), (0.88, 0)] as [(CGFloat, Int)] {
                let mx = w * fx
                switch kind {
                case 2: marks.addRect(CGRect(x: mx, y: mid - 10, width: 9, height: 9))
                case 1: marks.addRect(CGRect(x: mx, y: mid - 9, width: 10, height: 1.5)); marks.addRect(CGRect(x: mx, y: mid - 5, width: 10, height: 1.5))
                default: for i in 0..<4 { marks.addRect(CGRect(x: mx, y: mid - 12 + CGFloat(i) * 3.5, width: 11, height: 1.5)) }
                }
            }
            ctx.fill(marks, with: shade)
        }
        .opacity(0.85)
        .allowsHitTesting(false)
    }
}

/// "✈ ✈ ● SKG ✈ ✈ …" strip across the top of the page.
struct PlaneStrip: View {
    let home: String
    var body: some View {
        // Drawn in an overlay so its natural width never widens the page.
        Color.clear.frame(height: 22).overlay(alignment: .center) { strip }.clipped()
    }

    private var strip: some View {
        HStack(spacing: 14) {
            ForEach(0..<16, id: \.self) { i in
                if i == 3 || i == 11, !home.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.right.circle.fill")
                        Text(home).fontWeight(.semibold)
                    }
                    .foregroundStyle(i == 3 ? PassportPalette.gold.opacity(0.8) : Color.cyan.opacity(0.8))
                    .fixedSize()
                } else {
                    Image(systemName: "airplane")
                        .foregroundStyle(i < 8 ? Color.pink.opacity(0.7) : Color.cyan.opacity(0.7))
                }
            }
        }
        .font(.headline)
        .fixedSize()
        .accessibilityHidden(true)
    }
}

struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: 0, y: rect.midY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}
