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
    @State private var showingCalendar = false
    @FocusState private var numberFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ModalHeader(title: "Search flights", subtitle: "Source: \(ProviderFactory.current().displayName)") { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: CT.Space.l) {
                    numberField
                    dateChooser
                    Button(action: search) {
                        HStack(spacing: CT.Space.s) {
                            if isSearching { ProgressView().tint(CT.Palette.onBrand) }
                            Text(isSearching ? "Searching…" : "Find flight")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!FlightNumber.isPlausible(number) || isSearching)

                    if let error { errorCard(error) }

                    if searched && results.isEmpty && error == nil && !isSearching {
                        EmptyStateView(icon: "magnifyingglass",
                                       title: "No match",
                                       message: "No \(FlightNumber.display(number)) departing that day. Check the number and the local departure date.")
                            .ctCard()
                    }

                    if !results.isEmpty {
                        Overline(text: results.count > 1 ? "Pick your leg" : "Found")
                        ForEach(results) { snapshot in
                            Button { add(snapshot) } label: {
                                ResultCard(snapshot: snapshot, alreadyAdded: isAdded(snapshot))
                            }
                            .buttonStyle(.plain)
                            .disabled(isAdded(snapshot))
                        }
                    }
                }
                .padding(.horizontal, CT.Space.l + 4)
                .padding(.vertical, CT.Space.m)
            }
        }
        .ctModal()
        .onAppear { numberFocused = true }
        .onChange(of: number) { reset() }
        .onChange(of: date) { reset() }
    }

    private var numberField: some View {
        VStack(alignment: .leading, spacing: CT.Space.s) {
            Overline(text: "Flight number")
            HStack(spacing: CT.Space.m) {
                Image(systemName: "airplane").foregroundStyle(CT.Palette.brand)
                TextField("e.g. DL 2534", text: $number)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .focused($numberFocused)
                    .submitLabel(.search)
                    .onSubmit(search)
                if !number.isEmpty {
                    Button { number = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(CT.Palette.textTertiary)
                    }
                    .accessibilityLabel("Clear")
                }
            }
            .ctInputField()
        }
    }

    private var dateChooser: some View {
        VStack(alignment: .leading, spacing: CT.Space.s) {
            Overline(text: "Departure date")
            HStack(spacing: CT.Space.s) {
                ForEach([("Yesterday", -1), ("Today", 0), ("Tomorrow", 1)], id: \.1) { label, offset in
                    let target = Calendar.current.date(byAdding: .day, value: offset, to: .now)!
                    ChoiceChip(title: label, selected: Calendar.current.isDate(date, inSameDayAs: target)) { date = target }
                }
                ChoiceChip(title: isQuickDate ? "Other…" : date.formatted(.dateTime.day().month(.abbreviated)),
                           selected: !isQuickDate) { withAnimation(CT.Motion.standard) { showingCalendar.toggle() } }
            }
            if showingCalendar {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .ctCard(padding: CT.Space.s)
            }
        }
    }

    private var isQuickDate: Bool {
        (-1...1).contains { Calendar.current.isDate(date, inSameDayAs: Calendar.current.date(byAdding: .day, value: $0, to: .now)!) }
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: CT.Space.s) {
            StatusBar(message: message, tone: .majorDelay)
            if message == ProviderError.missingAPIKey.errorDescription {
                Button("Open Settings") {
                    dismiss()
                    appState.showingSettings = true
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func reset() { results = []; searched = false; error = nil }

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

private struct ResultCard: View {
    let snapshot: FlightSnapshot
    let alreadyAdded: Bool

    var body: some View {
        let s = snapshot
        VStack(alignment: .leading, spacing: CT.Space.m) {
            HStack {
                AirlineMark(code: s.airline.iata ?? String(FlightNumber.display(s.number).prefix(2)), size: 28)
                Text(s.airline.name).font(CT.Typography.captionStrong).foregroundStyle(CT.Palette.textSecondary)
                Spacer()
                if alreadyAdded {
                    StatusChip(text: "Added", tone: .onTime)
                } else {
                    StatusChip(snapshot: s)
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.departure.airport.code).font(CT.Typography.codeSmall)
                    Text(Fmt.time(s.departure.scheduled, in: s.departure.airport.timeZone)).font(CT.Typography.timeSmall).foregroundStyle(CT.Palette.textSecondary)
                    Text(s.departure.airport.displayCity).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
                }
                Spacer()
                Image(systemName: "arrow.right").foregroundStyle(CT.Palette.textTertiary)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(s.arrival.airport.code).font(CT.Typography.codeSmall)
                    Text(Fmt.time(s.arrival.scheduled, in: s.arrival.airport.timeZone)).font(CT.Typography.timeSmall).foregroundStyle(CT.Palette.textSecondary)
                    Text(s.arrival.airport.displayCity).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
                }
            }
            .foregroundStyle(CT.Palette.textPrimary)
            if !alreadyAdded {
                Label("Tap to track", systemImage: "plus.circle.fill")
                    .font(CT.Typography.captionStrong)
                    .foregroundStyle(CT.Palette.brand)
            }
        }
        .ctCard()
    }
}

#Preview {
    AddFlightView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
