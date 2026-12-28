//
//  FlightModels.swift
//  Contrail
//
//  Provider-independent value types describing a flight. Every data provider
//  (AeroDataBox, the offline simulator, ...) maps its own payload into these.
//

import Foundation
import CoreLocation

struct AirportInfo: Codable, Hashable {
    var iata: String
    var icao: String?
    var name: String
    var city: String?
    var countryCode: String?
    var latitude: Double?
    var longitude: Double?
    var timeZoneID: String?

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var timeZone: TimeZone {
        timeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current
    }

    /// Short human name, e.g. "Chicago" (falls back to the airport name).
    var displayCity: String { city?.isEmpty == false ? city! : name }

    /// The code shown in the UI; some small fields have no IATA code.
    var code: String { iata.isEmpty ? (icao ?? "—") : iata }
}

struct AirlineInfo: Codable, Hashable {
    var name: String
    var iata: String?
    var icao: String?
}

/// One end of a flight (departure or arrival).
struct FlightEndpoint: Codable, Hashable {
    var airport: AirportInfo
    /// Scheduled gate time.
    var scheduled: Date?
    /// Revised gate time (estimated before it happens, actual after).
    var revised: Date?
    /// Provider prediction, used when the airline has not published a revision.
    var predicted: Date?
    /// Actual (or estimated) wheels-off / wheels-on time.
    var runway: Date?
    var terminal: String?
    var gate: String?
    var checkInDesk: String?
    var baggageBelt: String?

    /// Best available gate time: revised, then predicted, then scheduled.
    var best: Date? { revised ?? predicted ?? scheduled }

    /// Minutes late against an actual (or revised) time; nil when only the
    /// schedule is known, so a flight with no real times isn't "on time".
    var actualDelayMinutes: Int? {
        guard let scheduled, let actual = revised ?? runway else { return nil }
        return Int((actual.timeIntervalSince(scheduled) / 60).rounded())
    }

    /// Minutes late against schedule (negative when early). Nil without data.
    var delayMinutes: Int? {
        guard let scheduled, let best, best != scheduled else { return scheduled == nil ? nil : 0 }
        return Int((best.timeIntervalSince(scheduled) / 60).rounded())
    }

