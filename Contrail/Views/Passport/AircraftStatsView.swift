//
//  AircraftStatsView.swift
//  Contrail
//
//  "Aircraft Stats": how many planes, the newest and oldest, and every type
//  flown drawn side by side at its real relative length.
//

import SwiftUI

struct AircraftStatsView: View {
    let flights: [TrackedFlight]
    @State var year: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var ages: [String: AircraftDetails] = [:]

    private var years: [Int] { FlightStats.years(in: flights.map(\.snapshot)) }
    private var selected: [TrackedFlight] {
        flights.filter { f in year.map { Calendar.current.component(.year, from: f.departureDate) == $0 } ?? true }
    }

    var body: some View {
        let s = PassportStats(flights: selected)
        ScrollView {
            AircraftStatsBody(stats: s, ages: ages)
                .padding(.bottom, 70)
        }
        .background(AircraftBackground().ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            ReportHeader(years: years, year: $year, tint: PassportPalette.navy, pillFill: Color.white.opacity(0.55),
                         onClose: { dismiss() },
                         onShare: { Sharer.share(AircraftStatsBody(stats: s, ages: ages).background(AircraftBackground()), dark: false) }) {
                Text("Aircraft Stats").font(.title3.weight(.bold))
            }
        }
        .environment(\.colorScheme, .light)
        .task(id: s.registrations) {
            var found: [String: AircraftDetails] = [:]
            for reg in s.registrations {
                if let a = await FlightInsights.shared.cachedAircraft(registration: reg) { found[reg] = a }
            }
            ages = found
        }
    }
}

struct AircraftStatsBody: View {
    let stats: PassportStats
    let ages: [String: AircraftDetails]

    private var dated: [(details: AircraftDetails, year: Int, age: Double)] {
        ages.values.compactMap { a in
            guard let first = a.firstFlight else { return nil }
            let age = a.ageYears ?? Date.now.timeIntervalSince(first) / (365.25 * 86_400)
            return (a, Calendar.current.component(.year, from: first), age)
        }
        .sorted { $0.age < $1.age }
    }

    var body: some View {
        let s = stats
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 10) {
                column("Total Aircraft", value: "\(s.aircraftTotal)", sub: nil,
                       tag: s.topMaker.map { "\(PassportFormat.percent($0.share)) \($0.name)" })
                if let newest = dated.first {
                    column("Newest Aircraft", value: years(newest.age), sub: String(newest.year),
                           tag: newest.details.model.map(AircraftModels.shortName))
                }
                if let oldest = dated.last, dated.count > 1 {
                    column("Oldest Aircraft", value: years(oldest.age), sub: String(oldest.year),
                           tag: oldest.details.model.map(AircraftModels.shortName))
                }
            }
            .padding(.horizontal, 18)

            if let top = s.aircraft.first {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Most flown aircraft").font(.title3.weight(.semibold))
                    Text(AircraftModels.shortName(top.key)).font(.system(size: 44, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text("\(flights(top.count))\(top.value >= 3600 ? " • \(Int((top.value / 3600).rounded())) hours" : "")")
                        .font(.title3).foregroundStyle(PassportPalette.navy.opacity(0.75))
                }
                .padding(.horizontal, 22)
                let longest = s.aircraft.map { AircraftModels.length(AircraftModels.key(for: $0.key) ?? "") }.max() ?? 40
                GeometryReader { g in
                    let f = AircraftModels.length(AircraftModels.key(for: top.key) ?? "") / longest
                    // One scale for every plane (the longest type = 85% of the width),
                    // so sizes compare; long ones may run off the edge.
                    PlaneSide(model: top.key, airline: top.label)
                        .frame(width: g.size.width * 0.85 * f)
                        .padding(.leading, 18)
                }
                .frame(height: 110)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(s.aircraft.dropFirst().prefix(8).enumerated()), id: \.element.id) { i, a in
                        GeometryReader { g in
                            // Stepped to the right in order, true to scale, free to run off the edge.
                            let indent = Double(min(i, 3)) * g.size.width * 0.07
                            let label = g.size.width * 0.27
                            let f = AircraftModels.length(AircraftModels.key(for: a.key) ?? "") / longest
                            HStack(alignment: .center, spacing: 0) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(AircraftModels.shortName(a.key)).font(.title3.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                                    Text(flights(a.count)).font(.body).foregroundStyle(PassportPalette.navy.opacity(0.7))
                                }
                                .frame(width: label, alignment: .leading)
                                PlaneSide(model: a.key, airline: nil)
                                    .frame(width: g.size.width * 0.85 * f)
                                    .fixedSize()
                            }
                            .padding(.leading, 22 + indent)
                        }
                        .frame(height: 70)
                    }
                }
                .clipped()
            } else {
                Text("Aircraft types appear here once your flights have them.")
                    .font(.body).foregroundStyle(PassportPalette.navy.opacity(0.7))
                    .padding(.horizontal, 22)
            }
        }
        .foregroundStyle(PassportPalette.navy)
        .padding(.top, 10)
    }

    private func flights(_ n: Int) -> String { "\(n) flight\(n == 1 ? "" : "s")" }
    private func years(_ age: Double) -> String {
        let n = Int(age.rounded())
        return "\(n) year\(n == 1 ? "" : "s")"
    }

    private func column(_ title: String, value: String, sub: String?, tag: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(value).font(.system(size: 29, weight: .regular)).lineLimit(1).minimumScaleFactor(0.5)
            if let sub { Text(sub).font(.body).foregroundStyle(PassportPalette.navy.opacity(0.7)) }
            if let tag {
                Text(tag)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(PassportPalette.navy.opacity(0.7))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Side view of a type: painted when the airline is known, else white.
struct PlaneSide: View {
    let model: String
    let airline: String?
    @State private var image: UIImage?

    private var request: LiveryRequest? {
        airline.flatMap { $0.isEmpty ? nil : Liveries.request(airline: $0, aircraft: model) } ?? Liveries.request(aircraft: model)
    }

    var body: some View {
        Group {
            if let image = image ?? request.flatMap(Liveries.cached) {
                Image(uiImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .shadow(color: PassportPalette.navy.opacity(0.25), radius: 6, y: 6)
            } else {
                PlaneIcon(theme: .classic, size: 43, heading: 90).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: request) {
            guard let request else { return }
            image = await Liveries.image(for: request)
        }
    }
}

/// Lavender sky fading into a blueprint grid.
struct AircraftBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.86, green: 0.92, blue: 0.99), Color(red: 0.75, green: 0.76, blue: 0.97),
                                    Color(red: 0.52, green: 0.69, blue: 0.93), Color(red: 0.2, green: 0.43, blue: 0.75)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                var grid = Path()
                let step: CGFloat = 22
                var x: CGFloat = 0
                while x < size.width { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                var y: CGFloat = 0
                while y < size.height { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                ctx.stroke(grid, with: .color(.white.opacity(0.12)), lineWidth: 0.6)
            }
            .mask(LinearGradient(colors: [.clear, .clear, .white], startPoint: .top, endPoint: .bottom))
        }
    }
}
