//
//  WeatherLayersView.swift
//  Contrail
//
//  The weather overlay drawn over the map, and the sheet that picks it.
//

import SwiftUI
import MapKit

/// Draws the selected layer's tiles over the map. Each tile is cut into
/// small triangles and placed through the map's own projection, so it lines
/// up on the flat map, when tilted, and on the globe.
struct WeatherOverlay: View {
    let layer: WeatherLayer
    let region: MKCoordinateRegion
    let proxy: MapProxy
    let tick: Int
    private let store = WeatherTiles.shared
    static let space = "contrail.map"

    var body: some View {
        GeometryReader { g in
            let origin = g.frame(in: .named(Self.space)).origin
            let box = Self.box(region)
            let keys = WeatherTiles.tiles(layer: layer, south: box.s, north: box.n, west: box.w, east: box.e,
                                          widthPoints: g.size.width)
            TimelineView(.periodic(from: .now, by: 60)) { ctx in
                let stamp = store.stamp(layer, now: ctx.date)
                Canvas { gc, size in
                    _ = tick
                    for t in keys {
                        guard let image = store.image(layer, t, now: ctx.date) else { continue }
                        Self.draw(image, tile: t, box: box, in: &gc, size: size, origin: origin, proxy: proxy)
                    }
                }
                .task(id: "\(layer.rawValue)|\(stamp)|\(keys.map { "\($0.z)/\($0.x)/\($0.y)" }.joined(separator: ","))") {
                    await store.load(layer, tiles: keys)
                }
            }
        }
        .opacity(0.72)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    struct Box { var s, n, w, e: Double }

    static func box(_ r: MKCoordinateRegion) -> Box {
        let latHalf = min(90, r.span.latitudeDelta / 2), lonHalf = r.span.longitudeDelta / 2
        let s = max(-85, r.center.latitude - latHalf), n = min(85, r.center.latitude + latHalf)
        if lonHalf >= 90 { return Box(s: s, n: n, w: -180, e: 180) }
        return Box(s: s, n: n, w: max(-180, r.center.longitude - lonHalf), e: min(180, r.center.longitude + lonHalf))
    }

    private static func draw(_ image: CGImage, tile t: TileKey, box: Box, in gc: inout GraphicsContext,
                             size: CGSize, origin: CGPoint, proxy: MapProxy) {
        // Smaller pieces far out, where the globe curves the most.
        let n = t.z <= 2 ? 16 : t.z <= 4 ? 8 : 4
        func point(_ lat: Double, _ lon: Double) -> CGPoint? {
            guard let p = proxy.convert(CLLocationCoordinate2D(latitude: lat, longitude: lon), to: .named(space)) else { return nil }
            return CGPoint(x: p.x - origin.x, y: p.y - origin.y)
        }
        let cw = Double(image.width) / Double(n), ch = Double(image.height) / Double(n)
        let screen = CGRect(origin: .zero, size: size)
        for i in 0..<n {
            for j in 0..<n {
                let fx = Double(t.x) + Double(i) / Double(n), fy = Double(t.y) + Double(j) / Double(n)
                let step = 1 / Double(n)
                let w = WeatherTiles.lon(x: fx, z: t.z), e = WeatherTiles.lon(x: fx + step, z: t.z)
                let north = WeatherTiles.lat(y: fy, z: t.z), south = WeatherTiles.lat(y: fy + step, z: t.z)
                // Skip cells outside what the camera sees (that also keeps the far side of the globe empty).
                let midLat = (north + south) / 2, midLon = (w + e) / 2
                guard midLat >= box.s - 2 * (north - south), midLat <= box.n + 2 * (north - south),
                      midLon >= box.w - 2 * (e - w), midLon <= box.e + 2 * (e - w) else { continue }
                guard let p00 = point(north, w), let p10 = point(north, e),
                      let p01 = point(south, w), let p11 = point(south, e) else { continue }
                // A piece that folds over (far side of the globe) has its corners in the wrong order.
                let area = (p10.x - p00.x) * (p01.y - p00.y) - (p10.y - p00.y) * (p01.x - p00.x)
                guard area > 0 else { continue }
                let bounds = CGRect(x: min(p00.x, p10.x, p01.x, p11.x), y: min(p00.y, p10.y, p01.y, p11.y), width: 0, height: 0)
                    .union(CGRect(x: max(p00.x, p10.x, p01.x, p11.x), y: max(p00.y, p10.y, p01.y, p11.y), width: 0, height: 0))
                guard bounds.intersects(screen), bounds.width < size.width * 3, bounds.height < size.height * 3 else { continue }
                // Crop with a 2 px margin so the slightly grown triangles still find pixels.
                let cellRect = CGRect(x: Double(i) * cw, y: Double(j) * ch, width: cw, height: ch)
                let crop = cellRect.insetBy(dx: -2, dy: -2)
                    .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height)).integral
                guard let cell = image.cropping(to: crop) else { continue }
                let resolved = gc.resolve(Image(decorative: cell, scale: 1))
                let ox = cellRect.minX - crop.minX, oy = cellRect.minY - crop.minY
                let q00 = CGPoint(x: ox, y: oy), q10 = CGPoint(x: ox + cw, y: oy)
                let q01 = CGPoint(x: ox, y: oy + ch), q11 = CGPoint(x: ox + cw, y: oy + ch)
                let full = CGSize(width: crop.width, height: crop.height)
                triangle(resolved, from: [q00, q10, q11], to: [p00, p10, p11], size: full, in: &gc)
                triangle(resolved, from: [q00, q11, q01], to: [p00, p11, p01], size: full, in: &gc)
            }
        }
    }

    private static func triangle(_ image: GraphicsContext.ResolvedImage, from s: [CGPoint], to d: [CGPoint],
                                 size: CGSize, in gc: inout GraphicsContext) {
        guard let transform = affine(s, d) else { return }
        var c = gc
        // Grow each triangle a hair past its edges so neighbours overlap
        // instead of leaving hairline gaps (the visible mesh).
        let cx = (d[0].x + d[1].x + d[2].x) / 3, cy = (d[0].y + d[1].y + d[2].y) / 3
        let grown = d.map { p -> CGPoint in
            let dx = p.x - cx, dy = p.y - cy, len = max(0.001, hypot(dx, dy))
            return CGPoint(x: p.x + dx / len * 0.9, y: p.y + dy / len * 0.9)
        }
        var path = Path()
        path.addLines(grown)
        path.closeSubpath()
        c.clip(to: path)
        c.concatenate(transform)
        c.draw(image, in: CGRect(origin: .zero, size: size))
    }

    /// The affine map that takes the three source points onto the three destinations.
    static func affine(_ s: [CGPoint], _ d: [CGPoint]) -> CGAffineTransform? {
        let (x0, y0, x1, y1, x2, y2) = (s[0].x, s[0].y, s[1].x, s[1].y, s[2].x, s[2].y)
        let det = x0 * (y1 - y2) - y0 * (x1 - x2) + (x1 * y2 - x2 * y1)
        guard abs(det) > 1e-9 else { return nil }
        func solve(_ X0: CGFloat, _ X1: CGFloat, _ X2: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
            let a = (X0 * (y1 - y2) - y0 * (X1 - X2) + (X1 * y2 - X2 * y1)) / det
            let c = (x0 * (X1 - X2) - X0 * (x1 - x2) + (x1 * X2 - x2 * X1)) / det
            let t = (x0 * (y1 * X2 - X1 * y2) - y0 * (x1 * X2 - X1 * x2) + X0 * (x1 * y2 - x2 * y1)) / det
            return (a, c, t)
        }
        let x = solve(d[0].x, d[1].x, d[2].x), y = solve(d[0].y, d[1].y, d[2].y)
        return CGAffineTransform(a: x.0, b: y.0, c: x.1, d: y.1, tx: x.2, ty: y.2)
    }
}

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
