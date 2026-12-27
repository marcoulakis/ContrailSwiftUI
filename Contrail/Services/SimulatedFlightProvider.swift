//
//  SimulatedFlightProvider.swift
//  Contrail
//
//  Offline provider that invents a plausible, deterministic flight for any
//  flight number. Status, gates, delays and position all evolve with the
//  clock, so the app can be developed and demoed without an API key.
//

import Foundation

struct SimulatedFlightProvider: FlightDataProvider {
    var now: () -> Date = { .now }
    var displayName: String { "Simulator" }

    func flights(number: String, on date: Date) async throws -> [FlightSnapshot] {
        guard FlightNumber.isPlausible(number) else { throw ProviderError.invalidFlightNumber }
        return [snapshot(number: number, date: date)]
    }

    func snapshot(number raw: String, date: Date) -> FlightSnapshot {
        let number = FlightNumber.normalize(raw)
        var rng = SeededGenerator(seed: Self.stableHash(number))
        let airports = Self.airports
        let depIndex = Int.random(in: 0..<airports.count, using: &rng)
        var arrIndex = Int.random(in: 0..<(airports.count - 1), using: &rng)
        if arrIndex >= depIndex { arrIndex += 1 }
        let dep = airports[depIndex], arr = airports[arrIndex]

        let distance = GeoMath.distanceKm(dep.coordinate!, arr.coordinate!)
        // ~ 780 km/h cruise plus 30 min taxi/climb overhead, rounded to 5 min.
        let blockMinutes = (Int((distance / 780 * 60 + 30) / 5) * 5)

        // Scheduled local departure hour/minute is fixed per flight number.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = dep.timeZone
        let picked = Calendar.current.dateComponents([.year, .month, .day], from: date)
        var comps = DateComponents(year: picked.year, month: picked.month, day: picked.day,
                                   hour: Int.random(in: 6...21, using: &rng),
                                   minute: [0, 10, 15, 20, 30, 40, 45, 50][Int.random(in: 0..<8, using: &rng)])
        // Flights picked for "today" are anchored near now so there's something live to watch.
        if Calendar.current.isDateInToday(date) {
            let offset = Double(Int.random(in: -blockMinutes...90, using: &rng)) * 60
            let anchor = now().addingTimeInterval(offset)
            comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: anchor)
            comps.minute = (comps.minute ?? 0) / 5 * 5
        }
        let scheduledDep = cal.date(from: comps) ?? date
        let scheduledArr = scheduledDep.addingTimeInterval(Double(blockMinutes) * 60)

        let roll = Double.random(in: 0..<1, using: &rng)
        let delay: TimeInterval = roll < 0.6 ? 0 : roll < 0.85 ? Double(Int.random(in: 10...45, using: &rng)) * 60 : Double(Int.random(in: 60...150, using: &rng)) * 60
        let canceled = roll > 0.985

        let actualDep = scheduledDep.addingTimeInterval(delay)
        let takeoff = actualDep.addingTimeInterval(14 * 60)
        let enRouteMinutes = Double(blockMinutes - 22)
        let landing = takeoff.addingTimeInterval(enRouteMinutes * 60 * Double.random(in: 0.93...1.02, using: &rng))
        let actualArr = landing.addingTimeInterval(8 * 60)

        let t = now()
        let status: FlightStatus
        if canceled { status = .canceled }
        else if t >= actualArr { status = .arrived }
        else if t >= landing.addingTimeInterval(-20 * 60) && t >= takeoff { status = .approaching }
        else if t >= takeoff { status = .enRoute }
        else if t >= actualDep { status = .departed }
        else if t >= actualDep.addingTimeInterval(-10 * 60) { status = .gateClosed }
        else if t >= actualDep.addingTimeInterval(-45 * 60) { status = .boarding }
        else if delay > 0 && t >= scheduledDep.addingTimeInterval(-6 * 3600) { status = .delayed }
        else if t >= scheduledDep.addingTimeInterval(-24 * 3600) { status = .expected }
        else { status = .scheduled }

