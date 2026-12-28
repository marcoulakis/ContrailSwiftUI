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
//  Model keys are the aircraft base names, e.g. "Airbus-A320neo" or
//  "Boeing-787-9". Until that server exists, `MockLiveryProvider` serves the
//  airline's A320neo from pictures bundled with the app.
//

import UIKit

struct LiveryRequest: Hashable {
    /// Brand IATA code: subsidiaries share the parent's paint ("JJ" → "LA").
    var airline: String
    /// Aircraft base, or nil when the type isn't known.
    var model: String?
}

protocol LiveryProvider: Sendable {
    func image(for request: LiveryRequest) async -> UIImage?
}

/// Stand-in for the upstream: one bundled picture per airline (A320neo),
/// whatever the type.
struct MockLiveryProvider: LiveryProvider {
    func image(for request: LiveryRequest) async -> UIImage? {
        guard let url = Bundle.main.url(forResource: "livery-\(request.airline)", withExtension: "png"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data, scale: 3)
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
