//
//  SettingsView.swift
//  Contrail
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKeys.provider) private var provider: ProviderKind = .simulated
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    @State private var apiKey = Keychain.string(for: SettingsKeys.rapidAPIKey) ?? ""
    @State private var testResult: String?
    @State private var testing = false
    @State private var confirmingSample = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Source", selection: $provider) {
                        ForEach(ProviderKind.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("Flight data")
                } footer: {
                    Text(provider == .simulated
                         ? "The simulator invents a realistic flight for any number, and it moves in real time. Nothing leaves your device."
                         : "Live data comes from AeroDataBox through RapidAPI. The free plan allows a few hundred requests a month, so Contrail refreshes every 10 minutes around departure and much less often otherwise.")
                }

                if provider == .aeroDataBox {
                    Section {
                        SecureField("RapidAPI key", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: apiKey) { Keychain.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: SettingsKeys.rapidAPIKey) }
                        Button {
                            Task { await testKey() }
                        } label: {
                            HStack {
                                Text("Test connection")
                                Spacer()
                                if testing { ProgressView() }
                            }
                        }
                        .disabled(apiKey.isEmpty || testing)
                        if let testResult { Text(testResult).font(.footnote).foregroundStyle(.secondary) }
                        Link("Get a key on RapidAPI", destination: URL(string: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox")!)
                    } header: {
                        Text("AeroDataBox")
                    } footer: {
                        Text("Your key is stored in the iOS Keychain on this device.")
                    }
                }

                Section("Units") {
                    Picker("Distance", selection: $units) {
                        ForEach(DistanceUnit.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section("Demo") {
                    Button("Add sample flight history") { confirmingSample = true }
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Add 12 simulated past flights so the Passport has something to show?", isPresented: $confirmingSample, titleVisibility: .visible) {
                Button("Add sample flights") { PreviewData.insertSampleHistory(into: context) }
            }
        }
    }

    private func testKey() async {
        testing = true
        defer { testing = false }
        let p = AeroDataBoxProvider(apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
        do {
            let found = try await p.flights(number: "DL1", on: .now)
            testResult = "Connected ✓ (\(found.count) result\(found.count == 1 ? "" : "s") for a test query)"
        } catch {
            testResult = error.localizedDescription
        }
    }
}


#Preview {
    SettingsView().modelContainer(PreviewData.container)
}
