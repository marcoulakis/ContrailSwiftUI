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
