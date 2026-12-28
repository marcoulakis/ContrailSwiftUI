//
//  PassportStats.swift
//  Contrail
//
//  Everything the Passport, Delay Report and Aircraft Stats screens show,
//  computed from past flights.
//

import Foundation

struct PassportStats {
    struct Item: Identifiable, Equatable {
        var id: String { key }
        var key: String
        var label: String
        var count: Int
        /// Distance, minutes or seconds, depending on the list.
        var value: Double = 0
        /// Second count, e.g. late flights out of `count`.
        var part: Int = 0
    }

    struct Delay: Identifiable {
        var id: String { flight.id }
        var flight: FlightSnapshot
        var minutes: Int
    }

    enum Bucket: Int, CaseIterable, Identifiable {
        case early, onTime, late15, late30, late45, canceled, notBoarded, diverted
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .early: "Early"
            case .onTime: "On Time"
            case .late15: "15m Late"
            case .late30: "30m Late"
            case .late45: "45m+ Late"
            case .canceled: "Canceled"
            case .notBoarded: "Not Boarded"
            case .diverted: "Diverted"
            }
        }
    }

    /// Flown legs (not canceled), oldest first.
    private(set) var flights: [FlightSnapshot] = []
    var flightCount: Int { flights.count }
    private(set) var canceledCount = 0
    private(set) var notBoardedCount = 0

    // Flights
    private(set) var domestic = 0
    private(set) var international = 0
    private(set) var longHaul = 0
    /// January first.
    private(set) var perMonth = Array(repeating: 0, count: 12)
    /// Sunday first.
    private(set) var perWeekday = Array(repeating: 0, count: 7)

    // Distance
    private(set) var distanceKm: Double = 0
    var averageKm: Double { flightCount == 0 ? 0 : distanceKm / Double(flightCount) }
    var timesAroundEarth: Double { distanceKm / 40_075 }
    var timesToMoon: Double { distanceKm / 384_400 }
    /// Around the Sun's surface, at its equator.
    var timesAroundSun: Double { distanceKm / 4_370_005 }
    private(set) var byDistance: [FlightSnapshot] = []

    // Time
    private(set) var flightSeconds: TimeInterval = 0
    private(set) var timedFlights = 0
    private(set) var inAirSeconds: TimeInterval = 0
    private(set) var taxiSeconds: TimeInterval = 0
    private(set) var runwayTimedFlights = 0
    var averageSeconds: TimeInterval { timedFlights == 0 ? 0 : flightSeconds / Double(timedFlights) }
    private(set) var byDuration: [FlightSnapshot] = []

    // Places
    private(set) var airports: [Item] = []
    private(set) var airlines: [Item] = []
    private(set) var routes: [Item] = []
    private(set) var countries: [Item] = []
    private(set) var regions: [(region: Region, visited: Int, share: Double)] = []
    /// Where most trips start, for the passport's "issued at".
    var home: String? { airports.first?.key }

    // Delays
    private(set) var arrivals = 0
    private(set) var delays: [Delay] = []
    var delayedCount: Int { delays.count }
    var delayedShare: Double { arrivals == 0 ? 0 : Double(delayedCount) / Double(arrivals) }
    var minutesLost: Int { delays.reduce(0) { $0 + $1.minutes } }
    var averageDelay: Int { delayedCount == 0 ? 0 : minutesLost / delayedCount }
    var worstDelay: Delay? { delays.first }
    /// Signed sum of arrival delays: negative means early overall.
    private(set) var cumulativeArrival = 0
    private(set) var buckets: [Bucket: Int] = [:]
    var bucketTotal: Int { buckets.values.reduce(0, +) }
    /// Minutes late per airline, most first.
    private(set) var airlineLateMinutes: [Item] = []
    /// Late arrivals (`part`) out of arrivals (`count`) per airline.
    private(set) var airlineLate: [Item] = []
    /// Late departures (`part`) out of departures (`count`) per airport.
    private(set) var airportLate: [Item] = []
    var lateArrivalShare: Double {
        let total = airlineLate.reduce(0) { $0 + $1.count }
        return total == 0 ? 0 : Double(airlineLate.reduce(0) { $0 + $1.part }) / Double(total)
    }
    var lateDepartureShare: Double {
        let total = airportLate.reduce(0) { $0 + $1.count }
        return total == 0 ? 0 : Double(airportLate.reduce(0) { $0 + $1.part }) / Double(total)
    }

    // Aircraft
    /// Per type: flights (`count`) and seconds flown (`value`); `label` is the
    /// most flown airline on it.
    private(set) var aircraft: [Item] = []
    private(set) var registrations: [String] = []
    private(set) var aircraftTotal = 0
    private(set) var topMaker: (name: String, share: Double)?

    static let longHaulKm: Double = 4_000
    /// A connection shorter than this is one visit to the airport, not two.
    static let connection: TimeInterval = 8 * 3600

    /// Flights the user boarded count; not-boarded ones only in their bucket.
    init(flights: [TrackedFlight]) {
        self.init(snapshots: flights.filter { !$0.notBoarded }.map(\.snapshot),
                  notBoarded: flights.filter(\.notBoarded).count)
    }

    init(snapshots: [FlightSnapshot], notBoarded: Int = 0) {
        notBoardedCount = notBoarded
        let sorted = snapshots.sorted { ($0.departure.scheduled ?? $0.serviceDate ?? .distantPast) < ($1.departure.scheduled ?? $1.serviceDate ?? .distantPast) }
        canceledCount = sorted.filter { $0.status == .canceled }.count
        flights = sorted.filter { $0.status != .canceled }

        var visits: [String: (String, Int)] = [:]
        var airlineMap: [String: Item] = [:]
        var routeMap: [String: Item] = [:]
        var countryFlights: [String: Int] = [:]
        var lateByAirline: [String: Item] = [:]
        var lateByAirport: [String: Item] = [:]
        var minutesByAirline: [String: Item] = [:]
        var types: [String: (count: Int, seconds: Double, airlines: [String: Int])] = [:]
        var makers: [String: Int] = [:]
        var regs: Set<String> = []
        var unregistered = 0
        var previous: FlightSnapshot?

        for s in flights {
            let dep = s.departure.airport, arr = s.arrival.airport
            let km = s.resolvedDistanceKm ?? 0
            distanceKm += km
            if km >= Self.longHaulKm { longHaul += 1 }
            if let a = dep.countryCode, let b = arr.countryCode { if a == b { domestic += 1 } else { international += 1 } }

            if let date = s.departure.scheduled ?? s.serviceDate {
                var cal = Calendar(identifier: .gregorian)
                cal.timeZone = dep.timeZone
                perMonth[cal.component(.month, from: date) - 1] += 1
                perWeekday[cal.component(.weekday, from: date) - 1] += 1
            }

            if let d = s.blockDuration {
                flightSeconds += d
                timedFlights += 1
                if let off = s.departure.runway, let on = s.arrival.runway, on > off {
                    let air = on.timeIntervalSince(off)
                    inAirSeconds += air
                    taxiSeconds += max(0, d - air)
                    runwayTimedFlights += 1
                }
            }

            // Airports: a short connection is one visit.
            let connecting = previous.map { p in
                p.arrival.airport.code == dep.code
                    && (s.departure.best ?? .distantFuture).timeIntervalSince(p.arrival.best ?? .distantPast) < Self.connection
            } ?? false
            if !connecting, !dep.code.isEmpty { visits[dep.code, default: (dep.displayCity, 0)].1 += 1 }
            if !arr.code.isEmpty { visits[arr.code, default: (arr.displayCity, 0)].1 += 1 }
            previous = s

            for cc in Set([dep.countryCode, arr.countryCode].compactMap { $0?.uppercased() }) { countryFlights[cc, default: 0] += 1 }

            // Airlines by brand, so LATAM Brasil (JJ) and LATAM (LA) are one.
            let brand = s.airline.iata.flatMap(Directory.airline(iata:))
            let airlineKey = brand?.iata ?? s.airline.iata ?? s.airline.name
            let airlineName = brand?.name ?? (s.airline.name.isEmpty ? airlineKey : s.airline.name)
            if !airlineKey.isEmpty {
                airlineMap[airlineKey, default: Item(key: airlineKey, label: airlineName, count: 0)].count += 1
                airlineMap[airlineKey]?.value += km
            }

            let route = "\(dep.code)-\(arr.code)"
            routeMap[route, default: Item(key: route, label: route, count: 0)].count += 1
            routeMap[route]?.value += km

            // Delays: arrival against schedule.
            if s.status == .diverted {
                buckets[.diverted, default: 0] += 1
            } else if let m = s.arrival.actualDelayMinutes {
                arrivals += 1
                cumulativeArrival += m
                let bucket: Bucket = m < 0 ? .early : m < 15 ? .onTime : m < 30 ? .late15 : m < 45 ? .late30 : .late45
                buckets[bucket, default: 0] += 1
                if m > 0 { delays.append(Delay(flight: s, minutes: m)) }
                if !airlineKey.isEmpty {
                    lateByAirline[airlineKey, default: Item(key: airlineKey, label: airlineName, count: 0)].count += 1
                    if m > 0 {
                        lateByAirline[airlineKey]?.part += 1
                        minutesByAirline[airlineKey, default: Item(key: airlineKey, label: airlineName, count: 0)].count += m
                    }
                }
            }
            if let m = s.departure.actualDelayMinutes, !dep.code.isEmpty {
                lateByAirport[dep.code, default: Item(key: dep.code, label: dep.countryCode ?? "", count: 0)].count += 1
                if m > 0 { lateByAirport[dep.code]?.part += 1 }
            }

            // Aircraft.
            if let model = s.aircraftModel, !model.isEmpty {
                types[model, default: (0, 0, [:])].count += 1
                types[model]?.seconds += s.blockDuration ?? 0
                if !airlineKey.isEmpty { types[model]?.airlines[airlineKey, default: 0] += 1 }
                if let maker = AircraftModels.maker(model) { makers[maker, default: 0] += 1 }
                if let reg = s.registration, !reg.isEmpty { regs.insert(reg) } else { unregistered += 1 }
            }
        }
        if canceledCount > 0 { buckets[.canceled] = canceledCount }
        if notBoardedCount > 0 { buckets[.notBoarded] = notBoardedCount }

        func rank(_ items: [Item]) -> [Item] {
            items.sorted { $0.count != $1.count ? $0.count > $1.count : $0.key < $1.key }
        }
        airports = rank(visits.map { Item(key: $0.key, label: $0.value.0, count: $0.value.1) })
        airlines = rank(Array(airlineMap.values))
        routes = rank(Array(routeMap.values))
        countries = rank(countryFlights.map { Item(key: $0.key, label: Regions.name($0.key), count: $0.value) })
        regions = Region.allCases.map { r in
            let visited = countries.filter { Regions.region($0.key) == r }.count
            return (r, visited, Double(visited) / Double(max(1, Regions.count(r))))
        }

        delays.sort { $0.minutes > $1.minutes }
        airlineLateMinutes = rank(Array(minutesByAirline.values))
        airlineLate = lateByAirline.values.sorted {
            let a = Double($0.part) / Double($0.count), b = Double($1.part) / Double($1.count)
            return a != b ? a > b : $0.count > $1.count
        }
        airportLate = lateByAirport.values.sorted {
            let a = Double($0.part) / Double($0.count), b = Double($1.part) / Double($1.count)
            return a != b ? a > b : $0.key < $1.key
        }

        byDistance = flights.filter { ($0.resolvedDistanceKm ?? 0) > 0 }.sorted { $0.resolvedDistanceKm! < $1.resolvedDistanceKm! }
        byDuration = flights.filter { $0.blockDuration != nil }.sorted { $0.blockDuration! < $1.blockDuration! }

        aircraft = types.map { model, t in
            Item(key: model, label: t.airlines.max { $0.value < $1.value }?.key ?? "", count: t.count, value: t.seconds)
        }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.value > $1.value }
        registrations = regs.sorted()
        aircraftTotal = regs.count + unregistered
        let typed = makers.values.reduce(0, +)
        if let top = makers.max(by: { $0.value < $1.value }), typed > 0 {
            topMaker = (top.key, Double(top.value) / Double(typed))
        }
    }
}

