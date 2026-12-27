//
//  AirlineLogo.swift
//  Contrail
//
//  Airline emblems: symbol only, always on a transparent background.
//  Bundled SVGs (Shared/AirlineLogos.xcassets, light + dark) win when present;
//  otherwise icons are fetched at runtime as below.
//  Icons are fetched once, cached, and cleaned up: if a source image comes
//  with a solid background, it is removed by flood-filling from the edges.
//  In dark mode, emblems that are too dark to read get a soft light outline.
//

import SwiftUI
import UIKit

struct AirlineLogo: View {
    let code: String
    var size: CGFloat = 40
    @Environment(\.colorScheme) private var colorScheme
    @State private var logo: AirlineLogoLoader.Logo?
    @State private var failed = false

    /// Single place to change the logo source: square, emblem-only PNGs.
    static func url(for code: String) -> URL? {
        URL(string: "https://www.gstatic.com/flights/airline_logos/70px/\(code.uppercased()).png")
    }

    /// Bundled vector emblem (light/dark variants), if the app ships one.
    static func bundled(_ brand: String) -> UIImage? {
        UIImage(named: "airline-\(brand.lowercased())")
    }

    var body: some View {
        let brand = Directory.brandCode(for: code)
        Group {
            if let bundled = Self.bundled(brand) {
                Image(uiImage: bundled)
                    .resizable()
                    .scaledToFit()
            } else if let logo {
                Image(uiImage: logo.image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    // Keep dark emblems legible on dark backgrounds.
                    .shadow(color: .white.opacity(colorScheme == .dark && logo.isDark ? 0.85 : 0), radius: 0.8)
                    .shadow(color: .white.opacity(colorScheme == .dark && logo.isDark ? 0.5 : 0), radius: 2.5)
            } else {
                AirlineMark(code: brand, size: size)
                    .opacity(failed ? 1 : 0.6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: brand) {
            guard Self.bundled(brand) == nil else { return }
            logo = await AirlineLogoLoader.shared.logo(for: brand)
            failed = logo == nil
        }
    }
}

actor AirlineLogoLoader {
    static let shared = AirlineLogoLoader()

    struct Logo {
        let image: UIImage
        /// Average luminance of the emblem is low (navy, black…).
        let isDark: Bool
    }

    private var cache: [String: Logo] = [:]
    private var missing: Set<String> = []
    private var inFlight: [String: Task<Logo?, Never>] = [:]

    func logo(for code: String) async -> Logo? {
        if let hit = cache[code] { return hit }
        if missing.contains(code) { return nil }
        if let task = inFlight[code] { return await task.value }

        let task = Task<Logo?, Never> {
            guard let url = AirlineLogo.url(for: code),
                  let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = UIImage(data: data)?.cgImage else { return nil }
            return Self.process(image)
        }
        inFlight[code] = task
        let result = await task.value
        inFlight[code] = nil
        if let result { cache[code] = result } else { missing.insert(code) }
        return result
    }

    /// Makes the background transparent and measures how dark the emblem is.
    static func process(_ cg: CGImage) -> Logo? {
        let w = cg.width, h = cg.height
        guard w > 2, h > 2 else { return nil }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        removeSolidBackground(&px, w, h)

        var lum = 0.0, weight = 0.0
        for i in stride(from: 0, to: px.count, by: 4) {
            let a = Double(px[i + 3]) / 255
            guard a > 0.5 else { continue }
            // Premultiplied → straight color.
            let r = Double(px[i]) / 255 / a, g = Double(px[i + 1]) / 255 / a, b = Double(px[i + 2]) / 255 / a
            lum += (0.2126 * r + 0.7152 * g + 0.0722 * b) * a
            weight += a
        }
        guard weight > 0, let out = ctx.makeImage() else { return nil }
        return Logo(image: UIImage(cgImage: out), isDark: lum / weight < 0.3)
    }

    /// If the corners are opaque and share a color, flood-fill that color from
    /// every edge pixel to transparent (keeps same-colored areas inside the emblem).
    static func removeSolidBackground(_ px: inout [UInt8], _ w: Int, _ h: Int) {
        func idx(_ x: Int, _ y: Int) -> Int { (y * w + x) * 4 }
        let corners = [idx(0, 0), idx(w - 1, 0), idx(0, h - 1), idx(w - 1, h - 1)]
        guard corners.allSatisfy({ px[$0 + 3] > 200 }) else { return }   // already transparent
        let ref = (Int(px[corners[0]]), Int(px[corners[0] + 1]), Int(px[corners[0] + 2]))
        func close(_ i: Int, tolerance: Int) -> Bool {
            abs(Int(px[i]) - ref.0) <= tolerance && abs(Int(px[i + 1]) - ref.1) <= tolerance && abs(Int(px[i + 2]) - ref.2) <= tolerance
        }
        guard corners.allSatisfy({ close($0, tolerance: 24) }) else { return }

        var visited = [Bool](repeating: false, count: w * h)
        var stack: [(Int, Int)] = []
        for x in 0..<w { stack.append((x, 0)); stack.append((x, h - 1)) }
        for y in 0..<h { stack.append((0, y)); stack.append((w - 1, y)) }
        while let (x, y) = stack.popLast() {
            guard x >= 0, y >= 0, x < w, y < h, !visited[y * w + x] else { continue }
            visited[y * w + x] = true
            let i = idx(x, y)
            guard px[i + 3] > 0, close(i, tolerance: 40) else { continue }
            px[i] = 0; px[i + 1] = 0; px[i + 2] = 0; px[i + 3] = 0
            stack.append((x + 1, y)); stack.append((x - 1, y)); stack.append((x, y + 1)); stack.append((x, y - 1))
        }
    }
}
