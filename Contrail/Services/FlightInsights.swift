//
//  FlightInsights.swift
//  Contrail
//
//  Extra live data shown on a flight's page, fetched on demand and cached:
//  - aircraft details and the inbound leg (AeroDataBox)
//  - the flight number's punctuality record (AeroDataBox)
//  - current airport delays (AeroDataBox)
//  - current weather at each airport (Open-Meteo, free, no key)
//
//  AeroDataBox endpoints (RapidAPI spec v1.15):
//    GET /aircrafts/Reg/{reg}                       TIER 1
//    GET /flights/Reg/{reg}/{yyyy-MM-dd}            TIER 2
//    GET /flights/{number}/delays                   TIER 3
//    GET /airports/Icao/{icao}/delays               TIER 3
//

import Foundation

struct AircraftDetails: Codable, Hashable {
    var registration: String
    var model: String?
    var typeName: String?
    var airlineName: String?
    var seats: Int?
    var firstFlight: Date?
    var ageYears: Double?
}

/// The flight the same airplane operates right before this one.
struct InboundLeg: Codable, Hashable {
    var number: String
    var from: AirportInfo
    var to: AirportInfo
    var status: FlightStatus
    var scheduledArrival: Date?
    var bestArrival: Date?
    var delayMinutes: Int?
}

/// How the flight number has performed recently at its origin.
struct PunctualityRecord: Codable, Hashable {
    struct Bucket: Codable, Hashable {
        var label: String
        var share: Double      // 0…1
        var tone: Int          // 0 early, 1 on time, 2 slight, 3 moderate, 4 severe
    }
    var observed: Int
    var medianDelayMinutes: Int?
    var buckets: [Bucket]
    var lateShare: Double { buckets.filter { $0.tone >= 2 }.map(\.share).reduce(0, +) }
}

struct AirportConditions: Codable, Hashable {
    var departureMedianDelayMinutes: Int?
    var arrivalMedianDelayMinutes: Int?
    var delayIndex: Double?           // 0…5, lower is better
    var cancellations: Int?
}

struct Weather: Codable, Hashable {
    var temperatureC: Double
    var code: Int
    var isDay: Bool

    var summary: String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51, 53, 55, 56, 57: "Drizzle"
        case 61, 63, 65, 66, 67, 80, 81, 82: "Rain"
        case 71, 73, 75, 77, 85, 86: "Snow"
        case 95, 96, 99: "Thunderstorms"
        default: "—"
        }
    }

    var symbol: String {
        switch code {
        case 0, 1: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "thermometer.medium"
        }
    }

    /// Weather alone is a good-enough sign of trouble at an airport.
    var isDisruptive: Bool { [45, 48, 65, 67, 75, 82, 86, 95, 96, 99].contains(code) }
}

enum InsightError: LocalizedError {
    case needsLiveData
    var errorDescription: String? { "Connect AeroDataBox in Settings to see live details." }
}