        let gatesKnown = t >= scheduledDep.addingTimeInterval(-12 * 3600)
        let terminals = ["1", "2", "3", "A", "B", "C", "D", "E", "N", "S"]
        func gate() -> String {
            "\(["A", "B", "C", "D", "E", "F"][Int.random(in: 0..<6, using: &rng)])\(Int.random(in: 1...48, using: &rng))"
        }
        let depTerminal = terminals[Int.random(in: 0..<terminals.count, using: &rng)]
        let arrTerminal = terminals[Int.random(in: 0..<terminals.count, using: &rng)]
        let depGate = gate(), arrGate = gate()
        let belt = String(Int.random(in: 1...14, using: &rng))
        let aircraft = Self.aircraft(forDistance: distance, rng: &rng)
        let reg = "N" + String(Int.random(in: 100...999, using: &rng)) + ["DN", "UA", "AA", "NK", "WN"][Int.random(in: 0..<5, using: &rng)]

        var position: LivePosition?
        if [.enRoute, .approaching].contains(status) {
            let f = min(1, max(0, t.timeIntervalSince(takeoff) / landing.timeIntervalSince(takeoff)))
            let p = GeoMath.interpolate(dep.coordinate!, arr.coordinate!, fraction: f)
            let ahead = GeoMath.interpolate(dep.coordinate!, arr.coordinate!, fraction: min(1, f + 0.01))
            let altitude = f < 0.1 ? 36_000 * f / 0.1 : f > 0.85 ? 36_000 * (1 - f) / 0.15 : 36_000
            position = LivePosition(latitude: p.latitude, longitude: p.longitude,
                                    altitudeFeet: altitude.rounded(), groundSpeedKnots: f > 0.85 ? 280 : 455,
                                    headingDegrees: GeoMath.bearing(p, ahead), reportedAt: t)
        }

