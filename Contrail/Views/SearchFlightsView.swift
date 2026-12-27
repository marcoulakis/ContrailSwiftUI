//
//  SearchFlightsView.swift
//  Contrail
//
//  The Search tab. One field for airlines, airports and flight numbers:
//  "IB" lists Iberia, "Madrid" or "MAD" lists the airport, "IB3166" offers
//  the flight. Airlines show their logo, airports their country flag.
//

import SwiftUI
import SwiftData
import MapKit

struct SearchFlightsView: View {
    @State private var query = ""
    @State private var path: [SearchRoute] = []

    private let popularAirlines = ["LA", "G3", "AD", "IB", "TP", "UA", "AA", "LH"]
    private let popularAirports = ["GRU", "GIG", "MAD", "LIS", "JFK", "MIA"]

    var body: some View {
        let results = Directory.search(query)

        NavigationStack(path: $path) {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        ForEach(popularAirlines.compactMap(Directory.airline(iata:))) { airlineRow($0) }
                    } header: {
                        Text("Popular Airlines")
                    } footer: {
                        Text("Tap an airline, then type the flight number.")
                    }
                    Section("Popular Airports") {
                        ForEach(popularAirports.compactMap { code in Directory.airports.first { $0.iata == code } }, id: \.iata) { airportRow($0) }
                    }
                } else {
                    if let number = results.flightNumber {
                        Section("Flight") {
                            NavigationLink(value: SearchRoute.flight(number)) {
                                HStack(spacing: 12) {
                                    AirlineLogo(code: String(FlightNumber.display(number).prefix(while: { $0 != " " })), size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(FlightNumber.display(number)).font(.headline)
                                        Text(airlineName(for: number) ?? "Look up this flight")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    if !results.airlines.isEmpty {
                        Section("Airlines") {
                            ForEach(results.airlines.prefix(8)) { airlineRow($0) }
                        }
                    }
                    if !results.airports.isEmpty {
                        Section("Airports") {
                            ForEach(results.airports.prefix(8), id: \.iata) { airportRow($0) }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty && results.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Airline, airport or flight number")
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .onSubmit(of: .search) {
                if let number = results.flightNumber { path.append(.flight(number)) }
            }
            .navigationDestination(for: SearchRoute.self) { route in
                switch route {
                case .flight(let number): FlightLookupView(number: number)
                case .airport(let code): AirportView(code: code)
                }
            }
        }
    }

    private func airlineName(for number: String) -> String? {
        let prefix = FlightNumber.display(number).split(separator: " ").first.map(String.init) ?? ""
        return Directory.airline(iata: prefix)?.name
    }

    private func airlineRow(_ airline: AirlineEntry) -> some View {
        Button {
            // Prefill the code so the user only has to type the number.
            query = airline.iata + " "
        } label: {
            HStack(spacing: 12) {
                AirlineLogo(code: airline.iata, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(airline.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text(airline.codesLabel).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "text.cursor").foregroundStyle(.tertiary)
            }
        }
    }

    private func airportRow(_ airport: AirportInfo) -> some View {
        NavigationLink(value: SearchRoute.airport(airport.iata)) {
            HStack(spacing: 12) {
                AirportFlag(airport: airport, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(airport.name).font(.body.weight(.medium)).lineLimit(1)
                    Text([airport.iata, airport.icao, airport.city].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

enum SearchRoute: Hashable {
    case flight(String)
    case airport(String)
}

// MARK: - Flight lookup

/// Looks a flight number up for a chosen day and lets the user track a leg.
struct FlightLookupView: View {
    let number: String
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Query private var existing: [TrackedFlight]

    @State private var date = Date.now
    @State private var results: [FlightSnapshot] = []
    @State private var isSearching = false
    @State private var error: String?
    @State private var searched = false

    var body: some View {
        List {
            Section {
                Picker("Day", selection: quickDay) {
                    Text("Yesterday").tag(-1)
                    Text("Today").tag(0)
                    Text("Tomorrow").tag(1)
                }
                .pickerStyle(.segmented)
                DatePicker("Departure Date", selection: $date, displayedComponents: .date)
            } footer: {
                Text("Local departure date. Data from \(ProviderFactory.current().displayName).")
            }

            if isSearching {
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            }

            if let error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    if error == ProviderError.missingAPIKey.errorDescription {
                        Button("Open Settings") { appState.showingSettings = true }
                    }
                }
            }

            if !results.isEmpty {
                Section(results.count > 1 ? "Choose Your Leg" : "Flight") {
                    ForEach(results) { s in
                        Button { add(s) } label: { ResultRow(snapshot: s, added: isAdded(s)) }
                            .disabled(isAdded(s))
                            .foregroundStyle(.primary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        .overlay {
            if searched && results.isEmpty && error == nil && !isSearching {
                ContentUnavailableView("No Flights",
                                       systemImage: "airplane.circle",
                                       description: Text("\(FlightNumber.display(number)) doesn't operate on this day."))
            }
        }
        .navigationTitle(FlightNumber.display(number))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: date) { await search() }
    }

    private var quickDay: Binding<Int> {
        Binding(
            get: { (-1...1).first { Calendar.current.isDate(date, inSameDayAs: offsetDate($0)) } ?? 99 },
            set: { date = offsetDate($0) }
        )
    }

    private func offsetDate(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: .now)! }

    private func isAdded(_ s: FlightSnapshot) -> Bool { existing.contains { $0.key == s.id } }

    private func search() async {
        isSearching = true
        error = nil
        defer { isSearching = false; searched = true }
        do {
            results = try await ProviderFactory.current().flights(number: number, on: date)
                .sorted { ($0.departure.scheduled ?? .distantFuture) < ($1.departure.scheduled ?? .distantFuture) }
        } catch {
            results = []
            self.error = error.localizedDescription
        }
    }

    private func add(_ snapshot: FlightSnapshot) {
        guard !isAdded(snapshot) else { return }
        let flight = TrackedFlight(snapshot: snapshot)
        context.insert(flight)
        try? context.save()
        appState.open(flight.key)
    }
}

private struct ResultRow: View {
    let snapshot: FlightSnapshot
    let added: Bool

    var body: some View {
        let s = snapshot
        HStack(spacing: 12) {
            AirlineLogo(code: s.airlineCode, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(s.departure.airport.code) → \(s.arrival.airport.code)").font(.headline)
                Text("\(s.departure.airport.displayCity) to \(s.arrival.airport.displayCity)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("\(Fmt.time(s.departure.scheduled, in: s.departure.airport.timeZone)) – \(Fmt.time(s.arrival.scheduled, in: s.arrival.airport.timeZone)) · \(s.airline.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: added ? "checkmark.circle.fill" : "plus.circle.fill")
                .font(.title2)
                .foregroundStyle(added ? Color.green : Color.accentColor)
                .accessibilityLabel(added ? "Added" : "Track flight")
        }
    }
}

// MARK: - Airport

/// Airport info: location, local time, and the user's flights touching it.
struct AirportView: View {
    let code: String
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        if let airport = Directory.airports.first(where: { $0.iata == code }) {
            let mine = flights.filter { [$0.snapshot.departure.airport.code, $0.snapshot.arrival.airport.code].contains(code) }
            List {
                if let c = airport.coordinate {
                    Section {
                        Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 12_000, longitudinalMeters: 12_000))) {
                            Marker(airport.iata, systemImage: "airplane", coordinate: c).tint(Color.accentColor)
                        }
                        .mapStyle(.hybrid(elevation: .realistic))
                        .frame(height: 220)
                        .listRowInsets(EdgeInsets())
                    }
                }
                Section {
                    HStack(spacing: 12) {
                        AirportFlag(airport: airport, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(airport.name).font(.title3.weight(.semibold))
                            Text(airport.city ?? "").foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    LabeledContent("IATA", value: airport.iata)
                    LabeledContent("ICAO", value: airport.icao ?? "—")
                    TimelineView(.periodic(from: .now, by: 30)) { ctx in
                        LabeledContent("Local Time", value: Fmt.time(ctx.date, in: airport.timeZone))
                    }
                    LabeledContent("Time Zone", value: airport.timeZone.abbreviation() ?? airport.timeZone.identifier)
                }
                if !mine.isEmpty {
                    Section("Your Flights") {
                        ForEach(mine, id: \.key) { FlightRow(flight: $0) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .navigationTitle(airport.iata)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("Unknown Airport", systemImage: "questionmark.circle")
        }
    }
}

#Preview {
    SearchFlightsView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
