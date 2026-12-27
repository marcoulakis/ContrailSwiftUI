//
//  AirportBoard.swift
//  Contrail
//
//  Everything the airport screen shows:
//  - departures and arrivals boards (AeroDataBox FIDS,
//    GET /flights/airports/iata/{code}/{fromLocal}/{toLocal}, at most 12 h per call);
//  - the official weather report (METAR from aviationweather.gov, free, no key);
//  - the numbers derived from them (punctuality, delay trend, busiest routes...).
//

import Foundation

extension AirportInfo {
    struct Coordinate: Codable, Hashable {
        var latitude: Double
        var longitude: Double
    }
}

// MARK: - Board

/// One row of a departures or arrivals board.
struct BoardFlight: Codable, Hashable, Identifiable {
    var number: String
    var airline: AirlineInfo
    var isDeparture: Bool
    /// The far end: destination for departures, origin for arrivals.
    var other: AirportInfo
    /// Gate times at this airport.
    var scheduled: Date
    var revised: Date?
    var runway: Date?
    var terminal: String?
    var gate: String?
    var status: FlightStatus

    var id: String { "\(isDeparture ? "D" : "A")-\(number)-\(Int(scheduled.timeIntervalSince1970))" }
    var best: Date { revised ?? scheduled }
    var delayMinutes: Int { Int((best.timeIntervalSince(scheduled) / 60).rounded()) }
    var airlineCode: String { airline.iata ?? String(number.prefix(2)).trimmingCharacters(in: .whitespaces) }

    /// Has pushed back (departures) or reached the gate (arrivals).
    func isDone(now: Date) -> Bool {
        if isDeparture {
            return status.isAirborne || status == .arrived || (runway.map { $0 <= now } ?? false)
        }
        return status == .arrived
    }

    /// Delay bands used by every chart.
    enum Band: Int, Codable, CaseIterable, Hashable {
        case onTime, late15, late45, canceled, diverted

        var label: String {
            switch self {
            case .onTime: "On Time"
            case .late15: "15m Late"
            case .late45: "45m Late"
            case .canceled: "Canceled"
            case .diverted: "Diverted"
            }
        }
    }

    var band: Band {
        if status == .canceled { return .canceled }
        if status == .diverted { return .diverted }
        return delayMinutes >= 45 ? .late45 : delayMinutes >= 15 ? .late15 : .onTime
    }
}

/// Both boards of one local day.
struct AirportDay: Codable, Hashable {
    var departures: [BoardFlight]
    var arrivals: [BoardFlight]
    var fetchedAt: Date

    func flights(departures dep: Bool) -> [BoardFlight] { dep ? departures : arrivals }
}

// MARK: - METAR

/// The airport's official weather report.
struct Metar: Codable, Hashable {
    var station: String
    var observed: Date
    var raw: String
    var temperatureC: Double?
    var windDirection: Int?          // nil when variable
    var windKnots: Double?
    var gustKnots: Double?
    var visibilityMiles: Double?
    var visibilityPlus: Bool
    var cavok: Bool
    var ceilingFeet: Int?            // lowest broken or overcast layer
    var lowestCover: String?
    var weather: String?
    var category: String?            // VFR, MVFR, IFR, LIFR

    var windKmh: Double? { windKnots.map { $0 * 1.852 } }
    var gustKmh: Double? { gustKnots.map { $0 * 1.852 } }
    var visibilityKm: Double? { cavok ? 10 : visibilityMiles.map { $0 * 1.609 } }

    /// "10+ km", "4.8 km".
    var visibilityText: String {
        guard let km = visibilityKm else { return "—" }
        if cavok || km >= 9.5 || (visibilityPlus && km >= 9) { return "10+ km" }
        return km < 5 ? String(format: "%.1f km", km) : "\(Int(km.rounded())) km"
    }

    var ceilingText: String {
        guard let ft = ceilingFeet else { return "None" }
        return "\(ft.formatted()) ft"
    }

