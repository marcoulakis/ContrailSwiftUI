//
//  PassportView.swift
//  Contrail
//
//  Lifetime travel stats and flight history.
//

import SwiftUI
import SwiftData

struct PassportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Query(sort: \TrackedFlight.departureDate, order: .reverse) private var flights: [TrackedFlight]
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles
    @State private var year: Int? = nil

    var body: some View {
        let past = flights.filter { $0.isPast() }
        let snapshots = past.map(\.snapshot)
        let years = FlightStats.years(in: snapshots)
        let filtered = year.map { y in past.filter { Calendar.current.component(.year, from: $0.departureDate) == y } } ?? past
        let stats = FlightStats(snapshots: filtered.map(\.snapshot))

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if years.count > 1 {
                        Picker("Year", selection: $year) {
                            Text("All time").tag(Int?.none)
                            ForEach(years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                        }
                        .pickerStyle(.segmented)
                    }

                    if stats.flightCount == 0 {
                        ContentUnavailableView("No completed flights",
                                               systemImage: "airplane.circle",
                                               description: Text("Flights you've taken show up here once they land."))
                            .padding(.top, 40)
                    } else {
                        hero(stats)
                        tiles(stats)
                        if let longest = stats.longest { recordCard(longest: longest, shortest: stats.shortest) }
                        RankedList(title: "Top airports", items: stats.airports, icon: "building.columns")
                        RankedList(title: "Airlines", items: stats.airlines, icon: "airplane")
                        RankedList(title: "Routes", items: stats.routes, icon: "point.topleft.down.to.point.bottomright.curvepath")
                        RankedList(title: "Aircraft", items: stats.aircraft, icon: "airplane.circle")
                        history(filtered)
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Passport")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func hero(_ s: FlightStats) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(year.map { "In \(String($0))" } ?? "All time")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.8))
            Text(units.format(km: s.distanceKm, compact: true))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("\(s.flightCount) flight\(s.flightCount == 1 ? "" : "s") • \(s.timesAroundEarth.formatted(.number.precision(.fractionLength(1))))× around the Earth")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(
            LinearGradient(colors: [Theme.route, Color(red: 0.12, green: 0.22, blue: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20)
        )
    }

    private func tiles(_ s: FlightStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            StatTile(title: "Hours aloft", value: Fmt.hoursAloft(s.airborneSeconds), icon: "clock")
            StatTile(title: "Airports", value: "\(s.airports.count)", icon: "mappin.and.ellipse")
            StatTile(title: "Countries", value: "\(s.countries.count)", icon: "globe")
            StatTile(title: "Airlines", value: "\(s.airlines.count)", icon: "airplane")
            StatTile(title: "On time", value: s.onTimeRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—", icon: "checkmark.seal")
            StatTile(title: "Avg. delay", value: s.averageDelayMinutes.map { Fmt.duration($0 * 60) } ?? "—", icon: "hourglass")
        }
    }

    private func recordCard(longest: FlightSnapshot, shortest: FlightSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Records").font(.headline)
            record("Longest", longest)
            if let shortest, shortest.id != longest.id { record("Shortest", shortest) }
        }
        .card()
    }

    private func record(_ title: String, _ s: FlightSnapshot) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text("\(s.departure.airport.code) → \(s.arrival.airport.code)").fontWeight(.semibold)
            Text(units.format(km: s.resolvedDistanceKm ?? 0)).foregroundStyle(.secondary).monospacedDigit()
        }
        .font(.subheadline)
    }

    private func history(_ flights: [TrackedFlight]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("History").font(.headline)
            ForEach(flights, id: \.key) { flight in
                Button {
                    appState.selectedFlightKey = flight.key
                    dismiss()
                } label: {
                    FlightRow(flight: flight).foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                if flight.key != flights.last?.key { Divider() }
            }
        }
        .card()
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
        }
        .card()
    }
}

private struct RankedList: View {
    let title: String
    let items: [FlightStats.Ranked]
    let icon: String
    @State private var expanded = false

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(title, systemImage: icon).font(.headline)
                    Spacer()
                    Text("\(items.count)").foregroundStyle(.secondary)
                }
                let maxCount = items.first?.count ?? 1
                ForEach(expanded ? items : Array(items.prefix(5))) { item in
                    HStack(spacing: 10) {
                        Text(item.key).font(.subheadline.weight(.bold)).frame(minWidth: 40, alignment: .leading)
                        if item.label != item.key {
                            Text(item.label).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Capsule().fill(Theme.route.opacity(0.7))
                            .frame(width: 60 * CGFloat(item.count) / CGFloat(maxCount), height: 6)
                        Text("\(item.count)").font(.subheadline).monospacedDigit().frame(minWidth: 22, alignment: .trailing)
                    }
                }
                if items.count > 5 {
                    Button(expanded ? "Show less" : "Show all") { withAnimation { expanded.toggle() } }
                        .font(.subheadline)
                }
            }
            .card()
        }
    }
}

#Preview {
    PassportView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
