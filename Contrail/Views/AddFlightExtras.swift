//
//  AddFlightExtras.swift
//  Contrail
//
//  Extra ways to add a flight: by route, from the calendar, or a surprise.
//

import SwiftUI
import SwiftData

// MARK: - By route

struct RouteSearchView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Query private var existing: [TrackedFlight]

    @State private var origin: AirportInfo?
    @State private var destination: AirportInfo?
    @State private var picking: Field?
    @State private var day: Date?
    @State private var results: [FlightSnapshot] = []
    @State private var isSearching = false
    @State private var error: String?

    enum Field: Identifiable { case origin, destination; var id: Self { self } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                airportChip(origin, placeholder: "From") { picking = .origin }
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                airportChip(destination, placeholder: "To") { picking = .destination }
                if let day {
                    Button(day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) { self.day = nil }
                        .font(.headline)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .buttonStyle(.plain)
                }
            }
            .padding(16)

            if origin == nil || destination == nil {
                ContentUnavailableView("Pick Two Airports", systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                                       description: Text("Choose where you leave from and where you're going."))
            } else if day == nil {
                DayPicker(selected: nil) { day = $0 }
            } else {
                List {
                    if isSearching { HStack { Spacer(); ProgressView(); Spacer() } }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        if !ProviderFactory.isLive { Button("Open Settings") { appState.showingSettings = true } }
                    }
                    ForEach(results) { s in
                        let added = existing.contains { $0.key == s.id }
                        Button { add(s) } label: { FlightResultRow(snapshot: s, added: added) }
                            .disabled(added)
                            .foregroundStyle(.primary)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .overlay {
                    if !isSearching && error == nil && results.isEmpty {
                        ContentUnavailableView("No Direct Flights", systemImage: "airplane.circle",
                                               description: Text("Nothing nonstop from \(origin!.code) to \(destination!.code) that day."))
                    }
                }
                .task(id: "\(origin!.code)\(destination!.code)\(day!.timeIntervalSince1970)") { await search() }
            }
        }
        .navigationTitle("By Route")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $picking) { field in
            AirportPicker { picked in
                if field == .origin { origin = picked } else { destination = picked }
                picking = nil
            }
        }
    }

    private func airportChip(_ a: AirportInfo?, placeholder: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(a?.code ?? placeholder)
                .font(.headline)
                .foregroundStyle(a == nil ? .secondary : .primary)
                .frame(minWidth: 64)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func search() async {
        guard let o = origin, let d = destination, let day else { return }
        isSearching = true; error = nil
        defer { isSearching = false }
        do { results = try await RouteSearch.flights(from: o.code, to: d.code, on: day) }
        catch { results = []; self.error = error.localizedDescription }
    }

    private func add(_ s: FlightSnapshot) {
        let flight = TrackedFlight(snapshot: s)
        context.insert(flight)
        try? context.save()
        appState.open(flight.key)
    }
}

