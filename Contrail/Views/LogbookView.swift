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

        NavigationStack(path: Bindable(appState).logbookPath) {
            List {
                if stats.flightCount > 0 {
                    Section { summary(stats) }
                    Section { statsGrid(stats) }
                    Section("Records") {
                        if let longest = stats.longest { record("Longest Flight", longest) }
                        if let shortest = stats.shortest, shortest.id != stats.longest?.id { record("Shortest Flight", shortest) }
                    }
                    ranked("Top Airports", stats.airports)
                    ranked("Airlines", stats.airlines)
                    ranked("Routes", stats.routes)
                    ranked("Aircraft", stats.aircraft)
                    Section("History") {
                        ForEach(filtered, id: \.key) { flight in
                            NavigationLink(value: flight.key) { FlightRow(flight: flight) }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay {
                if stats.flightCount == 0 {
                    ContentUnavailableView("No Flights Yet",
                                           systemImage: "book.closed",
                                           description: Text("Flights you take appear here after they land."))
                }
            }
            .navigationTitle("Logbook")
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(title: "Logbook") {
                    if years.count > 1 {
                        Menu {
                            Picker("Year", selection: $year) {
                                Text("All Time").tag(Int?.none)
                                ForEach(years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                            }
                        } label: {
                            Label(year.map { String($0) } ?? "All Time", systemImage: "calendar")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 14)
                                .frame(height: 40)
                                .glassCapsule()
                        }
                    }
                    HeaderIconButton(symbol: "gearshape", label: "Settings") { appState.showingSettings = true }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { FlightDestination(key: $0) }
            .navigationDestination(for: SearchRoute.self) { route in
                switch route {
                case .flight(let number): FlightLookupView(number: number)
                case .airport(let code): AirportView(code: code)
                case .route: RouteSearchView()
                }
            }
        }
    }

    private func summary(_ s: FlightStats) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(year.map { "Distance in \(String($0))" } ?? "Total Distance")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(units.format(km: s.distanceKm, compact: true))
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .monospacedDigit()
            Text("\(s.flightCount) flight\(s.flightCount == 1 ? "" : "s") · \(s.timesAroundEarth.formatted(.number.precision(.fractionLength(1))))× around the Earth")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private func statsGrid(_ s: FlightStats) -> some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 16) {
            GridRow {
                cell("Hours", Fmt.hoursAloft(s.airborneSeconds), "clock")
                cell("Airports", "\(s.airports.count)", "building.2")
                cell("Countries", "\(s.countries.count)", "globe")
            }
            GridRow {
                cell("Airlines", "\(s.airlines.count)", "airplane")
                cell("On Time", s.onTimeRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—", "checkmark.seal")
                cell("Avg. Delay", s.averageDelayMinutes.map { Fmt.duration($0 * 60) } ?? "—", "hourglass")
            }
        }
        .padding(.vertical, 6)
    }

    private func cell(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).font(.footnote).foregroundStyle(Color.accentColor)
            Text(value).font(.title3.weight(.semibold)).fontDesign(.rounded).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func record(_ title: String, _ s: FlightSnapshot) -> some View {
        LabeledContent(title) {
            VStack(alignment: .trailing) {
                Text("\(s.departure.airport.code) → \(s.arrival.airport.code)").foregroundStyle(.primary)
                Text(units.format(km: s.resolvedDistanceKm ?? 0)).font(.caption)
            }
        }
    }

    @ViewBuilder
    private func ranked(_ title: String, _ items: [FlightStats.Ranked]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items.prefix(5)) { item in
                    LabeledContent {
                        Text("\(item.count)").monospacedDigit()
                    } label: {
                        if item.label != item.key {
                            Text(item.key).fontWeight(.semibold) + Text("  \(item.label)").foregroundStyle(.secondary)
                        } else {
                            Text(item.key)
                        }
                    }
                }
                if items.count > 5 {
                    NavigationLink("Show All \(items.count)") {
                        List(items) { item in
                            LabeledContent(item.label == item.key ? item.key : "\(item.key)  \(item.label)", value: "\(item.count)")
                        }
                        .navigationTitle(title)
                    }
                }
            }
        }
    }
}

#Preview {
    LogbookView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