    enum Rules: Int, CaseIterable, Comparable {
        case lifr, ifr, mvfr, vfr
        static func < (a: Rules, b: Rules) -> Bool { a.rawValue < b.rawValue }

        var code: String { ["LIFR", "IFR", "MVFR", "VFR"][rawValue] }
        var name: String {
            ["Low Instrument Flight Rules", "Instrument Flight Rules", "Marginal Visual Flight Rules", "Visual Flight Rules"][rawValue]
        }
        var summary: String {
            switch self {
            case .vfr: "Skies are clear with good visibility"
            case .mvfr: "Low clouds or haze, flights may slow down"
            case .ifr: "Low clouds or poor visibility, expect delays"
            case .lifr: "Very low clouds or fog, expect long delays"
            }
        }

        static func ceiling(_ ft: Int?) -> Rules {
            guard let ft else { return .vfr }
            return ft < 500 ? .lifr : ft < 1000 ? .ifr : ft <= 3000 ? .mvfr : .vfr
        }

        static func visibility(_ miles: Double?) -> Rules {
            guard let m = miles else { return .vfr }
            return m < 1 ? .lifr : m < 3 ? .ifr : m <= 5 ? .mvfr : .vfr
        }
    }

    var ceilingRules: Rules { Rules.ceiling(ceilingFeet) }
    var visibilityRules: Rules { cavok ? .vfr : Rules.visibility(visibilityMiles) }
    var rules: Rules {
        if let category, let r = Rules.allCases.first(where: { $0.code == category.uppercased() }) { return r }
        return min(ceilingRules, visibilityRules)
    }

    /// Plain-words sky, from the present weather and the cloud layers.
    var condition: String {
        let wx = weather ?? ""
        if wx.contains("TS") { return "Thunderstorms" }
        if wx.contains("SN") { return "Snow" }
        if wx.contains("RA") || wx.contains("DZ") { return wx.contains("SH") ? "Showers" : "Rain" }
        if wx.contains("FG") { return "Fog" }
        if wx.contains("BR") { return "Mist" }
        if wx.contains("HZ") || wx.contains("FU") { return "Haze" }
        switch lowestCover?.uppercased() {
        case "OVC", "OVX": return "Overcast"
        case "BKN": return "Mostly Cloudy"
        case "SCT": return "Partly Cloudy"
        case "FEW": return "Mostly Clear"
        default: return "Clear"
        }
    }

    func symbol(isNight: Bool) -> String {
        switch condition {
        case "Thunderstorms": "cloud.bolt.rain.fill"
        case "Snow": "cloud.snow.fill"
        case "Rain", "Showers": "cloud.rain.fill"
        case "Fog", "Mist", "Haze": "cloud.fog.fill"
        case "Overcast", "Mostly Cloudy": "cloud.fill"
        case "Partly Cloudy": isNight ? "cloud.moon.fill" : "cloud.sun.fill"
        default: isNight ? "moon.stars.fill" : "sun.max.fill"
        }
    }
}

// MARK: - Fetching

extension FlightInsights {
    /// Departures and arrivals for one local day at the airport (two 12-hour calls).
    func board(_ airport: AirportInfo, day: Date) async throws -> AirportDay? {
        let tz = airport.timeZone
        let dayKey = Self.localDay(day, tz)
        let today = Self.localDay(.now, tz)
        let ttl: TimeInterval = dayKey == today ? 4 * 60 : (dayKey < today ? 6 * 3600 : 20 * 60)
        let codePath = airport.iata.isEmpty
            ? "/flights/airports/icao/\(Self.path(airport.icao ?? ""))"
            : "/flights/airports/iata/\(Self.path(airport.iata))"
        return try await cached("board.\(airport.code).\(dayKey)", ttl: ttl) {
            var day = AirportDay(departures: [], arrivals: [], fetchedAt: .now)
            for (i, (from, to)) in [("00:00", "11:59"), ("12:00", "23:59")].enumerated() {
                if i > 0 { try? await Task.sleep(for: .milliseconds(1100)) }   // RapidAPI allows ~1 call a second
                guard let data = try await self.aero("\(codePath)/\(dayKey)T\(from)/\(dayKey)T\(to)", query: [
                    ("withLeg", "false"), ("direction", "Both"), ("withCancelled", "true"),
                    ("withCodeshared", "false"), ("withCargo", "false"), ("withPrivate", "false"),
                    ("withLocation", "false"),
                ]) else { continue }
                let half = try Self.decodeBoard(data)
                day.departures += half.departures
                day.arrivals += half.arrivals
            }
            day.departures = Self.unique(day.departures)
            day.arrivals = Self.unique(day.arrivals)
            return day
        }
    }

