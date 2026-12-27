//
//  Pro.swift
//  Contrail
//
//  Contrail Pro: the paid tier. Until StoreKit is wired up, Pro is a local
//  switch in Settings so the Pro features can be built and tested.
//

import SwiftUI

/// Small "PRO" tag shown on Pro features.
struct ProTag: View {
    var body: some View {
        Text("PRO")
            .font(.caption2.weight(.heavy))
            .tracking(0.6)
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(LinearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing),
                        in: Capsule())
            .accessibilityLabel("Pro feature")
    }
}

/// Shows `content` for Pro users; a short pitch otherwise.
struct ProGate<Content: View>: View {
    let pitch: String
    @ViewBuilder var content: () -> Content
    @AppStorage(SettingsKeys.isPro) private var isPro = false

    var body: some View {
        if isPro {
            content()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(pitch).font(.subheadline).foregroundStyle(.secondary)
                Button("Unlock with Contrail Pro") { isPro = true }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
            }
            .padding(.vertical, 2)
        }
    }
}
