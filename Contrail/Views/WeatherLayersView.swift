//
//  WeatherLayersView.swift
//  Contrail
//
//  The sheet that picks the weather layer drawn on the map.
//

import SwiftUI
import MapKit

/// "Weather Layers": pick a precipitation layer for the map.
struct WeatherLayersSheet: View {
    @AppStorage(WeatherLayer.storageKey) private var selection: WeatherLayer = .none
    @Environment(\.dismiss) private var dismiss
    private let store = WeatherTiles.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Weather Layers").font(.title.weight(.bold))
                        Text("See what's coming. Layers refresh on their own, show rain and snow, and work on every map style.")
                            .font(.body).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.primary)
                            .frame(width: 44, height: 44).glassCircle()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .padding(.bottom, 12)

                ForEach(WeatherLayer.allCases) { layer in
                    Button { withAnimation(.snappy) { selection = layer } } label: { row(layer) }
                        .buttonStyle(.plain)
                }
                if selection != .none {
                    Text(selection.attribution).font(.caption).foregroundStyle(.tertiary).padding(.top, 4)
                }
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .contrailSheetBackground()
        .task {
            for layer in WeatherLayer.allCases {
                if let t = layer.thumbnailTile { await store.load(layer, tiles: [t]) }
            }
        }
    }

    private func row(_ layer: WeatherLayer) -> some View {
        HStack(spacing: 16) {
            thumbnail(layer)
            VStack(alignment: .leading, spacing: 4) {
                Text(layer.title).font(.title3.weight(.semibold))
                if let s = layer.subtitle { Text(s).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            ZStack {
                Circle().fill(selection == layer ? Color.accentColor : Color(.tertiarySystemFill))
                if selection == layer {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                }
            }
            .frame(width: 32, height: 32)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground).opacity(0.7), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityAddTraits(selection == layer ? .isSelected : [])
    }

    private func thumbnail(_ layer: WeatherLayer) -> some View {
        let symbol = switch layer {
        case .usRadar: "globe.americas.fill"
        case .euRadar: "globe.europe.africa.fill"
        default: "globe"
        }
        return ZStack {
            Color(red: 0.10, green: 0.16, blue: 0.30)
            Image(systemName: symbol).font(.system(size: 56)).foregroundStyle(Color(red: 0.24, green: 0.38, blue: 0.30))
            if let t = layer.thumbnailTile, let image = store.image(layer, t) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
