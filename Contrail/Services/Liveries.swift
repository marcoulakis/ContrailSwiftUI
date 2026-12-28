//
//  Liveries.swift
//  Contrail
//
//  Side-view pictures of the plane in its airline's paint.
//
//  Upstream contract (to be built): the server composes the airline's paint
//  module over the aircraft base and returns the finished picture.
//
//      GET /v1/livery?airline={brand IATA}&model={model key}&w={pixels}
//      200 → transparent PNG, nose to the left
//      404 → no paint for that airline (the app shows its own plane)
//
//      GET /v1/livery?model={model key}&w={pixels}
//      200 → the same aircraft unpainted (white), for type-only pictures
//
//  Model keys are the aircraft base names, e.g. "Airbus-A320neo" or
//  "Boeing-787-9". Until that server exists, `MockLiveryProvider` serves the
//  airline's A320neo (or the white base of any type) from pictures bundled
//  with the app.
//

import UIKit

struct LiveryRequest: Hashable {
    /// Brand IATA code: subsidiaries share the parent's paint ("JJ" → "LA").
    /// Nil asks for the unpainted aircraft.
    var airline: String?
    /// Aircraft base, or nil when the type isn't known.
    var model: String?
}

protocol LiveryProvider: Sendable {
    func image(for request: LiveryRequest) async -> UIImage?
}

/// Stand-in for the upstream: one bundled painted picture per airline
/// (A320neo), used for the A320 family or an unknown type; any other type
/// comes back unpainted, so the shape is always right.
struct MockLiveryProvider: LiveryProvider {
    func image(for request: LiveryRequest) async -> UIImage? {
        let names: [String]
        if let airline = request.airline {
            let a320 = request.model.map { $0.hasPrefix("Airbus-A32") || $0.hasPrefix("Airbus-A319") } ?? true
            names = (request.model.map { ["livery-\(airline)-\($0)"] } ?? [])
                + (a320 ? ["livery-\(airline)"] : request.model.map { ["aircraft-\($0)"] } ?? [])
        } else if let model = request.model {
            names = ["aircraft-\(model)"]
        } else {
            return nil
        }
        for name in names {
            if let url = Bundle.main.url(forResource: name, withExtension: "png"),
               let data = try? Data(contentsOf: url) { return UIImage(data: data, scale: 3) }
        }
        return nil
    }
}

@MainActor
enum Liveries {
    static var provider: LiveryProvider = MockLiveryProvider()
    private static var cache: [LiveryRequest: UIImage] = [:]
    private static var missing: Set<LiveryRequest> = []

    static func request(airline code: String?, aircraft: String?) -> LiveryRequest? {
        guard let code, !code.isEmpty else { return nil }
        return LiveryRequest(airline: Directory.brandCode(for: code), model: AircraftModels.key(for: aircraft))
    }

    /// The unpainted aircraft.
    static func request(aircraft: String?) -> LiveryRequest? {
        AircraftModels.key(for: aircraft).map { LiveryRequest(airline: nil, model: $0) }
    }

    static func cached(_ r: LiveryRequest) -> UIImage? { cache[r] }

    static func image(for r: LiveryRequest) async -> UIImage? {
        if let hit = cache[r] { return hit }
        if missing.contains(r) { return nil }
        let image = await provider.image(for: r)
        if let image { cache[r] = image } else { missing.insert(r) }
        return image
    }
}

