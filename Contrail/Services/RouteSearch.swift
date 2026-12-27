//
//  RouteSearch.swift
//  Contrail
//
//  Flights between two airports on a day, from the origin's departures board.
//  AeroDataBox: GET /flights/airports/Iata/{code}/{fromLocal}/{toLocal}
//  (windows of at most 12 hours, so a day is two calls; TIER 2).
//

import Foundation

enum RouteSearch {
    static func flights(from origin: String, to destination: String, on day: Date) async throws -> [FlightSnapshot] {
        guard ProviderFactory.isLive, let key = Keychain.string(for: SettingsKeys.rapidAPIKey) else {
            throw InsightError.needsLiveData
        }
        let d = AeroDataBoxProvider.dayString(day)
        var all: [FlightSnapshot] = []
        for (start, end) in [("00:00", "11:59"), ("12:00", "23:59")] {
            all += try await window(origin, "\(d)T\(start)", "\(d)T\(end)", key: key)
        }
        var seen = Set<String>()
        return all
            .filter { $0.arrival.airport.code == destination.uppercased() || $0.arrival.airport.icao == destination.uppercased() }
            .filter { !$0.isCodeshare }
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.departure.scheduled ?? .distantFuture) < ($1.departure.scheduled ?? .distantFuture) }
    }

    private static func window(_ code: String, _ from: String, _ to: String, key: String) async throws -> [FlightSnapshot] {
        let host = "aerodatabox.p.rapidapi.com"
        var u = URLComponents()
        u.scheme = "https"; u.host = host
        u.path = "/flights/airports/Iata/\(code.uppercased())/\(from)/\(to)"
        u.queryItems = [.init(name: "withLeg", value: "true"), .init(name: "direction", value: "Departure"),
                        .init(name: "withCancelled", value: "true"), .init(name: "withCodeshared", value: "false"),
                        .init(name: "withCargo", value: "false"), .init(name: "withPrivate", value: "false")]
        guard let url = u.url else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(key, forHTTPHeaderField: "X-RapidAPI-Key")
        request.setValue(host, forHTTPHeaderField: "X-RapidAPI-Host")
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 204, 404: return []
        case 401, 403: throw ProviderError.unauthorized
        case 429: throw ProviderError.rateLimited
        case let c: throw ProviderError.server(c)
        }
        struct Board: Decodable { var departures: [AeroDataBoxProvider.DTO.Flight]? }
        do {
            return try JSONDecoder().decode(Board.self, from: data).departures?.compactMap { $0.snapshot() } ?? []
        } catch {
            throw ProviderError.decoding(String(describing: error))
        }
    }
}