    /// Latest METAR for the station; free, so it is only cached for a few minutes.
    func metar(icao: String) async throws -> Metar? {
        try await cached("metar.\(icao)", ttl: 8 * 60) {
            var u = URLComponents(string: "https://aviationweather.gov/api/data/metar")!
            u.queryItems = [.init(name: "ids", value: icao), .init(name: "format", value: "json")]
            let (data, response) = try await URLSession.shared.data(from: u.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try Self.decodeMetar(data)
        }
    }

    static func decodeBoard(_ data: Data) throws -> AirportDay {
        let dto = try JSONDecoder().decode(FIDSDTO.self, from: data)
        return AirportDay(departures: (dto.departures ?? []).compactMap { $0.board(isDeparture: true) },
                          arrivals: (dto.arrivals ?? []).compactMap { $0.board(isDeparture: false) },
                          fetchedAt: .now)
    }

    static func decodeMetar(_ data: Data) throws -> Metar? {
        try JSONDecoder().decode([MetarDTO].self, from: data).first?.metar
    }

    private static func unique(_ flights: [BoardFlight]) -> [BoardFlight] {
        var seen = Set<String>()
        return flights.filter { seen.insert($0.id).inserted }.sorted { $0.scheduled < $1.scheduled }
    }

    struct FIDSDTO: Decodable {
        typealias Movement = AeroDataBoxProvider.DTO.Movement

        struct Item: Decodable {
            var movement: Movement?
            var departure: Movement?
            var arrival: Movement?
            var number: String?
            var status: String?
            var codeshareStatus: String?
            var isCargo: Bool?
            var airline: AeroDataBoxProvider.DTO.Airline?

            func board(isDeparture: Bool) -> BoardFlight? {
                // Without legs, `movement` holds this airport's times and the far airport.
                let here = movement ?? (isDeparture ? departure : arrival)
                let far = movement ?? (isDeparture ? arrival : departure)
                guard let number, let here, let scheduled = here.scheduledTime?.date,
                      let farEnd = far?.endpoint() else { return nil }
                if isCargo == true || codeshareStatus?.lowercased() == "iscodeshared" { return nil }
                var other = farEnd.airport
                if let known = Directory.airports.first(where: { !other.iata.isEmpty && $0.iata == other.iata }) {
                    other.city = other.city ?? known.city
                    other.countryCode = other.countryCode ?? known.countryCode
                    other.latitude = other.latitude ?? known.latitude
                    other.longitude = other.longitude ?? known.longitude
                }
                return BoardFlight(number: FlightNumber.display(number),
                                   airline: AirlineInfo(name: airline?.name ?? "", iata: airline?.iata, icao: airline?.icao),
                                   isDeparture: isDeparture, other: other,
                                   scheduled: scheduled, revised: here.revisedTime?.date, runway: here.runwayTime?.date,
                                   terminal: here.terminal.nilIfBlank, gate: here.gate.nilIfBlank,
                                   status: FlightStatus(providerString: status))
            }
        }
        var departures: [Item]?
        var arrivals: [Item]?
    }

    struct MetarDTO: Decodable {
        struct Cloud: Decodable { var cover: String?; var base: Int? }
        var icaoId: String?
        var obsTime: Double?
        var rawOb: String?
        var temp: Double?
        var wdir: Flexible?
        var wspd: Double?
        var wgst: Double?
        var visib: Flexible?
        var wxString: String?
        var cover: String?
        var clouds: [Cloud]?
        var fltCat: String?

        /// Numbers that sometimes come as text ("VRB", "10+").
        enum Flexible: Decodable {
            case number(Double), text(String)
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let d = try? c.decode(Double.self) { self = .number(d) } else { self = .text(try c.decode(String.self)) }
            }
            var value: Double? {
                switch self {
                case .number(let d): d
                case .text(let s): Double(s.trimmingCharacters(in: CharacterSet(charactersIn: "+ ")))
                }
            }
            var hasPlus: Bool { if case .text(let s) = self { s.hasSuffix("+") } else { false } }
        }

        var metar: Metar? {
            guard let icaoId else { return nil }
            let layers = clouds ?? []
            let ceiling = layers.filter { ["BKN", "OVC", "OVX"].contains($0.cover?.uppercased() ?? "") }.compactMap(\.base).min()
            return Metar(station: icaoId,
                         observed: obsTime.map { Date(timeIntervalSince1970: $0) } ?? .now,
                         raw: rawOb ?? "",
                         temperatureC: temp,
                         windDirection: wdir?.value.map { Int($0) },
                         windKnots: wspd, gustKnots: wgst ?? wspd,
                         visibilityMiles: visib?.value, visibilityPlus: visib?.hasPlus ?? false,
                         cavok: cover?.uppercased() == "CAVOK" || (rawOb ?? "").contains("CAVOK"),
                         ceilingFeet: ceiling,
                         lowestCover: layers.first?.cover ?? cover,
                         weather: wxString, category: fltCat)
        }
    }
}

