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
    @AppStorage(PlaneTheme.storageKey) private var planeTheme: PlaneTheme = .classic
    @AppStorage(SettingsKeys.isPro) private var isPro = false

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
                    Text("Flight Data")
                } footer: {
                    Text(provider == .simulated
                         ? "The simulator makes up a realistic flight for any number, and it moves in real time. Nothing leaves your device."
                         : "Live data from AeroDataBox via RapidAPI. The free plan allows a few hundred requests a month, so Contrail refreshes sparingly.")
                }

                if provider == .aeroDataBox {
                    Section {
                        SecureField("RapidAPI Key", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: apiKey) {
                                Keychain.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: SettingsKeys.rapidAPIKey)
                                testResult = nil
                            }
                        Button {
                            Task { await testKey() }
                        } label: {
                            HStack {
                                Text("Test Connection")
                                Spacer()
                                if testing { ProgressView() }
                            }
                        }
                        .disabled(apiKey.isEmpty || testing)
                        if let testResult { Text(testResult).font(.footnote).foregroundStyle(.secondary) }
                        Link("Get a Key on RapidAPI", destination: URL(string: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox")!)
                    } header: {
                        Text("AeroDataBox")
                    } footer: {
                        Text("Your key is stored in the iOS Keychain on this device.")
                    }
                }

                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(PlaneTheme.allCases) { theme in
                                Button { planeTheme = theme } label: {
                                    VStack(spacing: 6) {
                                        PlaneIcon(theme: theme, size: 46, heading: 45)
                                            .frame(width: 64, height: 64)
                                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .stroke(planeTheme == theme ? Color.accentColor : .clear, lineWidth: 2.5))
                                        Text(theme.name)
                                            .font(.caption)
                                            .foregroundStyle(planeTheme == theme ? Color.accentColor : .secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(theme.name) airplane")
                                .accessibilityAddTraits(planeTheme == theme ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 6)
                    }
                } header: {
                    Text("Airplane")
                } footer: {
                    Text("Shown on the map, in your flights and in the live flight bar.")
                }

                Section {
                    Toggle(isOn: $isPro) {
                        HStack(spacing: 8) { Text("Contrail Pro"); ProTag() }
                    }
                } footer: {
                    Text("On-time record, your plane's age and inbound flight. Purchases aren't set up yet, so this switch unlocks Pro for testing.")
                }

                AlertSettingsSection()

                Section("Units") {
                    Picker("Distance", selection: $units) {
                        ForEach(DistanceUnit.allCases) { Text($0.label).tag($0) }
                    }
                }

                DataSettingsSection()

                Section {
                    Button("Add Sample Flight History") { confirmingSample = true }
                } header: {
                    Text("Demo")
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Add 12 simulated past flights to your Passport?", isPresented: $confirmingSample, titleVisibility: .visible) {
                Button("Add Sample Flights") { PreviewData.insertSampleHistory(into: context) }
            }
        }
    }

    private func testKey() async {
        testing = true
        defer { testing = false }
        let p = AeroDataBoxProvider(apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
        do {
            _ = try await p.flights(number: "DL1", on: .now)
            testResult = "Connected."
        } catch {
            testResult = error.localizedDescription
        }
    }
}

#Preview {
    SettingsView().modelContainer(PreviewData.container)
}