    var terminalAndGate: String? {
        let parts = [terminal.map { "Terminal \($0)" }, gate.map { "Gate \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }
}

struct LivePosition: Codable, Hashable {
    var latitude: Double
    var longitude: Double
    var altitudeFeet: Double?
    var groundSpeedKnots: Double?
    var headingDegrees: Double?
    var reportedAt: Date?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

enum FlightStatus: String, Codable, CaseIterable {
    case unknown, scheduled, expected, checkIn, boarding, gateClosed
    case departed, enRoute, approaching, delayed, arrived, diverted, canceled

    var label: String {
        switch self {
        case .unknown: "Unknown"
        case .scheduled: "Scheduled"
        case .expected: "Expected"
        case .checkIn: "Check-in"
        case .boarding: "Boarding"
        case .gateClosed: "Gate closed"
        case .departed: "Departed"
        case .enRoute: "En route"
        case .approaching: "Approaching"
        case .delayed: "Delayed"
        case .arrived: "Landed"
        case .diverted: "Diverted"
        case .canceled: "Canceled"
        }
    }

    var isAirborne: Bool { [.departed, .enRoute, .approaching].contains(self) }
    var isFinal: Bool { [.arrived, .canceled, .diverted].contains(self) }

    /// Maps the provider's free-form status string (AeroDataBox spellings).
    init(providerString raw: String?) {
        switch raw?.lowercased().replacingOccurrences(of: "_", with: "") {
        case "expected": self = .expected
        case "scheduled": self = .scheduled
        case "checkin": self = .checkIn
        case "boarding": self = .boarding
        case "gateclosed": self = .gateClosed
        case "departed": self = .departed
        case "enroute": self = .enRoute
        case "approaching": self = .approaching
        case "delayed": self = .delayed
        case "arrived": self = .arrived
        case "diverted": self = .diverted
        case "canceled", "cancelled", "canceleduncertain": self = .canceled
        default: self = .unknown
        }
    }
}

/// Everything a provider knows about one flight at one moment.
struct FlightSnapshot: Codable, Hashable, Identifiable {
    var number: String
    var callSign: String?
    var airline: AirlineInfo
    var status: FlightStatus
    var departure: FlightEndpoint
    var arrival: FlightEndpoint
    var aircraftModel: String?
    var registration: String?
    var distanceKm: Double?
    var position: LivePosition?
    var isCodeshare: Bool = false
    var lastUpdated: Date?
    var fetchedAt: Date = .now
    /// Calendar day of the flight when no times are known (e.g. imported without times).
    var serviceDate: Date?

    /// Stable identity: normalized number + departure airport + scheduled day (UTC).
    var id: String {
        let day = departure.scheduled.map { Self.keyFormatter.string(from: $0) }
            ?? serviceDate.map { String(Self.keyFormatter.string(from: $0).prefix(10)) + "T--" }
            ?? "nodate"
        return "\(FlightNumber.normalize(number))|\(departure.airport.code)|\(day)"
    }

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }()

    /// Great-circle distance, from the provider or computed from coordinates.
    var resolvedDistanceKm: Double? {
        if let distanceKm { return distanceKm }
        guard let a = departure.airport.coordinate, let b = arrival.airport.coordinate else { return nil }
        return GeoMath.distanceKm(a, b)
    }

    /// Gate-to-gate duration using the best known times.
    var blockDuration: TimeInterval? {
        guard let d = departure.best, let a = arrival.best, a > d else { return nil }
        return a.timeIntervalSince(d)
    }

    /// 0...1 progress of the flight, based on runway/gate times.
    func progress(at now: Date = .now) -> Double {
        if status == .arrived { return 1 }
        guard let start = departure.runway ?? departure.best,
              let end = arrival.runway ?? arrival.best, end > start else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }

    /// Live position when the provider gives one, otherwise an estimate along the great circle.
    func estimatedPosition(at now: Date = .now) -> (coordinate: CLLocationCoordinate2D, heading: Double)? {
        if let position {
            return (position.coordinate, position.headingDegrees ?? 0)
        }
        guard status.isAirborne || (status != .arrived && progress(at: now) > 0 && progress(at: now) < 1),
              let a = departure.airport.coordinate, let b = arrival.airport.coordinate else { return nil }
        let f = progress(at: now)
        let point = GeoMath.interpolate(a, b, fraction: f)
        let ahead = GeoMath.interpolate(a, b, fraction: min(1, f + 0.01))
        return (point, GeoMath.bearing(point, ahead))
    }
}

enum FlightNumber {
    /// "dl 2534" / "DL2534" / "dl-2534" → "DL2534"
    static func normalize(_ raw: String) -> String {
        raw.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    /// "DL2534" → "DL 2534" for display.
    static func display(_ raw: String) -> String {
        let n = normalize(raw)
        // Airline designators are 2 chars (letters/digits) or 3 letters.
        guard n.count > 2 else { return n }
        let chars = Array(n)
        let prefixLength = chars.count > 3 && chars[0...2].allSatisfy(\.isLetter) ? 3 : 2
        return String(chars[0..<prefixLength]) + " " + String(chars[prefixLength...])
    }

    static func isPlausible(_ raw: String) -> Bool {
        let n = normalize(raw)
        guard (3...8).contains(n.count), let last = n.last, last.isNumber || last.isLetter else { return false }
        return n.dropFirst(2).contains(where: \.isNumber)
    }
}

/// Where a flight is right now. Providers lag behind reality, so the clock
/// fills in: past the departure time the plane has left, and later it flies.
enum LivePhase: Equatable {
    case upcoming, boarding, departed, inAir, landing, arrived, canceled, diverted

    var isActive: Bool { [.boarding, .departed, .inAir, .landing].contains(self) }
    var isAirborne: Bool { self == .inAir || self == .landing }
}

extension FlightSnapshot {
    func livePhase(at now: Date = .now) -> LivePhase {
        switch status {
        case .canceled: return .canceled
        case .diverted: return .diverted
        case .arrived: return .arrived
        default: break
        }
        if arrival.runway.map({ $0 < now }) == true { return .arrived }
        let arr = arrival.best
        if let arr, arr.addingTimeInterval(10 * 60) < now { return .arrived }
        let depTime = departure.runway ?? departure.best
        let pastDeparture = depTime.map { now.timeIntervalSince($0) } ?? -1
        let flying = status.isAirborne || (departure.runway != nil && pastDeparture > 0) || pastDeparture > 20 * 60
        if flying {
            let toGo = arr.map { $0.timeIntervalSince(now) } ?? .infinity
            return status == .approaching || toGo < 20 * 60 ? .landing : .inAir
        }
        if pastDeparture > 2 * 60 { return .departed }
        if status == .boarding || status == .gateClosed { return .boarding }
        return .upcoming
    }
}
