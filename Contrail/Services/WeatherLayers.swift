//
//  WeatherLayers.swift
//  Contrail
//
//  Precipitation layers drawn over the map. All free, no key:
//  - US Radar: NOAA NEXRAD composite via the Iowa Environmental Mesonet tile cache;
//  - EU Radar: RainViewer's radar mosaic (European weather services and more);
//  - Global Estimate: NASA GPM IMERG precipitation rate via NASA GIBS.
//  Tiles are standard Web Mercator z/x/y PNGs.
//

import Foundation
import CoreGraphics
import ImageIO
import Observation

enum WeatherLayer: String, CaseIterable, Identifiable {
    case usRadar, euRadar, global, none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .usRadar: "US Radar"
        case .euRadar: "EU Radar"
        case .global: "Global Estimate"
        case .none: "None"
        }
    }

    var subtitle: String? {
        switch self {
        case .usRadar: "Real-time NOAA radar, every 5 minutes"
        case .euRadar: "Real-time radar across Europe, every 10 minutes"
        case .global: "Rain and snow estimated from satellites worldwide, a few hours behind"
        case .none: nil
        }
    }

    var attribution: String {
        switch self {
        case .usRadar: "Radar: NOAA NEXRAD via Iowa Environmental Mesonet"
        case .euRadar: "Radar: RainViewer"
        case .global: "Precipitation: NASA GPM IMERG via NASA GIBS"
        case .none: ""
        }
    }

    var maxZoom: Int {
        switch self {
        case .usRadar: 8
        case .euRadar: 7
        case .global: 6
        case .none: 0
        }
    }

    /// Where the layer has data (lat, lon box); tiles outside aren't fetched.
    var bounds: (south: Double, north: Double, west: Double, east: Double)? {
        switch self {
        case .usRadar: (18, 56, -135, -60)
        case .euRadar: (30, 72, -30, 45)
        case .global, .none: nil
        }
    }

    /// Thumbnail tile at zoom 2 over the layer's region.
    var thumbnailTile: TileKey? {
        switch self {
        case .usRadar: TileKey(z: 2, x: 0, y: 1)
        case .euRadar: TileKey(z: 2, x: 2, y: 1)
        case .global: TileKey(z: 1, x: 0, y: 0)
        case .none: nil
        }
    }

    static let storageKey = "map.weatherLayer"
}

struct TileKey: Hashable {
    var z: Int, x: Int, y: Int
}

/// Fetches and keeps the tiles of the selected layer.
@MainActor @Observable
final class WeatherTiles {
    static let shared = WeatherTiles()

    private(set) var images: [String: CGImage] = [:]
    private var inFlight: Set<String> = []
    private var order: [String] = []
    private var rainViewerPath: String?
    private var rainViewerFetched: Date = .distantPast

    /// Changes every refresh period, so stale tiles get refetched.
    func stamp(_ layer: WeatherLayer, now: Date = .now) -> String {
        switch layer {
        case .usRadar: String(Int(now.timeIntervalSince1970 / 300))
        case .euRadar: rainViewerPath ?? "-"
        case .global: String(Int(now.timeIntervalSince1970 / 1800))
        case .none: ""
        }
    }

    func cacheKey(_ layer: WeatherLayer, _ t: TileKey, now: Date = .now) -> String {
        "\(layer.rawValue)/\(stamp(layer, now: now))/\(t.z)/\(t.x)/\(t.y)"
    }

    func image(_ layer: WeatherLayer, _ t: TileKey, now: Date = .now) -> CGImage? {
        images[cacheKey(layer, t, now: now)] ?? fallback(layer, t)
    }

    /// While a refreshed tile loads, the previous one stays on screen.
    private func fallback(_ layer: WeatherLayer, _ t: TileKey) -> CGImage? {
        let suffix = "/\(t.z)/\(t.x)/\(t.y)"
        return order.last { $0.hasPrefix(layer.rawValue + "/") && $0.hasSuffix(suffix) }.flatMap { images[$0] }
    }

    func load(_ layer: WeatherLayer, tiles: [TileKey]) async {
        if layer == .euRadar { await refreshRainViewer() }
        await withTaskGroup(of: Void.self) { group in
            for t in tiles {
                let key = cacheKey(layer, t)
                guard images[key] == nil, !inFlight.contains(key), let url = url(layer, t) else { continue }
                inFlight.insert(key)
                group.addTask {
                    let image = await Self.fetch(url)
                    await MainActor.run { self.store(key, image) }
                }
            }
        }
    }