/// Search-as-you-type airport list.
struct AirportPicker: View {
    var onPick: (AirportInfo) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(Directory.search(query).airports.prefix(30), id: \.code) { a in
                Button { onPick(a) } label: {
                    HStack(spacing: 12) {
                        AirportFlag(airport: a, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.name).foregroundStyle(.primary)
                            Text([a.iata, a.city].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .overlay { if query.isEmpty { ContentUnavailableView("Find an Airport", systemImage: "magnifyingglass", description: Text("City, name or code")) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "City, name or code")
            .autocorrectionDisabled()
            .navigationTitle("Airport")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

// MARK: - From calendar

struct CalendarImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var existing: [TrackedFlight]

    @State private var state: Phase = .asking
    @State private var found: [CalendarFlight] = []
    @State private var chosen: Set<String> = []
    @State private var progress: String?

    enum Phase { case asking, denied, ready, adding }

    var body: some View {
        NavigationStack {
            Group {
                switch state {
                case .asking:
                    ProgressView("Looking through your calendars…")
                case .denied:
                    ContentUnavailableView {
                        Label("Calendar Access Needed", systemImage: "calendar.badge.exclamationmark")
                    } description: {
                        Text("Allow Contrail to read your calendars in Settings to find flights there.")
                    } actions: {
                        Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
                    }
                case .ready, .adding:
                    if found.isEmpty {
                        ContentUnavailableView("No Flights Found", systemImage: "calendar",
                                               description: Text("Events that mention a flight number, like \"IB 3166\", show up here."))
                    } else {
                        List(found) { f in
                            Button { toggle(f) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: chosen.contains(f.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3).foregroundStyle(chosen.contains(f.id) ? Color.accentColor : .secondary)
                                    AirlineLogo(code: f.airline?.iata ?? "", size: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(FlightNumber.display(f.number)).font(.headline).foregroundStyle(.primary)
                                        Text("\(f.start.formatted(date: .abbreviated, time: .shortened)) · \(f.title)")
                                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("From Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if state == .ready || state == .adding, !found.isEmpty {
                    VStack(spacing: 6) {
                        if let progress { Text(progress).font(.footnote).foregroundStyle(.secondary) }
                        Button { Task { await addChosen() } } label: {
                            Text(state == .adding ? "Adding…" : "Add \(chosen.count) Flight\(chosen.count == 1 ? "" : "s")")
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(chosen.isEmpty || state == .adding)
                    }
                    .padding()
                    .background(.bar)
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task {
                guard await CalendarImporter.requestAccess() else { state = .denied; return }
                let keys = Set(existing.map(\.key))
                found = CalendarImporter.scan()
                chosen = Set(found.filter { f in !keys.contains { $0.hasPrefix(f.number + "|") } && f.start > .now }.map(\.id))
                state = .ready
            }
        }
    }

    private func toggle(_ f: CalendarFlight) {
        if chosen.contains(f.id) { chosen.remove(f.id) } else { chosen.insert(f.id) }
    }

    /// Looks each flight up on its day and keeps the leg nearest the event's start.
    private func addChosen() async {
        state = .adding
        let provider = ProviderFactory.current()
        var added = 0, missing = 0
        for f in found where chosen.contains(f.id) {
            progress = "Looking up \(FlightNumber.display(f.number))…"
            let legs = (try? await provider.flights(number: f.number, on: f.start)) ?? []
            guard let best = legs.min(by: {
                abs(($0.departure.scheduled ?? .distantFuture).timeIntervalSince(f.start)) < abs(($1.departure.scheduled ?? .distantFuture).timeIntervalSince(f.start))
            }) else { missing += 1; continue }
            if existing.contains(where: { $0.key == best.id }) { continue }
            context.insert(TrackedFlight(snapshot: best))
            added += 1
        }
        try? context.save()
        progress = "Added \(added)" + (missing > 0 ? " · \(missing) not found" : "")
        state = .ready
        if missing == 0 { dismiss() }
    }
}

// MARK: - Shared row

struct FlightResultRow: View {
    let snapshot: FlightSnapshot
    let added: Bool

    var body: some View {
        let s = snapshot
        HStack(spacing: 12) {
            AirlineLogo(code: s.airlineCode, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(FlightNumber.display(s.number)) · \(s.departure.airport.code) → \(s.arrival.airport.code)").font(.headline)
                Text("\(Fmt.time(s.departure.scheduled, in: s.departure.airport.timeZone)) – \(Fmt.time(s.arrival.scheduled, in: s.arrival.airport.timeZone)) · \(s.airline.name)")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: added ? "checkmark.circle.fill" : "plus.circle.fill")
                .font(.title3)
                .foregroundStyle(added ? Color.green : Color.accentColor)
                .accessibilityLabel(added ? "Added" : "Track flight")
        }
    }
}

// MARK: - Manual entry

/// Add a flight the data provider doesn't know (usually an old one):
/// route and local times typed in by hand.
struct ManualFlightView: View {
    let number: String
    let day: Date
    var onAdd: (FlightSnapshot) -> Void

    @State private var from: AirportInfo?
    @State private var to: AirportInfo?
    @State private var picking: Endpoint?
    @State private var departs = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now)!
    @State private var arrives = Calendar.current.date(bySettingHour: 11, minute: 0, second: 0, of: .now)!
    @State private var knowsTimes = true
    @State private var aircraft = ""

    enum Endpoint: Identifiable { case from, to; var id: Self { self } }

    var body: some View {
        Form {
            Section {
                LabeledContent("Flight", value: FlightNumber.display(number))
                LabeledContent("Date", value: day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
            }
            Section("Route") {
                airportRow("From", from) { picking = .from }
                airportRow("To", to) { picking = .to }
            }
            Section {
                Toggle("I know the times", isOn: $knowsTimes)
                if knowsTimes {
                    DatePicker("Departs", selection: $departs, displayedComponents: .hourAndMinute)
                    DatePicker("Arrives", selection: $arrives, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Local Times")
            } footer: {
                Text(knowsTimes ? "In each airport's own time. An arrival earlier than the departure counts as the next day."
                                : "Without times the flight still counts for distance, airports and countries.")
            }
            Section("Aircraft (optional)") {
                TextField("A320, 787-9…", text: $aircraft)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters)
            }
        }
        .navigationTitle("Add Manually")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") { if let s = snapshot() { onAdd(s) } }
                    .disabled(from == nil || to == nil || from?.code == to?.code)
            }
        }
        .sheet(item: $picking) { which in
            AirportPicker { a in
                if which == .from { from = a } else { to = a }
                picking = nil
            }
        }
    }

    private func airportRow(_ title: String, _ airport: AirportInfo?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if let airport {
                    Text([airport.iata, airport.city].compactMap { $0 }.joined(separator: " · ")).foregroundStyle(.secondary)
                } else {
                    Text("Choose").foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    func snapshot() -> FlightSnapshot? {
        guard let from, let to else { return nil }
        let hm = { (d: Date) in Calendar.current.dateComponents([.hour, .minute], from: d) }
        return ManualFlight.make(number: number, day: Calendar.current.dateComponents([.year, .month, .day], from: day),
                                 from: from, to: to,
                                 departs: knowsTimes ? hm(departs) : nil, arrives: knowsTimes ? hm(arrives) : nil,
                                 aircraft: aircraft)
    }
}

/// Builds a hand-entered flight.
enum ManualFlight {
    /// `day` is the local departure day; times are local hour and minute at each airport.
    static func make(number: String, day: DateComponents, from: AirportInfo, to: AirportInfo,
                     departs: DateComponents?, arrives: DateComponents?, aircraft: String = "", now: Date = .now) -> FlightSnapshot {
        func local(_ hm: DateComponents, _ tz: TimeZone) -> Date? {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = tz
            return cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hm.hour, minute: hm.minute))
        }
        var depTime: Date?, arrTime: Date?
        if let departs, let arrives, let dep = local(departs, from.timeZone), var arr = local(arrives, to.timeZone) {
            // An arrival "before" the departure is the next day (23:55 → 02:30).
            var guardCount = 0
            while arr <= dep && guardCount < 3 { arr.addTimeInterval(86_400); guardCount += 1 }
            depTime = dep; arrTime = arr
        }
        let serviceDate = local(DateComponents(hour: 12, minute: 0), from.timeZone)
        let display = FlightNumber.display(number)
        let brand = Directory.airline(iata: String(display.prefix(while: { $0 != " " })))
        let model = aircraft.trimmingCharacters(in: .whitespaces)
        var s = FlightSnapshot(
            number: display,
            airline: AirlineInfo(name: brand?.name ?? "", iata: brand?.iata, icao: brand?.icao),
            status: (arrTime ?? serviceDate ?? now) < now ? .arrived : .scheduled,
            departure: FlightEndpoint(airport: from, scheduled: depTime),
            arrival: FlightEndpoint(airport: to, scheduled: arrTime),
            aircraftModel: model.isEmpty ? nil : model
        )
        s.serviceDate = serviceDate
        return s
    }
}