// MARK: - Regions

enum Region: String, CaseIterable, Identifiable {
    case europe = "Europe", northAmerica = "N. America", southAmerica = "S. America", africa = "Africa", asia = "Asia",
         centralAmerica = "C. America", caribbean = "Caribbean", middleEast = "Middle East", oceania = "Oceania"
    var id: String { rawValue }
}

enum Regions {
    private static let table: [Region: [String]] = [
        .europe: "AL AD AT BY BE BA BG HR CY CZ DK EE FI FR DE GR HU IS IE IT XK LV LI LT LU MT MD MC ME NL MK NO PL PT RO RU SM RS SK SI ES SE CH UA GB VA FO GI GG JE IM AX TR".split(separator: " ").map(String.init),
        .northAmerica: ["US", "CA", "MX", "GL", "BM", "PM"],
        .southAmerica: "AR BO BR CL CO EC GY PY PE SR UY VE GF FK".split(separator: " ").map(String.init),
        .centralAmerica: ["BZ", "CR", "SV", "GT", "HN", "NI", "PA"],
        .caribbean: "AG BS BB CU DM DO GD HT JM KN LC VC TT AW CW SX BQ KY TC VG VI PR AI MS GP MQ BL MF".split(separator: " ").map(String.init),
        .middleEast: "AE BH IL IQ IR JO KW LB OM PS QA SA SY YE".split(separator: " ").map(String.init),
        .asia: "AF AM AZ BD BT BN KH CN GE HK IN ID JP KZ KG LA MO MY MV MN MM NP KP PK PH SG KR LK TW TJ TH TL TM UZ VN".split(separator: " ").map(String.init),
        .africa: "DZ AO BJ BW BF BI CV CM CF TD KM CG CD CI DJ EG GQ ER SZ ET GA GM GH GN GW KE LS LR LY MG MW ML MR MU YT MA MZ NA NE NG RE RW SH ST SN SC SL SO ZA SS SD TZ TG TN UG EH ZM ZW".split(separator: " ").map(String.init),
        .oceania: "AU NZ FJ PG SB VU NC PF WS TO KI FM MH PW NR TV CK NU GU MP AS WF".split(separator: " ").map(String.init),
    ]
    private static let lookup: [String: Region] = Dictionary(uniqueKeysWithValues: table.flatMap { r, codes in codes.map { ($0, r) } })

    static func region(_ code: String) -> Region? { lookup[code.uppercased()] }
    static func count(_ r: Region) -> Int { table[r]?.count ?? 0 }
    static func name(_ code: String) -> String { Locale(identifier: "en_US").localizedString(forRegionCode: code) ?? code }
    static func flag(_ code: String) -> String {
        AirportInfo(iata: "", name: "", countryCode: code).flag
    }
}
