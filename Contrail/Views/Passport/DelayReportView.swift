//
//  DelayReportView.swift
//  Contrail
//
//  "Delay Report": how late my flights were, the worst delay and airline,
//  then performance by bucket, airline and airport.
//

import SwiftUI

struct DelayReportView: View {
    let flights: [TrackedFlight]
    @State var year: Int?
    @Environment(\.dismiss) private var dismiss

    private var years: [Int] { FlightStats.years(in: flights.map(\.snapshot)) }
    private var selected: [TrackedFlight] {
        flights.filter { f in year.map { Calendar.current.component(.year, from: f.departureDate) == $0 } ?? true }
    }

    var body: some View {
        let s = PassportStats(flights: selected)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        DelayHero(stats: s, year: year)
                        ScrollChevron()
                    }
                    .background(LinearGradient(colors: [PassportPalette.redTop, PassportPalette.red, PassportPalette.redTop],
                                               startPoint: .top, endPoint: .bottom))
                    VStack(spacing: 0) {
                        performance(s)
                        airlines(s)
                        airports(s)
                        arrivals(s)
                    }
                    .background(PassportPalette.page)
                }
            }
            .modifier(DebugScrollTarget(proxy: proxy))
        }
        .background(PassportPalette.page.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportHeader(years: years, year: $year, pillFill: Color.white.opacity(0.1),
                         onClose: { dismiss() },
                         onShare: { Sharer.share(DelayHero(stats: s, year: year).background(PassportPalette.red)) }) {
                Text("Delay Report").font(.title3.weight(.bold))
            }
            .background(PassportPalette.redTop.ignoresSafeArea())
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    // MARK: Sections

    private func performance(_ s: PassportStats) -> some View {
        let m = s.cumulativeArrival
        let colors: [PassportStats.Bucket: Color] = [
            .early: Color(red: 0.27, green: 0.64, blue: 0.36), .onTime: Color(red: 0.47, green: 0.84, blue: 0.45),
            .late15: PassportPalette.yellow, .late30: .orange, .late45: PassportPalette.late,
            .canceled: Color(red: 0.75, green: 0.15, blue: 0.15), .diverted: .purple,
        ]
        let total = Double(max(1, s.bucketTotal))
        return ReportSection(title: "My Performance", share: { Sharer.share(performance(s).background(PassportPalette.page)) }) {
            VStack(alignment: .leading, spacing: 4) {
                BigFigure(value: PassportFormat.minutes(m), caption: m < 0 ? "early" : m == 0 ? "on time" : "late", size: 40)
                Text("cumulative arrival performance").font(.body).foregroundStyle(.white.opacity(0.55))
            }
            VStack(spacing: 14) {
                ForEach(PassportStats.Bucket.allCases) { b in
                    HStack(spacing: 16) {
                        Text(b.title).font(.subheadline.weight(.semibold)).lineLimit(1).frame(width: 100, alignment: .leading)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                let n = s.buckets[b] ?? 0
                                if n > 0 {
                                    Capsule().fill(colors[b] ?? .gray).frame(width: max(28, g.size.width * Double(n) / total))
                                }
                            }
                        }
                        .frame(height: 14)
                    }
                }
            }
            .padding(.top, 10)
        }
    }

    private func airlines(_ s: PassportStats) -> some View {
        ReportSection(title: "Airline Performance", share: { Sharer.share(airlines(s).background(PassportPalette.page)) }) {
            BigFigure(value: PassportFormat.percent(s.lateArrivalShare), caption: "late arrivals", size: 40)
            VStack(spacing: 16) {
                ForEach(s.airlineLate) { a in
                    shareRow(part: a.part, of: a.count) {
                        AirlineLogo(code: a.key, size: 22)
                        Text(a.label).font(.body.weight(.semibold)).lineLimit(1)
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    private func airports(_ s: PassportStats) -> some View {
        ReportSection(title: "Airport Performance", share: { Sharer.share(airports(s).background(PassportPalette.page)) }) {
            BigFigure(value: PassportFormat.percent(s.lateDepartureShare), caption: "late departures", size: 40)
            VStack(spacing: 16) {
                ForEach(s.airportLate) { a in
                    shareRow(part: a.part, of: a.count) {
                        if !a.label.isEmpty { FlagCircle(code: a.label, size: 22) }
                        Text(a.key).font(.body.weight(.semibold))
                    }
                }
            }
            .padding(.top, 8)
        }
    }

    private func shareRow<L: View>(part: Int, of total: Int, @ViewBuilder label: () -> L) -> some View {
        let f = total == 0 ? 0 : Double(part) / Double(total)
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                label()
                Spacer()
                Text(PassportFormat.percent(f)).font(.body.weight(.semibold)).monospacedDigit()
                Text("(\(part)/\(total))").font(.body).foregroundStyle(.white.opacity(0.55)).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    if f > 0 { Capsule().fill(PassportPalette.late).frame(width: max(16, g.size.width * f)) }
                }
            }
            .frame(height: 12)
        }
    }

    private func arrivals(_ s: PassportStats) -> some View {
        ReportSection(title: "Arrival Delays", share: { Sharer.share(arrivals(s).background(PassportPalette.page)) }) {
            BigFigure(value: "\(s.delayedCount)", caption: "total", size: 40)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 16) {
                ForEach(s.delays) { d in
                    GridRow {
                        AirlineLogo(code: d.flight.airlineCode, size: 22)
                        Text(FlightNumber.display(d.flight.number)).font(.body.weight(.semibold))
                        Text(PassportFormat.minutes(d.minutes)).font(.body.weight(.semibold)).foregroundStyle(PassportPalette.late)
                        Text("\(d.flight.departure.airport.code)-\(d.flight.arrival.airport.code)").font(.body).foregroundStyle(.white.opacity(0.55))
                        Text(PassportFormat.day(d.flight)).font(.body).foregroundStyle(.white.opacity(0.55))
                            .gridColumnAlignment(.trailing)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
            }
            .padding(.top, 8)
        }
    }
}

/// The red top of the report.
struct DelayHero: View {
    let stats: PassportStats
    let year: Int?

    var body: some View {
        let s = stats
        VStack(alignment: .leading, spacing: 26) {
            VStack(spacing: 10) {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 6).fill(PassportPalette.yellow).frame(width: 28, height: 28)
                        .overlay(Image(systemName: "airplane.arrival").font(.headline).foregroundStyle(PassportPalette.redTop))
                    Spacer()
                    Text("\(year.map(String.init) ?? "All-Time") Delay Report")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(PassportPalette.yellow)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Rectangle().fill(PassportPalette.yellow).frame(height: 3)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(PassportFormat.percent(s.delayedShare)).font(.system(size: 44, weight: .bold))
                Text("My flights delayed").font(.title2.weight(.bold))
                Text("\(s.delayedCount) of my \(s.arrivals) flight\(s.arrivals == 1 ? "" : "s") arrived later than scheduled")
                    .font(.body)
                    .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
            }

            VStack(alignment: .leading, spacing: 10) {
                SplitFlap(text: s.minutesLost >= 1000 ? "\(s.minutesLost / 60)HRS" : "\(s.minutesLost)MIN",
                          bright: s.minutesLost >= 1000 ? "\(s.minutesLost / 60)".count : "\(s.minutesLost)".count)
                Text("Lost to Delays").font(.title2.weight(.bold))
                if s.delayedCount > 0 {
                    Text("Delayed flights averaged \(PassportFormat.minutes(s.averageDelay)) late")
                        .font(.body).foregroundStyle(.white.opacity(0.6))
                }
            }

            if let worst = s.worstDelay {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Worst Delay").font(.title2.weight(.bold))
                    LEDBoard(cells: ["\(worst.minutes) MIN", worst.flight.number.replacingOccurrences(of: " ", with: ""),
                                     "\(worst.flight.departure.airport.code)-\(worst.flight.arrival.airport.code)"])
                }
            }

            if let airline = s.airlineLateMinutes.first {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Worst Airline").font(.title2.weight(.bold))
                    Text("\(airline.label) • \(PassportFormat.minutes(airline.count)) late in total")
                        .font(.body).foregroundStyle(.white.opacity(0.6))
                    WorstAirlineBars(items: Array(s.airlineLateMinutes.prefix(4)))
                        .padding(.top, 14)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .foregroundStyle(.white)
    }
}

/// Departure-board tiles: "25MIN" with the number bright.
struct SplitFlap: View {
    let text: String
    let bright: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(text.enumerated()), id: \.offset) { i, ch in
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.08, blue: 0.07), Color(red: 0.3, green: 0.05, blue: 0.05)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.black.opacity(0.6), lineWidth: 2))
                    Text(String(ch))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(i < bright ? Color.white : Color.white.opacity(0.28))
                        .minimumScaleFactor(0.4)
                    Rectangle().fill(Color.black.opacity(0.55)).frame(height: 2)
                }
                .frame(width: 40, height: 54)
            }
        }
        .accessibilityLabel(text)
    }
}

