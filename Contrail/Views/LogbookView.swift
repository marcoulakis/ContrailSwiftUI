//
//  LogbookView.swift
//  Contrail
//
//  Lifetime travel stats and flight history.
//

import SwiftUI
import SwiftData

struct LogbookView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \TrackedFlight.departureDate, order: .reverse) private var flights: [TrackedFlight]
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles
    @State private var year: Int? = nil

    var body: some View {
        let past = flights.filter { $0.isPast() }
        let years = FlightStats.years(in: past.map(\.snapshot))
        let filtered = year.map { y in past.filter { Calendar.current.component(.year, from: $0.departureDate) == y } } ?? past
        let stats = FlightStats(snapshots: filtered.map(\.snapshot))

        ScrollView {
                VStack(alignment: .leading, spacing: CT.Space.m) {
                    VStack(alignment: .leading, spacing: 0) {
                        Overline(text: "Every flight you've landed")
                        Text("Logbook").font(CT.Typography.title).foregroundStyle(CT.Palette.textPrimary)
                    }
                    .padding(.top, CT.Space.l)
                    if years.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: CT.Space.s) {
                                ChoiceChip(title: "All time", selected: year == nil) { year = nil }
                                ForEach(years, id: \.self) { y in
                                    ChoiceChip(title: String(y), selected: year == y) { year = y }
                                }
                            }
                        }
                    }

                    if stats.flightCount == 0 {
                        EmptyStateView(icon: "book.closed",
                                       title: "Your logbook is empty",
                                       message: "Flights appear here once they land.")
                            .ctCard()
                    } else {
                        hero(stats)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: CT.Space.m), GridItem(.flexible(), spacing: CT.Space.m), GridItem(.flexible())], spacing: CT.Space.m) {
                            StatTile(title: "Hours up", value: Fmt.hoursAloft(stats.airborneSeconds), icon: "clock.fill")
                            StatTile(title: "Airports", value: "\(stats.airports.count)", icon: "mappin.circle.fill")
                            StatTile(title: "Countries", value: "\(stats.countries.count)", icon: "globe.europe.africa.fill")
                            StatTile(title: "Airlines", value: "\(stats.airlines.count)", icon: "airplane")
                            StatTile(title: "On time", value: stats.onTimeRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—", icon: "checkmark.seal.fill")
                            StatTile(title: "Avg. delay", value: stats.averageDelayMinutes.map { Fmt.duration($0 * 60) } ?? "—", icon: "hourglass")
                        }
                        if let longest = stats.longest { records(longest: longest, shortest: stats.shortest) }
                        RankedCard(title: "Airports", icon: "mappin.circle.fill", items: stats.airports)
                        RankedCard(title: "Airlines", icon: "airplane", items: stats.airlines)
                        RankedCard(title: "Routes", icon: "arrow.triangle.swap", items: stats.routes)
                        RankedCard(title: "Aircraft", icon: "airplane.circle.fill", items: stats.aircraft)
                        Overline(text: "History · \(filtered.count)").padding(.top, CT.Space.s)
                        ForEach(filtered, id: \.key) { flight in
                            NavigationLink(value: flight.key) { FlightCard(flight: flight) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, CT.Space.l)
                .padding(.bottom, CT.Space.xxl)
        }
        .ctScreen()
        .toolbar(.hidden, for: .navigationBar)
    }

    private func hero(_ s: FlightStats) -> some View {
        VStack(alignment: .leading, spacing: CT.Space.s) {
            Overline(text: year.map { "Flown in \(String($0))" } ?? "Flown all time", color: .white.opacity(0.75))
            Text(units.format(km: s.distanceKm, compact: true))
                .font(CT.Typography.display)
                .foregroundStyle(.white)
            HStack(spacing: CT.Space.s) {
                heroChip("\(s.flightCount) flights")
                heroChip("\(s.timesAroundEarth.formatted(.number.precision(.fractionLength(1))))× Earth")
                if s.canceledCount > 0 { heroChip("\(s.canceledCount) canceled") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CT.Space.xl)
        .background(
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [CT.Palette.brand, CT.Palette.brandDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "globe.americas.fill")
                    .font(.system(size: 150))
                    .foregroundStyle(.white.opacity(0.08))
                    .offset(x: 40, y: -20)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: CT.Radius.card, style: .continuous))
    }

    private func heroChip(_ text: String) -> some View {
        Text(text)
            .font(CT.Typography.captionStrong)
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.18), in: Capsule())
    }

    private func records(longest: FlightSnapshot, shortest: FlightSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "Records", icon: "trophy.fill")
            record("Longest", longest)
            if let shortest, shortest.id != longest.id { record("Shortest", shortest) }
        }
        .ctCard()
    }

    private func record(_ title: String, _ s: FlightSnapshot) -> some View {
        HStack {
            Text(title).font(CT.Typography.body).foregroundStyle(CT.Palette.textSecondary)
            Spacer()
            Text("\(s.departure.airport.code) → \(s.arrival.airport.code)").font(CT.Typography.bodyStrong)
            Text(units.format(km: s.resolvedDistanceKm ?? 0))
                .font(CT.Typography.caption)
                .foregroundStyle(CT.Palette.textSecondary)
                .monospacedDigit()
        }
    }
}

private struct RankedCard: View {
    let title: String
    let icon: String
    let items: [FlightStats.Ranked]
    @State private var expanded = false

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: CT.Space.m) {
                CardHeader(title: title, icon: icon) {
                    Text("\(items.count)").font(CT.Typography.captionStrong).foregroundStyle(CT.Palette.textSecondary)
                }
                let maxCount = max(1, items.first?.count ?? 1)
                ForEach(Array((expanded ? items : Array(items.prefix(4))).enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: CT.Space.m) {
                        Text("\(index + 1)")
                            .font(CT.Typography.captionStrong)
                            .foregroundStyle(CT.Palette.textTertiary)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.key).font(CT.Typography.bodyStrong)
                                if item.label != item.key {
                                    Text(item.label).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary).lineLimit(1)
                                }
                                Spacer()
                                Text("\(item.count)").font(CT.Typography.captionStrong).monospacedDigit()
                            }
                            GeometryReader { geo in
                                Capsule().fill(CT.Palette.brandSoft)
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(CT.Palette.brand)
                                            .frame(width: geo.size.width * CGFloat(item.count) / CGFloat(maxCount))
                                    }
                            }
                            .frame(height: 4)
                        }
                    }
                    .foregroundStyle(CT.Palette.textPrimary)
                }
                if items.count > 4 {
                    Button(expanded ? "Show less" : "Show all \(items.count)") {
                        withAnimation(CT.Motion.standard) { expanded.toggle() }
                    }
                    .font(CT.Typography.captionStrong)
                    .foregroundStyle(CT.Palette.brand)
                }
            }
            .ctCard()
        }
    }
}

#Preview {
    NavigationStack { LogbookView() }
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
