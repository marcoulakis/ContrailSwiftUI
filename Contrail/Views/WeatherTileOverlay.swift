//
//  WeatherTileOverlay.swift
//  Contrail
//
//  The weather layer as a native MapKit tile overlay, so MapKit draws it in
//  the same frame as the map itself: it never lags or drifts while panning,
//  zooming or tilting.
//

import MapKit
import ImageIO
import UniformTypeIdentifiers

final class WeatherTileOverlay: MKTileOverlay {
    let layer: WeatherLayer
    let stamp: String

    init(layer: WeatherLayer, stamp: String) {
        self.layer = layer
        self.stamp = stamp
        super.init(urlTemplate: nil)
        canReplaceMapContent = false
        tileSize = CGSize(width: 256, height: 256)
        minimumZ = 0
        maximumZ = 21
    }

    /// Only where the layer has data, so MapKit never asks for the rest.
    override var boundingMapRect: MKMapRect {
        guard let b = layer.bounds else { return .world }
        let nw = MKMapPoint(CLLocationCoordinate2D(latitude: b.north, longitude: b.west))
        let se = MKMapPoint(CLLocationCoordinate2D(latitude: b.south, longitude: b.east))
        return MKMapRect(x: nw.x, y: nw.y, width: se.x - nw.x, height: se.y - nw.y)
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let layer = layer
        let key = TileKey(z: path.z, x: path.x, y: path.y)
        Task { @MainActor in
            let image = await WeatherTiles.shared.tile(layer, key)
            result(image.flatMap(Self.png) ?? Self.empty, nil)
        }
    }

    /// The tile at the layer's deepest zoom that contains `t`, how many levels
    /// up it is, and which piece of it `t` covers.
    static func parent(of t: TileKey, maxZoom: Int) -> (key: TileKey, depth: Int, offset: (x: Int, y: Int)) {
        let d = max(0, t.z - maxZoom)
        let mask = (1 << d) - 1
        return (TileKey(z: t.z - d, x: t.x >> d, y: t.y >> d), d, (t.x & mask, t.y & mask))
    }

    static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// A transparent tile for places with no data.
    static let empty: Data? = {
        guard let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let image = ctx.makeImage() else { return nil }
        return png(image)
    }()
}