// MARK: - Numbers

enum AirportStats {
    struct Performance: Hashable {
        var onTime = 0, delayed = 0, canceled = 0
        var total: Int { onTime + delayed + canceled }
        func share(_ n: Int) -> Double { total == 0 ? 0 : Double(n) / Double(total) }
        func percent(_ n: Int) -> String { "\(Int((share(n) * 100).rounded()))%" }
        var disruptedShare: Double { share(delayed + canceled) }
    }

    static func performance(_ flights: [BoardFlight]) -> Performance {
        var p = Performance()
        for f in flights {
            switch f.band {
            case .onTime: p.onTime += 1
            case .late15, .late45, .diverted: p.delayed += 1
            case .canceled: p.canceled += 1
            }
        }
        return p
    }

    /// Flights due in the last two hours: the airport's "right now".
    static func recent(_ flights: [BoardFlight], now: Date) -> [BoardFlight] {
        flights.filter { $0.scheduled <= now && $0.scheduled > now.addingTimeInterval(-2 * 3600) }
    }

    struct TrendBar: Identifiable, Hashable {
        var start: Date
        var minutes: Double
        var isFuture: Bool
        var id: Date { start }
    }

    /// Average delay per 10 minutes, two hours either side of now.
    static func trend(_ flights: [BoardFlight], now: Date) -> [TrendBar] {
        let step: TimeInterval = 600
        let origin = (now.timeIntervalSince1970 / step).rounded(.down) * step
        return (-12..<12).compactMap { i -> TrendBar? in
            let start = Date(timeIntervalSince1970: origin + Double(i) * step)
            let inBucket = flights.filter { $0.status != .canceled && $0.scheduled >= start && $0.scheduled < start.addingTimeInterval(step) }
            guard !inBucket.isEmpty else { return nil }
            let avg = Double(inBucket.map { max(0, $0.delayMinutes) }.reduce(0, +)) / Double(inBucket.count)
            return TrendBar(start: start, minutes: avg, isFuture: start > now)
        }
    }

    struct HourBar: Identifiable, Hashable {
        var hour: Date
        var band: BoardFlight.Band
        var count: Int
        var id: String { "\(hour.timeIntervalSince1970)-\(band.rawValue)" }
    }