/// Fetches and caches insights. Cache lives in memory and in UserDefaults so
/// reopening a flight doesn't spend API quota again.
actor FlightInsights {
    static let shared = FlightInsights()

    private var memory: [String: (Date, Data)] = [:]
    private let defaults = UserDefaults.standard
    private let session = URLSession.shared
    private let host = "aerodatabox.p.rapidapi.com"

    // MARK: Public

    func aircraft(registration reg: String) async throws -> AircraftDetails? {
        try await cached("aircraft.\(reg)", ttl: 30 * 86_400) {
            guard let data = try await self.aero("/aircrafts/Reg/\(Self.path(reg))") else { return nil }
            let dto = try JSONDecoder().decode(AircraftDTO.self, from: data)
            return AircraftDetails(registration: dto.reg ?? reg, model: dto.model, typeName: dto.typeName,
                                   airlineName: dto.airlineName, seats: dto.numSeats,
                                   firstFlight: (dto.firstFlightDate ?? dto.rolloutDate ?? dto.deliveryDate).flatMap(Self.parseDate),
                                   ageYears: dto.ageYears)
        }
    }

    /// Aircraft details already fetched for a flight, without spending quota.
    func cachedAircraft(registration reg: String) -> AircraftDetails? {
        let key = "aircraft.\(reg)"
        guard let (_, data) = memory[key] ?? defaults.data(forKey: "insight.\(key)").flatMap(Self.unwrap) else { return nil }
        return (try? JSONDecoder().decode(AircraftDetails?.self, from: data)) ?? nil
    }

    func inbound(for s: FlightSnapshot) async throws -> InboundLeg? {
        guard let reg = s.registration, let dep = s.departure.scheduled else { return nil }
        let day = Self.localDay(dep, s.departure.airport.timeZone)
        return try await cached("inbound.\(s.id)", ttl: 15 * 60) {
            guard let data = try await self.aero("/flights/Reg/\(Self.path(reg))/\(day)",
                                                 query: [("dateLocalRole", "Both"), ("withAircraftImage", "false"), ("withLocation", "false")])
            else { return nil }
            let legs = try AeroDataBoxProvider.decode(data)
            let origin = s.departure.airport.code
            return legs
                .filter { $0.arrival.airport.code == origin && ($0.arrival.scheduled ?? .distantFuture) <= dep }
                .max { ($0.arrival.scheduled ?? .distantPast) < ($1.arrival.scheduled ?? .distantPast) }
                .map { InboundLeg(number: $0.number, from: $0.departure.airport, to: $0.arrival.airport,
                                  status: $0.status, scheduledArrival: $0.arrival.scheduled,
                                  bestArrival: $0.arrival.runway ?? $0.arrival.best, delayMinutes: $0.arrival.delayMinutes) }
        }
    }

    func punctuality(number: String, originICAO: String?) async throws -> PunctualityRecord? {
        let n = FlightNumber.normalize(number)
        return try await cached("punctuality.\(n)", ttl: 3 * 86_400) {
            guard let data = try await self.aero("/flights/\(Self.path(n))/delays") else { return nil }
            let dto = try JSONDecoder().decode(FlightDelaysDTO.self, from: data)
            let all = (dto.origins ?? []) + (dto.destinations ?? [])
            let pick = all.first { $0.airportIcao == originICAO && $0.class == "Flight" }
                ?? all.first { $0.class == "Flight" } ?? all.first
            guard let pick else { return nil }
            return Self.record(from: pick)
        }
    }

    func conditions(icao: String) async throws -> AirportConditions? {
        try await cached("conditions.\(icao)", ttl: 20 * 60) {
            guard let data = try await self.aero("/airports/Icao/\(Self.path(icao))/delays") else { return nil }
            let dto = try JSONDecoder().decode(AirportDelayDTO.self, from: data)
            return AirportConditions(
                departureMedianDelayMinutes: dto.departuresDelayInformation?.medianDelay.flatMap(Self.minutes),
                arrivalMedianDelayMinutes: dto.arrivalsDelayInformation?.medianDelay.flatMap(Self.minutes),
                delayIndex: dto.departuresDelayInformation?.delayIndex ?? dto.arrivalsDelayInformation?.delayIndex,
                cancellations: dto.departuresDelayInformation?.numCancelled)
        }
    }

    func weather(_ airport: AirportInfo) async throws -> Weather? {
        guard let c = airport.coordinate else { return nil }
        return try await cached("weather.\(airport.code)", ttl: 30 * 60) {
            var u = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
            u.queryItems = [.init(name: "latitude", value: String(format: "%.4f", c.latitude)),
                            .init(name: "longitude", value: String(format: "%.4f", c.longitude)),
                            .init(name: "current", value: "temperature_2m,weather_code,is_day")]
            let (data, response) = try await self.session.data(from: u.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let dto = try JSONDecoder().decode(OpenMeteoDTO.self, from: data)
            return Weather(temperatureC: dto.current.temperature_2m, code: dto.current.weather_code, isDay: dto.current.is_day == 1)
        }
    }

    // MARK: Plumbing

    func cached<T: Codable>(_ key: String, ttl: TimeInterval, fetch: () async throws -> T?) async throws -> T? {
        let storeKey = "insight.\(key)"
        if let (at, data) = memory[key] ?? (defaults.data(forKey: storeKey).flatMap(Self.unwrap)),
           Date.now.timeIntervalSince(at) < ttl {
            return try? JSONDecoder().decode(T?.self, from: data)
        }
        let value = try await fetch()
        if let data = try? JSONEncoder().encode(value) {
            memory[key] = (.now, data)
            defaults.set(Self.wrap(.now, data), forKey: storeKey)
        }
        return value
    }

    private static func wrap(_ date: Date, _ data: Data) -> Data {
        var d = withUnsafeBytes(of: date.timeIntervalSince1970) { Data($0) }
        d.append(data)
        return d
    }

    private static func unwrap(_ d: Data) -> (Date, Data)? {
        guard d.count > 8 else { return nil }
        let t = d.prefix(8).withUnsafeBytes { $0.loadUnaligned(as: Double.self) }
        return (Date(timeIntervalSince1970: t), d.dropFirst(8))
    }

    /// Calls AeroDataBox; nil for "no data" responses.
    func aero(_ path: String, query: [(String, String)] = []) async throws -> Data? {
        guard ProviderFactory.isLive, let key = Keychain.string(for: SettingsKeys.rapidAPIKey), !key.isEmpty else {
            throw InsightError.needsLiveData
        }
        var u = URLComponents()
        u.scheme = "https"; u.host = host; u.percentEncodedPath = path
        if !query.isEmpty { u.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        guard let url = u.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(key, forHTTPHeaderField: "X-RapidAPI-Key")
        request.setValue(host, forHTTPHeaderField: "X-RapidAPI-Host")
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return data
        case 204, 404: return nil
        case 401, 403: throw ProviderError.unauthorized
        case 429: throw ProviderError.rateLimited
        case let code: throw ProviderError.server(code)
        }
    }

    static func path(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "").addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s
    }

    static func localDay(_ date: Date, _ tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func parseDate(_ s: String) -> Date? {
        ISO8601DateFormatter().date(from: s) ?? AeroDataBoxProvider.DTO.parseTime(s) ?? {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            return f.date(from: String(s.prefix(10)))
        }()
    }

    /// "[-]hh:mm:ss" (optionally "d.hh:mm:ss") → whole minutes.
    static func minutes(_ span: String) -> Int? {
        let negative = span.hasPrefix("-")
        var body = negative ? String(span.dropFirst()) : span
        var days = 0
        if let dot = body.firstIndex(of: "."), body[..<dot].allSatisfy(\.isNumber), body[body.index(after: dot)...].contains(":") {
            days = Int(body[..<dot]) ?? 0
            body = String(body[body.index(after: dot)...])
        }
        let p = body.split(separator: ":").compactMap { Double($0) }
        guard p.count >= 2 else { return nil }
        let total = Double(days) * 1440 + p[0] * 60 + p[1] + (p.count > 2 ? p[2] / 60 : 0)
        return Int((negative ? -total : total).rounded())
    }

    static func record(from d: FlightDelaysDTO.Entry) -> PunctualityRecord {
        let total = max(1, d.numConsideredFlights ?? 0)
        // Group the provider's brackets into five easy-to-read bands.
        var shares = [Double](repeating: 0, count: 5)
        for b in d.numFlightsDelayedBrackets ?? [] {
            let from = b.delayedFrom.flatMap(minutes) ?? Int.min
            let share = b.percentage.map { $0 > 1 ? $0 / 100 : $0 } ?? Double(b.num ?? 0) / Double(total)
            let band: Int
            switch from {
            case ..<(-5): band = 0
            case ..<15: band = 1
            case ..<30: band = 2
            case ..<45: band = 3
            default: band = 4
            }
            shares[band] += share
        }
        let labels = ["Early", "On time", "15–30 min late", "30–45 min late", "45+ min late"]
        return PunctualityRecord(observed: d.numConsideredFlights ?? 0,
                                 medianDelayMinutes: d.medianDelay.flatMap(minutes),
                                 buckets: labels.indices.map { .init(label: labels[$0], share: min(1, shares[$0]), tone: $0) })
    }

    // MARK: Wire formats

    struct AircraftDTO: Decodable {
        var reg, model, typeName, airlineName: String?
        var numSeats: Int?
        var firstFlightDate, rolloutDate, deliveryDate: String?
        var ageYears: Double?
    }

    struct FlightDelaysDTO: Decodable {
        struct Bracket: Decodable { var delayedFrom: String?; var delayedTo: String?; var num: Int?; var percentage: Double? }
        struct Entry: Decodable {
            var airportIcao: String?
            var `class`: String?
            var medianDelay: String?
            var numConsideredFlights: Int?
            var numFlightsDelayedBrackets: [Bracket]?
        }
        var origins: [Entry]?
        var destinations: [Entry]?
    }

    struct AirportDelayDTO: Decodable {
        struct Batch: Decodable { var numCancelled: Int?; var medianDelay: String?; var delayIndex: Double? }
        var departuresDelayInformation: Batch?
        var arrivalsDelayInformation: Batch?
    }

    struct OpenMeteoDTO: Decodable {
        struct Current: Decodable { var temperature_2m: Double; var weather_code: Int; var is_day: Int }
        var current: Current
    }
}