/// Maps provider type names ("Boeing 787-9 Dreamliner", "Airbus A320 NEO",
/// "Embraer 195") to the aircraft bases.
enum AircraftModels {
    static let keys = [
        "ATR-42-600", "ATR-72-600", "Airbus-A220-100", "Airbus-A220-300", "Airbus-A300-600", "Airbus-A310-300",
        "Airbus-A318", "Airbus-A319", "Airbus-A319neo", "Airbus-A320-200", "Airbus-A320neo", "Airbus-A321-200",
        "Airbus-A321LR", "Airbus-A321XLR", "Airbus-A321neo", "Airbus-A330-200", "Airbus-A330-300",
        "Airbus-A330-800neo", "Airbus-A330-900neo", "Airbus-A340-200", "Airbus-A340-300", "Airbus-A340-500",
        "Airbus-A340-600", "Airbus-A350-1000", "Airbus-A350-900", "Airbus-A380-800", "Boeing-707-320B",
        "Boeing-717-200", "Boeing-727-200", "Boeing-737-300-classic", "Boeing-737-600", "Boeing-737-700",
        "Boeing-737-800", "Boeing-737-900ER", "Boeing-737-MAX-10", "Boeing-737-MAX-7", "Boeing-737-MAX-8",
        "Boeing-737-MAX-9", "Boeing-747-200", "Boeing-747-400", "Boeing-747-8", "Boeing-757-200", "Boeing-757-300",
        "Boeing-767-200", "Boeing-767-300ER", "Boeing-767-400ER", "Boeing-777-200ER", "Boeing-777-300ER",
        "Boeing-787-10", "Boeing-787-8", "Boeing-787-9", "Bombardier-CRJ200", "Bombardier-CRJ700",
        "Bombardier-CRJ900", "De-Havilland-Dash-8-Q400", "Douglas-DC-8-63", "Embraer-E170", "Embraer-E175",
        "Embraer-E190", "Embraer-E195", "Embraer-ERJ-135", "Embraer-ERJ-145", "McDonnell-Douglas-DC-10",
        "McDonnell-Douglas-MD-11", "McDonnell-Douglas-MD-82",
    ]

    /// The family's usual variant when the name gives no more than the family.
    private static let families: [String: String] = [
        "a220": "Airbus-A220-300", "a320": "Airbus-A320-200", "a321": "Airbus-A321-200", "a319": "Airbus-A319",
        "a330": "Airbus-A330-300", "a340": "Airbus-A340-300", "a350": "Airbus-A350-900", "a380": "Airbus-A380-800",
        "737max": "Boeing-737-MAX-8", "737": "Boeing-737-800", "747": "Boeing-747-400", "757": "Boeing-757-200",
        "767": "Boeing-767-300ER", "777": "Boeing-777-300ER", "787": "Boeing-787-9", "atr72": "ATR-72-600",
        "atr42": "ATR-42-600", "dash8": "De-Havilland-Dash-8-Q400", "q400": "De-Havilland-Dash-8-Q400",
        "crj": "Bombardier-CRJ900", "md11": "McDonnell-Douglas-MD-11",
    ]

    /// Overall length in meters, to draw types at their true relative size.
    static func length(_ key: String) -> Double {
        let table: [String: Double] = [
            "ATR-42-600": 22.7, "ATR-72-600": 27.2, "Airbus-A220-100": 35, "Airbus-A220-300": 38.7,
            "Airbus-A300-600": 54.1, "Airbus-A310-300": 46.7, "Airbus-A318": 31.4, "Airbus-A319": 33.8,
            "Airbus-A319neo": 33.8, "Airbus-A320-200": 37.6, "Airbus-A320neo": 37.6, "Airbus-A321-200": 44.5,
            "Airbus-A321LR": 44.5, "Airbus-A321XLR": 44.5, "Airbus-A321neo": 44.5, "Airbus-A330-200": 58.8,
            "Airbus-A330-300": 63.7, "Airbus-A330-800neo": 58.8, "Airbus-A330-900neo": 63.7, "Airbus-A340-200": 59.4,
            "Airbus-A340-300": 63.7, "Airbus-A340-500": 67.9, "Airbus-A340-600": 75.4, "Airbus-A350-1000": 73.8,
            "Airbus-A350-900": 66.8, "Airbus-A380-800": 72.7, "Boeing-707-320B": 46.6, "Boeing-717-200": 37.8,
            "Boeing-727-200": 46.7, "Boeing-737-300-classic": 33.4, "Boeing-737-600": 31.2, "Boeing-737-700": 33.6,
            "Boeing-737-800": 39.5, "Boeing-737-900ER": 42.1, "Boeing-737-MAX-10": 43.8, "Boeing-737-MAX-7": 35.6,
            "Boeing-737-MAX-8": 39.5, "Boeing-737-MAX-9": 42.2, "Boeing-747-200": 70.6, "Boeing-747-400": 70.7,
            "Boeing-747-8": 76.3, "Boeing-757-200": 47.3, "Boeing-757-300": 54.4, "Boeing-767-200": 48.5,
            "Boeing-767-300ER": 54.9, "Boeing-767-400ER": 61.4, "Boeing-777-200ER": 63.7, "Boeing-777-300ER": 73.9,
            "Boeing-787-10": 68.3, "Boeing-787-8": 56.7, "Boeing-787-9": 62.8, "Bombardier-CRJ200": 26.8,
            "Bombardier-CRJ700": 32.3, "Bombardier-CRJ900": 36.2, "De-Havilland-Dash-8-Q400": 32.8,
            "Douglas-DC-8-63": 57.1, "Embraer-E170": 29.9, "Embraer-E175": 31.7, "Embraer-E190": 36.2,
            "Embraer-E195": 38.7, "Embraer-ERJ-135": 26.3, "Embraer-ERJ-145": 29.9, "McDonnell-Douglas-DC-10": 55.5,
            "McDonnell-Douglas-MD-11": 61.6, "McDonnell-Douglas-MD-82": 45.1,
        ]
        return table[key] ?? 40
    }

