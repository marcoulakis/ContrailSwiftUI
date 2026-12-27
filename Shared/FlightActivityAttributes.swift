//
//  FlightActivityAttributes.swift
//  Contrail (app + widget extension)
//
//  The data a flight's Live Activity shows. Static parts live in the
//  attributes; everything that changes lives in ContentState.
//

import Foundation
import ActivityKit

struct FlightActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable {
            case beforeDeparture, boarding, taxiing, inAir, landed, canceled, diverted
        }

        var phase: Phase
        var departureTime: Date?
        var arrivalTime: Date?
        var departureDelayMinutes: Int?
        var arrivalDelayMinutes: Int?
        var departureGate: String?
        var departureTerminal: String?
        var arrivalGate: String?
        var baggageBelt: String?
        /// 0…1 of the flight between gate departure and gate arrival.
        var progress: Double
        /// Short line under the times, e.g. "Boarding at gate E69".
        var headline: String
        var updatedAt: Date
        /// The traveller's seat ("31") and an SF Symbol for its type.
        var seat: String? = nil
        var seatSymbol: String? = nil
        /// Booking code, shown in the header once the plane has landed.
        var bookingCode: String? = nil

        /// Caption under the countdown: "UNTIL GATE ARRIVAL", "UNTIL DEPARTURE · GATE E69"…
        var countdownCaption: String {
            switch phase {
            case .beforeDeparture, .boarding:
                return "UNTIL DEPARTURE" + (departureGate.map { " · GATE \($0)" } ?? "")
            case .taxiing, .inAir:
                return "UNTIL GATE ARRIVAL" + (arrivalGate.map { " · GATE \($0)" } ?? "")
            case .landed: return baggageBelt.map { "BAGS AT BELT \($0)" } ?? headline.uppercased()
            case .canceled, .diverted: return headline.uppercased()
            }
        }

        /// What the countdown counts to; nil when that moment has passed.
        func countdownTarget(now: Date = .now) -> Date? {
            let t: Date?
            switch phase {
            case .beforeDeparture, .boarding: t = departureTime
            case .taxiing, .inAir: t = arrivalTime
            default: t = nil
            }
            guard let t, t > now else { return nil }
            return t
        }

        /// Small words after the ticking timer.
        var countdownSuffix: String {
            switch phase {
            case .beforeDeparture, .boarding: "to departure"
            default: "to gate arrival"
            }
        }

        /// Shown instead of a timer when there's nothing left to count.
        var settledText: String {
            switch phase {
            case .beforeDeparture: "Departing now"
            case .boarding: "Boarding now"
            case .taxiing: "Taking off soon"
            case .inAir: "Landing now"
            case .landed: "Landed"
            case .canceled: "Canceled"
            case .diverted: "Diverted"
            }
        }
    }

    var flightNumber: String
    var airlineCode: String
    var airlineName: String
    var originCode: String
    var originCity: String
    var originTimeZoneID: String
    var destinationCode: String
    var destinationCity: String
    var destinationTimeZoneID: String
    var flightKey: String
}

extension FlightActivityAttributes {
    var originTimeZone: TimeZone { TimeZone(identifier: originTimeZoneID) ?? .current }
    var destinationTimeZone: TimeZone { TimeZone(identifier: destinationTimeZoneID) ?? .current }

    static func time(_ date: Date?, _ tz: TimeZone) -> String {
        guard let date else { return "--:--" }
        let f = DateFormatter()
        f.timeZone = tz
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }

    /// "On time", "12m late", "5m early"
    static func punctuality(_ minutes: Int?) -> String {
        guard let m = minutes else { return "Scheduled" }
        if m < 0 { return m <= -60 ? "\(-m / 60)h \(-m % 60)m early" : "\(-m)m early" }
        if m == 0 { return "On time" }
        return m >= 60 ? "\(m / 60)h \(m % 60)m late" : "\(m)m late"
    }

    /// "Arrived 1m Late", "Arrived On Time", "Arrived 5m Early".
    static func arrivedText(_ minutes: Int?) -> String {
        guard let m = minutes, m != 0 else { return "Arrived On Time" }
        return "Arrived " + punctuality(m).replacingOccurrences(of: "late", with: "Late").replacingOccurrences(of: "early", with: "Early")
    }

    /// "07" → "7"; keeps letters ("B12").
    static func trimmedBelt(_ belt: String) -> String {
        let t = belt.drop(while: { $0 == "0" })
        return t.isEmpty ? belt : String(t)
    }

    /// 0 on time / early, 1 minor, 2 major.
    static func severity(_ minutes: Int?) -> Int {
        guard let m = minutes else { return 0 }
        return m >= 45 ? 2 : (m >= 15 ? 1 : 0)
    }
}
