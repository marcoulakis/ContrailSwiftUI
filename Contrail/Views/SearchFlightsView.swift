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
    @Environment(AppState.self) private var appState
    @State private var query = ""
    @State private var path: [SearchRoute] = []
    @State private var importingCalendar = false
    @FocusState private var searchFocused: Bool

    /// Long-running real flight numbers for "Surprise Me".
    private let surprises = ["QF1", "SQ22", "EK215", "LA8084", "IB6251", "TP82", "BA15", "AF6", "LH400", "TK1", "QR701", "NZ1", "CX888", "JL5", "AA100", "UA1"]

    private let popularAirlines = ["LA", "G3", "AD", "IB", "TP", "UA", "AA", "LH"]
    private let popularAirports = ["GRU", "GIG", "MAD", "LIS", "JFK", "MIA"]

    var body: some View {
        let results = Directory.search(query)

        NavigationStack(path: $path) {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        NavigationLink(value: SearchRoute.route) {
                            Label("By Route", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        }
                        Button { searchFocused = true } label: {
                            Label("By Flight Number", systemImage: "number")
                        }
                        .foregroundStyle(.primary)
                    }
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
                    Section("More Ways to Add") {
                        Button { importingCalendar = true } label: {
                            moreRow("From Calendar", "Finds flight numbers in your events, on this iPhone", "calendar.badge.plus")
                        }
                        Button { path.append(.flight(surprises.randomElement()!)) } label: {
                            moreRow("Surprise Me", "Follow a random long-haul flight", "dice.fill")
                        }
                    }
                    .foregroundStyle(.primary)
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
                        prompt: "Iberia, MAD or IB3166")
            .modifier(SearchFocus(focused: $searchFocused))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .onSubmit(of: .search) {
                if let number = results.flightNumber { path.append(.flight(number)) }
            }
            #if DEBUG
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "-lookup"), i + 1 < args.count, path.isEmpty { path = [.flight(args[i + 1])] }
            }
            #endif
            .navigationDestination(for: SearchRoute.self) { route in
                switch route {
                case .flight(let number): FlightLookupView(number: number)
                case .airport(let code): AirportView(code: code)
                case .route: RouteSearchView()
                }
            }
            .sheet(isPresented: $importingCalendar) { CalendarImportView() }
        }
    }

    private func moreRow(_ title: String, _ detail: String, _ symbol: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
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
        Button { appState.openAirport(airport) } label: {
            HStack(spacing: 12) {
                AirportFlag(airport: airport, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(airport.name).font(.body.weight(.medium)).lineLimit(1)
                    Text([airport.iata, airport.icao, airport.city].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
            .contentShape(Rectangle())
        }
    }
}

/// Lets "By Flight Number" focus the search field on iOS 18+.
private struct SearchFocus: ViewModifier {
    var focused: FocusState<Bool>.Binding
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) { content.searchFocused(focused) } else { content }
    }
}

enum SearchRoute: Hashable {
    case flight(String)
    case airport(String)
    case route
}

// MARK: - Flight lookup

/// Pick the day, then the leg to track.
struct FlightLookupView: View {
    let number: String
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Query private var existing: [TrackedFlight]

    @State private var date: Date?
    @State private var results: [FlightSnapshot] = []

    init(number: String, date: Date? = nil) {
        self.number = number
        _date = State(initialValue: date)
    }

    @State private var isSearching = false
    @State private var error: String?
    @State private var searched = false

    var body: some View {
        Group {
            if let date {
                results(for: date)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Which day does it leave?").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                    DayPicker(selected: nil, marked: markedDays) { self.date = $0 }
                }
                .padding(.top, 8)
            }
        }
        .navigationTitle(FlightNumber.display(number))
        .expandsSheet()
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Days the user already has this flight number.
    private var markedDays: Set<DateComponents> {
        let n = FlightNumber.normalize(number)
        return Set(existing.filter { $0.flightNumber == n }.map { Calendar.current.dateComponents([.year, .month, .day], from: $0.departureDate) })
    }

    private func results(for date: Date) -> some View {
        List {
            Section {
                Button { self.date = nil; results = []; searched = false } label: {
                    HStack {
                        Label(date.formatted(.dateTime.weekday(.wide).day().month(.wide)), systemImage: "calendar")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("Change").foregroundStyle(Color.accentColor)
                    }
                }
            } footer: {
                Text("Local departure day. Data from \(ProviderFactory.current().displayName).")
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
                        Button { add(s) } label: { FlightResultRow(snapshot: s, added: isAdded(s)) }
                            .disabled(isAdded(s))
                            .foregroundStyle(.primary)
                    }
                }
            }

            if searched && !isSearching && error != ProviderError.missingAPIKey.errorDescription {
                Section {
                    NavigationLink {
                        ManualFlightView(number: number, day: date) { add($0) }
                    } label: {
                        Label("Add Manually", systemImage: "square.and.pencil")
                    }
                } footer: {
                    Text(results.isEmpty
                         ? "No data for \(FlightNumber.display(number)) on this day. Older flights often aren't available: enter the route and times yourself."
                         : "Not the right flight? Enter the route and times yourself.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .task(id: date) { await search(date) }
    }

    private func isAdded(_ s: FlightSnapshot) -> Bool { existing.contains { $0.key == s.id } }

    private func search(_ date: Date) async {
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
            .expandsSheet()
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
