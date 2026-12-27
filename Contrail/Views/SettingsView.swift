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
    @State private var testResult: (text: String, ok: Bool)?
    @State private var testing = false
    @State private var confirmingSample = false
    @State private var showingCatalog = false

    var body: some View {
        VStack(spacing: 0) {
            ModalHeader(title: "Settings") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: CT.Space.l) {
                    dataSourceCard
                    if provider == .aeroDataBox { apiKeyCard }
                    unitsCard
                    moreCard
                    Text("Contrail \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                        .font(CT.Typography.caption)
                        .foregroundStyle(CT.Palette.textTertiary)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, CT.Space.l + 4)
                .padding(.vertical, CT.Space.m)
            }
        }
        .ctModal()
        .sheet(isPresented: $showingCatalog) { DesignSystemCatalog() }
        .confirmationDialog("Add 12 simulated past flights to your Logbook?", isPresented: $confirmingSample, titleVisibility: .visible) {
            Button("Add sample flights") { PreviewData.insertSampleHistory(into: context) }
        }
    }

    private var dataSourceCard: some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "Flight data", icon: "antenna.radiowaves.left.and.right")
            ForEach(ProviderKind.allCases) { kind in
                Button { withAnimation(CT.Motion.standard) { provider = kind } } label: {
                    HStack(alignment: .top, spacing: CT.Space.m) {
                        Image(systemName: provider == kind ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(provider == kind ? CT.Palette.brand : CT.Palette.textTertiary)
                            .font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.label).font(CT.Typography.bodyStrong).foregroundStyle(CT.Palette.textPrimary)
                            Text(kind == .simulated
                                 ? "Realistic made-up flights that move in real time. Works offline."
                                 : "Live data via RapidAPI. The free plan allows a few hundred requests a month, so Contrail refreshes sparingly.")
                                .font(CT.Typography.caption)
                                .foregroundStyle(CT.Palette.textSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .ctCard()
    }

    private var apiKeyCard: some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "AeroDataBox key", icon: "key.fill")
            SecureField("Paste your RapidAPI key", text: $apiKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .ctInputField()
                .onChange(of: apiKey) {
                    Keychain.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: SettingsKeys.rapidAPIKey)
                    testResult = nil
                }
            HStack {
                Button {
                    Task { await testKey() }
                } label: {
                    HStack(spacing: 6) {
                        if testing { ProgressView().controlSize(.small) }
                        Text("Test connection")
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(apiKey.isEmpty || testing)
                Spacer()
                Link("Get a key", destination: URL(string: "https://rapidapi.com/aedbx-aedbx/api/aerodatabox")!)
                    .font(CT.Typography.captionStrong)
            }
            if let testResult {
                StatusChip(text: testResult.text, tone: testResult.ok ? .onTime : .majorDelay)
            }
            Text("Stored in the iOS Keychain on this device.")
                .font(CT.Typography.caption)
                .foregroundStyle(CT.Palette.textTertiary)
        }
        .ctCard()
    }

    private var unitsCard: some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "Distance", icon: "ruler.fill")
            HStack(spacing: CT.Space.s) {
                ForEach(DistanceUnit.allCases) { unit in
                    ChoiceChip(title: unit.label, selected: units == unit) { units = unit }
                }
            }
        }
        .ctCard()
    }

    private var moreCard: some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            CardHeader(title: "More", icon: "sparkles")
            row("Design system", icon: "paintpalette.fill") { showingCatalog = true }
            Divider().overlay(CT.Palette.stroke)
            row("Add sample history", icon: "tray.and.arrow.down.fill") { confirmingSample = true }
        }
        .ctCard()
    }

    private func row(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: icon).font(CT.Typography.body).foregroundStyle(CT.Palette.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(CT.Palette.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func testKey() async {
        testing = true
        defer { testing = false }
        let p = AeroDataBoxProvider(apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
        do {
            _ = try await p.flights(number: "DL1", on: .now)
            testResult = ("Connected", true)
        } catch {
            testResult = (error.localizedDescription, false)
        }
    }
}

#Preview {
    SettingsView().modelContainer(PreviewData.container)
}