    /// One tile for the map's tile overlay. Past the layer's last zoom level
    /// the parent tile is fetched and the matching piece scaled up.
    func tile(_ layer: WeatherLayer, _ t: TileKey) async -> CGImage? {
        if layer == .euRadar { await refreshRainViewer() }
        let p = WeatherTileOverlay.parent(of: t, maxZoom: layer.maxZoom)
        let key = cacheKey(layer, p.key)
        var image = images[key]
        if image == nil, let url = url(layer, p.key) {
            image = await Self.fetch(url)
            if let image { store(key, image) }
        }
        guard let image else { return nil }
        guard p.depth > 0 else { return image }
        let side = Double(image.width) / Double(1 << p.depth)
        let crop = CGRect(x: Double(p.offset.x) * side, y: Double(p.offset.y) * side, width: side, height: side).integral
        guard let piece = image.cropping(to: crop),
              let ctx = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(piece, in: CGRect(x: 0, y: 0, width: 256, height: 256))
        return ctx.makeImage()
    }

    private func store(_ key: String, _ image: CGImage?) {
        inFlight.remove(key)
        guard let image else { return }
        images[key] = image
        order.append(key)
        if order.count > 260 {
            for old in order.prefix(order.count - 220) { images[old] = nil }
            order.removeFirst(order.count - 220)
        }
    }

    func refreshRainViewer() async {
        guard Date.now.timeIntervalSince(rainViewerFetched) > 5 * 60 else { return }
        rainViewerFetched = .now
        struct Maps: Decodable {
            struct Frame: Decodable { var path: String }
            struct Radar: Decodable { var past: [Frame] }
            var host: String
            var radar: Radar
        }
        guard let url = URL(string: "https://api.rainviewer.com/public/weather-maps.json"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let maps = try? JSONDecoder().decode(Maps.self, from: data),
              let last = maps.radar.past.last else { return }
        rainViewerPath = maps.host + last.path
    }

    func url(_ layer: WeatherLayer, _ t: TileKey) -> URL? {
        switch layer {
        case .usRadar:
            return URL(string: "https://mesonet.agron.iastate.edu/cache/tile.py/1.0.0/nexrad-n0q-900913/\(t.z)/\(t.x)/\(t.y).png?\(stamp(layer))")
        case .euRadar:
            guard let base = rainViewerPath else { return nil }
            return URL(string: "\(base)/256/\(t.z)/\(t.x)/\(t.y)/2/1_1.png")
        case .global:
            return URL(string: "https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/IMERG_Precipitation_Rate/default/default/GoogleMapsCompatible_Level6/\(t.z)/\(t.y)/\(t.x).png")
        case .none:
            return nil
        }
    }

    private nonisolated static func fetch(_ url: URL) async -> CGImage? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Contrail-iOS", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    // MARK: Tile math (Web Mercator)

    static func lon(x: Double, z: Int) -> Double { x / pow(2, Double(z)) * 360 - 180 }

    static func lat(y: Double, z: Int) -> Double {
        let n = Double.pi - 2 * Double.pi * y / pow(2, Double(z))
        return atan(sinh(n)) * 180 / .pi
    }

    static func tileX(_ lon: Double, z: Int) -> Double { (lon + 180) / 360 * pow(2, Double(z)) }

    static func tileY(_ lat: Double, z: Int) -> Double {
        let l = max(-85.05, min(85.05, lat)) * .pi / 180
        return (1 - log(tan(l) + 1 / cos(l)) / .pi) / 2 * pow(2, Double(z))
    }

    /// Tiles covering a lat/lon box at a zoom that fits the screen.
    static func tiles(layer: WeatherLayer, south: Double, north: Double, west: Double, east: Double,
                      widthPoints: Double) -> [TileKey] {
        guard layer != .none else { return [] }
        var s = south, n = north, w = west, e = east
        if let b = layer.bounds {
            s = max(s, b.south); n = min(n, b.north); w = max(w, b.west); e = min(e, b.east)
            guard s < n, w < e else { return [] }
        }
        let span = max(0.01, east - west)
        var z = Int((log2(360 / span * widthPoints / 256)).rounded())
        z = max(1, min(layer.maxZoom, z))
        while true {
            let count = 1 << z
            let x0 = max(0, Int(tileX(w, z: z).rounded(.down))), x1 = min(count - 1, Int(tileX(e, z: z).rounded(.down)))
            let y0 = max(0, Int(tileY(n, z: z).rounded(.down))), y1 = min(count - 1, Int(tileY(s, z: z).rounded(.down)))
            guard x0 <= x1, y0 <= y1 else { return [] }
            if (x1 - x0 + 1) * (y1 - y0 + 1) <= 42 || z == 1 {
                return (x0...x1).flatMap { x in (y0...y1).map { TileKey(z: z, x: x, y: $0) } }
            }
            z -= 1
        }
    }
}