    static func hourly(_ flights: [BoardFlight], tz: TimeZone) -> [HourBar] {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        var counts: [Date: [BoardFlight.Band: Int]] = [:]
        for f in flights {
            guard let hour = cal.dateInterval(of: .hour, for: f.scheduled)?.start else { continue }
            counts[hour, default: [:]][f.band, default: 0] += 1
        }
        return counts.flatMap { hour, bands in bands.map { HourBar(hour: hour, band: $0.key, count: $0.value) } }
            .sorted { ($0.hour, $0.band.rawValue) < ($1.hour, $1.band.rawValue) }
    }

    struct Disruption: Identifiable, Hashable {
        var key: String
        var title: String
        var subtitle: String
        var delayed: Int
        var canceled: Int
        var total: Int { delayed + canceled }
        var id: String { key }
    }

    static func disruptedRoutes(_ flights: [BoardFlight]) -> [Disruption] {
        group(flights, key: { $0.other.code }) { code, fs in
            Disruption(key: code, title: code, subtitle: fs[0].other.displayCity, delayed: 0, canceled: 0)
        }
    }

    static func disruptedAirlines(_ flights: [BoardFlight]) -> [Disruption] {
        group(flights, key: { $0.airlineCode }) { code, fs in
            Disruption(key: code, title: code, subtitle: fs[0].airline.name, delayed: 0, canceled: 0)
        }
    }

    private static func group(_ flights: [BoardFlight], key: (BoardFlight) -> String,
                              make: (String, [BoardFlight]) -> Disruption) -> [Disruption] {
        Dictionary(grouping: flights, by: key).compactMap { k, fs in
            var d = make(k, fs)
            d.delayed = fs.filter { [.late15, .late45, .diverted].contains($0.band) }.count
            d.canceled = fs.filter { $0.band == .canceled }.count
            return d.total > 0 ? d : nil
        }
        .sorted { ($0.total, $0.canceled, $1.key) > ($1.total, $1.canceled, $0.key) }
    }

    struct Count: Identifiable, Hashable {
        var key: String
        var name: String
        var count: Int
        var id: String { key }
    }

    static func airlines(_ flights: [BoardFlight]) -> [Count] {
        Dictionary(grouping: flights, by: \.airlineCode)
            .map { Count(key: $0.key, name: $0.value[0].airline.name, count: $0.value.count) }
            .sorted { ($0.count, $1.key) > ($1.count, $0.key) }
    }

    static func routes(_ flights: [BoardFlight]) -> [Count] {
        Dictionary(grouping: flights, by: { $0.other.code })
            .map { Count(key: $0.key, name: $0.value[0].other.name, count: $0.value.count) }
            .sorted { ($0.count, $1.key) > ($1.count, $0.key) }
    }

    /// Countries reached; when the provider gives no country, the ICAO
    /// prefix (LE, LF, K…) stands in, which is close to one per country.
    static func countries(_ flights: [BoardFlight]) -> Int {
        Set(flights.compactMap { f -> String? in
            if let cc = f.other.countryCode { return cc.uppercased() }
            guard let icao = f.other.icao, icao.count == 4 else { return nil }
            return icao.hasPrefix("K") ? "US" : String(icao.prefix(2))
        }).count
    }

    enum Level: Int { case normal, minor, major }

    /// "Normal Operations" and friends, from the last two hours and the METAR.
    static func operations(departures: Performance, arrivals: Performance, metar: Metar?) -> Level {
        let worst = max(departures.disruptedShare, arrivals.disruptedShare)
        let cancels = max(departures.share(departures.canceled), arrivals.share(arrivals.canceled))
        var level: Level = worst >= 0.45 || cancels >= 0.1 ? .major : worst >= 0.25 ? .minor : .normal
        if let rules = metar?.rules {
            if rules == .lifr { level = .major } else if rules == .ifr, level == .normal { level = .minor }
        }
        return level
    }
}