        let past = { (d: Date) in t >= d ? d : nil }
        return FlightSnapshot(
            number: FlightNumber.display(number),
            callSign: nil,
            airline: Self.airline(for: number),
            status: status,
            departure: FlightEndpoint(
                airport: dep,
                scheduled: scheduledDep,
                revised: canceled ? nil : (delay > 0 && t >= scheduledDep.addingTimeInterval(-6 * 3600) ? actualDep : (t >= actualDep ? actualDep : nil)),
                predicted: nil,
                runway: canceled ? nil : (past(takeoff) ?? (t >= actualDep ? takeoff : nil)),
                terminal: depTerminal,
                gate: gatesKnown ? depGate : nil
            ),
            arrival: FlightEndpoint(
                airport: arr,
                scheduled: scheduledArr,
                revised: canceled ? nil : (t >= scheduledDep.addingTimeInterval(-6 * 3600) ? actualArr : nil),
                predicted: nil,
                runway: canceled ? nil : (t >= takeoff ? landing : nil),
                terminal: arrTerminal,
                gate: t >= takeoff ? arrGate : nil,
                baggageBelt: t >= landing.addingTimeInterval(-30 * 60) ? belt : nil
            ),
            aircraftModel: aircraft,
            registration: reg,
            distanceKm: distance,
            position: position,
            lastUpdated: t,
            fetchedAt: t
        )
    }

    // MARK: Reference data

    static func airline(for number: String) -> AirlineInfo {
        let prefix = String(FlightNumber.display(number).split(separator: " ").first ?? "")
        let known: [String: String] = [
            "AA": "American Airlines", "DL": "Delta Air Lines", "UA": "United Airlines", "WN": "Southwest Airlines",
            "B6": "JetBlue", "AS": "Alaska Airlines", "BA": "British Airways", "AF": "Air France", "LH": "Lufthansa",
            "KL": "KLM", "LA": "LATAM", "G3": "GOL", "AD": "Azul", "EK": "Emirates", "QR": "Qatar Airways",
            "NH": "ANA", "JL": "Japan Airlines", "AC": "Air Canada", "IB": "Iberia", "TP": "TAP Air Portugal",
        ]
        return AirlineInfo(name: known[prefix] ?? "\(prefix) Airlines", iata: prefix, icao: nil)
    }

    static func aircraft(forDistance km: Double, rng: inout SeededGenerator) -> String {
        let pool = km < 1200 ? ["Embraer E175", "Airbus A220-300", "Boeing 737-800", "Airbus A320neo"]
            : km < 5500 ? ["Boeing 737 MAX 8", "Airbus A321neo", "Boeing 757-200", "Airbus A320"]
            : ["Boeing 787-9", "Airbus A350-900", "Boeing 777-300ER", "Airbus A330-300"]
        return pool[Int.random(in: 0..<pool.count, using: &rng)]
    }

    static let airports: [AirportInfo] = [
        a("ATL", "KATL", "Hartsfield–Jackson Atlanta Intl", "Atlanta", "US", 33.6407, -84.4277, "America/New_York"),
        a("ORD", "KORD", "Chicago O'Hare Intl", "Chicago", "US", 41.9786, -87.9048, "America/Chicago"),
        a("JFK", "KJFK", "John F. Kennedy Intl", "New York", "US", 40.6413, -73.7781, "America/New_York"),
        a("LAX", "KLAX", "Los Angeles Intl", "Los Angeles", "US", 33.9416, -118.4085, "America/Los_Angeles"),
        a("SFO", "KSFO", "San Francisco Intl", "San Francisco", "US", 37.6213, -122.3790, "America/Los_Angeles"),
        a("SEA", "KSEA", "Seattle–Tacoma Intl", "Seattle", "US", 47.4502, -122.3088, "America/Los_Angeles"),
        a("DEN", "KDEN", "Denver Intl", "Denver", "US", 39.8561, -104.6737, "America/Denver"),
        a("DFW", "KDFW", "Dallas/Fort Worth Intl", "Dallas", "US", 32.8998, -97.0403, "America/Chicago"),
        a("MIA", "KMIA", "Miami Intl", "Miami", "US", 25.7959, -80.2870, "America/New_York"),
        a("BOS", "KBOS", "Boston Logan Intl", "Boston", "US", 42.3656, -71.0096, "America/New_York"),
        a("YYZ", "CYYZ", "Toronto Pearson Intl", "Toronto", "CA", 43.6777, -79.6248, "America/Toronto"),
        a("MEX", "MMMX", "Mexico City Intl", "Mexico City", "MX", 19.4361, -99.0719, "America/Mexico_City"),
        a("GRU", "SBGR", "São Paulo/Guarulhos Intl", "São Paulo", "BR", -23.4356, -46.4731, "America/Sao_Paulo"),
        a("GIG", "SBGL", "Rio de Janeiro/Galeão Intl", "Rio de Janeiro", "BR", -22.8090, -43.2506, "America/Sao_Paulo"),
        a("EZE", "SAEZ", "Ministro Pistarini Intl", "Buenos Aires", "AR", -34.8222, -58.5358, "America/Argentina/Buenos_Aires"),
        a("LHR", "EGLL", "London Heathrow", "London", "GB", 51.4700, -0.4543, "Europe/London"),
        a("CDG", "LFPG", "Paris Charles de Gaulle", "Paris", "FR", 49.0097, 2.5479, "Europe/Paris"),
        a("AMS", "EHAM", "Amsterdam Schiphol", "Amsterdam", "NL", 52.3105, 4.7683, "Europe/Amsterdam"),
        a("FRA", "EDDF", "Frankfurt am Main", "Frankfurt", "DE", 50.0379, 8.5622, "Europe/Berlin"),
        a("MAD", "LEMD", "Adolfo Suárez Madrid–Barajas", "Madrid", "ES", 40.4983, -3.5676, "Europe/Madrid"),
        a("LIS", "LPPT", "Humberto Delgado", "Lisbon", "PT", 38.7742, -9.1342, "Europe/Lisbon"),
        a("DXB", "OMDB", "Dubai Intl", "Dubai", "AE", 25.2532, 55.3657, "Asia/Dubai"),
        a("HND", "RJTT", "Tokyo Haneda", "Tokyo", "JP", 35.5494, 139.7798, "Asia/Tokyo"),
        a("SIN", "WSSS", "Singapore Changi", "Singapore", "SG", 1.3644, 103.9915, "Asia/Singapore"),
        a("SYD", "YSSY", "Sydney Kingsford Smith", "Sydney", "AU", -33.9399, 151.1753, "Australia/Sydney"),
    ]

    private static func a(_ iata: String, _ icao: String, _ name: String, _ city: String, _ cc: String,
                          _ lat: Double, _ lon: Double, _ tz: String) -> AirportInfo {
        AirportInfo(iata: iata, icao: icao, name: name, city: city, countryCode: cc,
                    latitude: lat, longitude: lon, timeZoneID: tz)
    }

    /// FNV-1a; Swift's `hashValue` is randomized per launch, this isn't.
    static func stableHash(_ s: String) -> UInt64 {
        s.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    }
}

/// SplitMix64 – tiny deterministic RNG.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