    /// Short label for a provider type name: "Boeing 737 MAX 8" → "B737 MAX 8",
    /// "Airbus A321" → "A321", "Embraer 195" → "E195".
    static func shortName(_ name: String) -> String {
        var s = name.replacingOccurrences(of: " Dreamliner", with: "")
        for (long, short) in [("Boeing ", "B"), ("Airbus ", ""), ("Embraer ERJ", "ERJ"), ("Embraer E", "E"), ("Embraer ", "E"),
                              ("Bombardier ", ""), ("De Havilland Canada ", ""), ("McDonnell Douglas ", "")] where s.hasPrefix(long) {
            s = short + s.dropFirst(long.count)
            break
        }
        return s
    }

    /// Who built it, for "60% Airbus".
    static func maker(_ name: String) -> String? {
        let n = name.lowercased()
        for (needle, maker) in [("airbus", "Airbus"), ("boeing", "Boeing"), ("embraer", "Embraer"), ("bombardier", "Bombardier"),
                                ("atr", "ATR"), ("havilland", "De Havilland"), ("douglas", "McDonnell Douglas")] where n.contains(needle) {
            return maker
        }
        if n.hasPrefix("a3") || n.hasPrefix("a2") { return "Airbus" }
        if n.hasPrefix("7") || n.hasPrefix("b7") { return "Boeing" }
        return nil
    }

    private static let makers = ["mcdonnelldouglas", "dehavillandcanada", "dehavilland", "bombardier", "embraer",
                                 "airbus", "boeing", "douglas", "atr"]

    private static func compact(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// The model part of a base, e.g. "Boeing-737-MAX-8" → "737max8".
    private static func model(_ key: String) -> String {
        var c = compact(key)
        for m in makers where c.hasPrefix(m) { c.removeFirst(m.count); break }
        return c
    }

    static func key(for name: String?) -> String? {
        guard let name, !name.isEmpty else { return nil }
        var n = compact(name)
        for m in makers where n.hasPrefix(m) && m != "atr" { n.removeFirst(m.count); break }
        n = n.replacingOccurrences(of: "dreamliner", with: "")
            .replacingOccurrences(of: "classic", with: "")
            .replacingOccurrences(of: "dash8400", with: "dash8q400")
        // The A330-800/-900 are only built as neos.
        if !n.contains("neo") { n = n.replacingOccurrences(of: "a330900", with: "a330900neo").replacingOccurrences(of: "a330800", with: "a330800neo") }
        // "Embraer 195" → "e195"; "Embraer ERJ-145" stays "erj145".
        if name.lowercased().contains("embraer"), n.first?.isNumber == true { n = "e" + n }
        // "Boeing 737 MAX 8" and "737-8" are the same plane.
        if n.range(of: #"^737[789]$|^73710$"#, options: .regularExpression) != nil {
            n = "737max" + n.dropFirst(3)
        }

        // Longest base whose model appears in the name: "a320neo" beats "a320".
        let hits = keys.filter { n.contains(model($0)) }
        if let best = hits.max(by: { model($0).count < model($1).count }) { return best }
        // Otherwise the family's usual variant: "Airbus A320" → A320-200.
        return families.keys.sorted { $0.count > $1.count }.first { n.hasPrefix($0) || n.contains($0) }.flatMap { families[$0] }
    }
}