/// Dot-matrix style board.
struct LEDBoard: View {
    let cells: [String]

    var body: some View {
        HStack(spacing: 26) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, c in
                Text(c)
                    .foregroundStyle(i == 0 ? Color.white.opacity(0.9) : PassportPalette.yellow)
            }
        }
        .font(.system(size: 17, weight: .bold, design: .monospaced))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.2, green: 0.02, blue: 0.02), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.black.opacity(0.6), lineWidth: 2))
    }
}

/// Minutes late per airline as side-by-side blocks; the worst shows its tail.
struct WorstAirlineBars: View {
    let items: [PassportStats.Item]

    var body: some View {
        let total = Double(max(1, items.reduce(0) { $0 + $1.count }))
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, a in
                    // Each bar gets a minimum, the rest is shared by minutes, so they always fit.
                    let avail = g.size.width - Double(items.count - 1) * 6
                    let extra = avail - 52 * Double(items.count)
                    let w = extra > 0 ? 52 + extra * Double(a.count) / total : avail / Double(items.count)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            Rectangle().fill(PassportPalette.late).frame(width: 3, height: 28)
                            Text(PassportFormat.minutes(a.count)).font(.headline).foregroundStyle(PassportPalette.late)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Spacer(minLength: 20)
                        Rectangle().fill(i == 0 ? PassportPalette.late : Color(red: 0.78, green: 0.22, blue: 0.17))
                            .frame(height: 64)
                            .overlay {
                                if i == 0 {
                                    TailImage(airline: a.key)
                                } else {
                                    Text(a.key).font(.title3.weight(.bold)).foregroundStyle(.white.opacity(0.85))
                                }
                            }
                            .clipped()
                    }
                    .frame(width: w)
                }
            }
        }
        .frame(height: 130)
    }
}

/// The back of the airline's plane: its tail fin, from the livery picture.
struct TailImage: View {
    let airline: String
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { g in
            if let image {
                // The tail sits in the right third of the side view.
                let width = g.size.width * 2.4
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: width)
                    .offset(x: -width * 0.62, y: g.size.height - width / image.size.width * image.size.height * 0.88)
            }
        }
        .task(id: airline) {
            if let r = Liveries.request(airline: airline, aircraft: nil) { image = await Liveries.image(for: r) }
        }
    }
}
