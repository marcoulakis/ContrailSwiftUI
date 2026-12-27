//
//  AirportFinder.swift
//  Contrail
//
//  The control tower button on the map and the airport list it opens:
//  airports near where the map is looking, or a search.
//

import SwiftUI
import CoreLocation

/// A small control tower, drawn so it matches SF Symbols' line weight.
struct ControlTowerIcon: View {
    var size: CGFloat = 22
    var lineWidth: CGFloat = 1.8

    var body: some View {
        ControlTowerShape()
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ControlTowerShape: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var path = Path()
        // Antenna
        path.move(to: p(0.5, 0.02)); path.addLine(to: p(0.5, 0.14))
        // Roof
        path.move(to: p(0.32, 0.14)); path.addLine(to: p(0.68, 0.14))
        path.addLine(to: p(0.82, 0.24)); path.addLine(to: p(0.18, 0.24)); path.closeSubpath()
        // Cab: wider at the top, with its windows
        path.move(to: p(0.18, 0.24)); path.addLine(to: p(0.30, 0.46))
        path.addLine(to: p(0.70, 0.46)); path.addLine(to: p(0.82, 0.24))
        path.move(to: p(0.42, 0.26)); path.addLine(to: p(0.44, 0.44))
        path.move(to: p(0.58, 0.26)); path.addLine(to: p(0.56, 0.44))
        // Shaft, flaring to the ground
        path.move(to: p(0.38, 0.46)); path.addLine(to: p(0.34, 0.95))
        path.move(to: p(0.62, 0.46)); path.addLine(to: p(0.66, 0.95))
        // Ground
        path.move(to: p(0.18, 0.95)); path.addLine(to: p(0.82, 0.95))
        return path
    }
}

struct AirportFinder: View {
    let center: AirportInfo.Coordinate?
    let pick: (AirportInfo) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Section(center == nil ? "Airports" : "Near the Map") {
                        ForEach(nearby, id: \.0.code) { a, km in row(a, km: km) }
                    }
                } else {
                    ForEach(Directory.search(query).airports.prefix(30), id: \.code) { row($0, km: nil) }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "City, name or code")
            .autocorrectionDisabled()
            .navigationTitle("Airports")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var nearby: [(AirportInfo, Double?)] {
        guard let center else { return Directory.airports.sorted { $0.name < $1.name }.map { ($0, nil) } }
        let c = CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude)
        return Directory.airports.compactMap { a -> (AirportInfo, Double?)? in
            guard let p = a.coordinate else { return nil }
            return (a, GeoMath.distanceKm(c, p))
        }
        .sorted { ($0.1 ?? 0) < ($1.1 ?? 0) }
        .prefix(25).map { $0 }
    }

    private func row(_ a: AirportInfo, km: Double?) -> some View {
        Button {
            dismiss()
            pick(a)
        } label: {
            HStack(spacing: 12) {
                AirportFlag(airport: a, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name).foregroundStyle(.primary).lineLimit(1)
                    Text([a.iata, a.city].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if let km { Text(km < 10 ? String(format: "%.1f km", km) : "\(Int(km).formatted()) km").font(.subheadline).foregroundStyle(.secondary) }
            }
        }
    }
}
