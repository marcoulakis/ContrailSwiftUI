//
//  AddFlightView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct AddFlightView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Query private var existing: [TrackedFlight]

    @State private var number = ""
    @State private var date = Date.now
    @State private var results: [FlightSnapshot] = []
    @State private var isSearching = false
    @State private var error: String?
    @State private var searched = false
    @FocusState private var numberFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Flight number, e.g. DL 2534", text: $number)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.title3.weight(.semibold))
                        .focused($numberFocused)
                        .submitLabel(.search)
                        .onSubmit(search)
                    DatePicker("Departure date", selection: $date, displayedComponents: .date)
                    quickDates
                } footer: {
                    Text("Searching \(ProviderFactory.current().displayName).")
                }

                Section {
                    Button(action: search) {
                        HStack {
                            Text("Search").fontWeight(.semibold)
                            Spacer()
                            if isSearching { ProgressView() }
                        }
                    }
                    .disabled(!FlightNumber.isPlausible(number) || isSearching)
                }

                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.majorDelay)
                        if error == ProviderError.missingAPIKey.errorDescription {
                            Button("Open Settings") {
                                dismiss()
                                appState.showingSettings = true
                            }
                        }
                    }
                }

                if searched && results.isEmpty && error == nil && !isSearching {
                    Section {
                        Text("No flight \(FlightNumber.display(number)) found on that date. Check the number and the *local* departure date.")
                            .foregroundStyle(.secondary)
                    }
                }

                if !results.isEmpty {
                    Section(results.count > 1 ? "Choose your leg" : "Result") {
                        ForEach(results) { snapshot in
                            Button { add(snapshot) } label: { ResultRow(snapshot: snapshot, alreadyAdded: isAdded(snapshot)) }
                                .disabled(isAdded(snapshot))
                        }
                    }
                }
            }
            .navigationTitle("Add Flight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear { numberFocused = true }
            .onChange(of: number) { results = []; searched = false; error = nil }
            .onChange(of: date) { results = []; searched = false; error = nil }
        }
    }

    private var quickDates: some View {
        HStack {
            ForEach([("Yesterday", -1), ("Today", 0), ("Tomorrow", 1)], id: \.1) { label, offset in
                let target = Calendar.current.date(byAdding: .day, value: offset, to: .now)!
                Button(label) { date = target }
                    .buttonStyle(.bordered)
                    .tint(Calendar.current.isDate(date, inSameDayAs: target) ? Theme.route : .secondary)
                    .font(.footnote.weight(.medium))
            }
        }
    }

    private func isAdded(_ s: FlightSnapshot) -> Bool { existing.contains { $0.key == s.id } }

    private func search() {
        guard FlightNumber.isPlausible(number) else { return }
        numberFocused = false
        isSearching = true
        error = nil
        Task {
            defer { isSearching = false; searched = true }
            do {
                results = try await ProviderFactory.current().flights(number: number, on: date)
                    .sorted { ($0.departure.scheduled ?? .distantFuture) < ($1.departure.scheduled ?? .distantFuture) }
            } catch {
                results = []
                self.error = error.localizedDescription
            }
        }
    }

    private func add(_ snapshot: FlightSnapshot) {
        guard !isAdded(snapshot) else { return }
        let flight = TrackedFlight(snapshot: snapshot)
        context.insert(flight)
        try? context.save()
        appState.selectedFlightKey = flight.key
        dismiss()
    }
}

private struct ResultRow: View {
    let snapshot: FlightSnapshot
    let alreadyAdded: Bool

    var body: some View {
        let s = snapshot
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(s.departure.airport.code) → \(s.arrival.airport.code)")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text("\(s.departure.airport.displayCity) to \(s.arrival.airport.displayCity)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("\(Fmt.time(s.departure.scheduled, in: s.departure.airport.timeZone)) – \(Fmt.time(s.arrival.scheduled, in: s.arrival.airport.timeZone)) • \(s.airline.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if alreadyAdded {
                Label("Added", systemImage: "checkmark.circle.fill").labelStyle(.iconOnly).foregroundStyle(Theme.onTime)
            } else {
                StatusPill(snapshot: s)
            }
        }
    }
}

#Preview {
    AddFlightView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
