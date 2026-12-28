//
//  DataSettings.swift
//  Contrail
//
//  Import and export flights as myFlightradar24-style CSV, and delete all data.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct DataSettingsSection: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    @State private var importing = false
    @State private var exporting = false
    @State private var exportDocument: CSVDocument?
    @State private var exportFormat: FlightCSV.Format = .detailed
    @State private var confirmingDelete = false
    @State private var confirmingDeleteFlights = false
    @State private var message: String?

    var body: some View {
        Section {
            Button { importing = true } label: {
                Label("Import Flights", systemImage: "square.and.arrow.down")
            }
            Menu {
                ForEach(FlightCSV.Format.allCases) { format in
                    Button(format.title) {
                        exportFormat = format
                        exportDocument = CSVDocument(text: FlightCSV.export(flights, format: format))
                        exporting = true
                    }
                }
            } label: {
                Label("Export Flights", systemImage: "square.and.arrow.up")
            }
            .disabled(flights.isEmpty)
            if let message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Your Data")
        } footer: {
            Text("Imports the myFlightradar24 CSV and the detailed CSV (scheduled and actual times, delays, status and sources). Exports either one. Flights already in Contrail are skipped when importing.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            handleImport(result)
        }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .commaSeparatedText,
                      defaultFilename: exportFormat.filename) { result in
            if case .failure(let error) = result { message = error.localizedDescription }
            else { message = "Exported \(flights.count) flights." }
        }

        Section {
            Button(role: .destructive) { confirmingDeleteFlights = true } label: {
                Label("Delete Flights", systemImage: "airplane")
                    .foregroundStyle(.red)
            }
            .disabled(flights.isEmpty)
        } footer: {
            Text("Removes every flight from My Flights and your Passport. Your API key and settings stay.")
        }
        .confirmationDialog("Delete all your flights?", isPresented: $confirmingDeleteFlights, titleVisibility: .visible) {
            Button("Delete \(flights.count) Flight\(flights.count == 1 ? "" : "s")", role: .destructive) { deleteFlights() }
        } message: {
            Text("This can't be undone. Export your flights first if you want to keep them.")
        }

        Section {
            Button(role: .destructive) { confirmingDelete = true } label: {
                Label("Delete Account", systemImage: "trash")
                    .foregroundStyle(.red)
            }
        } footer: {
            Text("Removes every flight, your API key and all settings from this device. This can't be undone.")
        }
        .confirmationDialog("Delete all your Contrail data?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Everything", role: .destructive) { deleteEverything() }
        } message: {
            Text("\(flights.count) flights, your API key and settings will be removed. Export your flights first if you want to keep them.")
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                throw FlightCSV.CSVError.notFlightCSV
            }
            let parsed = try FlightCSV.parse(text)
            let summary = FlightImporter.insert(parsed.entries, into: context)
            var parts = ["Imported \(summary.added) flight\(summary.added == 1 ? "" : "s")"]
            if summary.duplicates > 0 { parts.append("\(summary.duplicates) already in Contrail") }
            if !parsed.skippedLines.isEmpty { parts.append("skipped line\(parsed.skippedLines.count == 1 ? "" : "s") \(parsed.skippedLines.map(String.init).joined(separator: ", "))") }
            message = parts.joined(separator: " · ") + "."
        } catch {
            message = error.localizedDescription
        }
    }

    private func deleteFlights() {
        for f in flights { FlightAlerts.cancelReminders(for: f.key) }
        try? context.delete(model: TrackedFlight.self)
        try? context.save()
        Task { await LiveActivities.endAll() }
        appState.flightsPath = []
        appState.passportPath = []
        message = nil
    }

    private func deleteEverything() {
        try? context.delete(model: TrackedFlight.self)
        try? context.save()
        _ = Keychain.set(nil, for: SettingsKeys.rapidAPIKey)
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        appState.flightsPath = []
        appState.passportPath = []
        message = nil
        appState.showingSettings = false
    }
}

enum FlightImporter {
    struct Summary { var added = 0; var duplicates = 0 }

    @discardableResult
    static func insert(_ entries: [FlightCSV.Entry], into context: ModelContext) -> Summary {
        let existing = Set(((try? context.fetch(FetchDescriptor<TrackedFlight>())) ?? []).map(\.key))
        var seen = existing
        var summary = Summary()
        for entry in entries {
            let flight = TrackedFlight(snapshot: entry.snapshot)
            guard seen.insert(flight.key).inserted else { summary.duplicates += 1; continue }
            flight.seat = entry.seat
            flight.cabin = entry.cabin
            flight.confirmationCode = entry.confirmationCode
            flight.seatType = entry.seatType
            flight.flightReason = entry.reason
            flight.record = entry.record
            flight.notBoarded = entry.notBoarded
            flight.notes = entry.notes
            flight.isImported = true
            context.insert(flight)
            summary.added += 1
        }
        try? context.save()
        return summary
    }
}

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String

    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
