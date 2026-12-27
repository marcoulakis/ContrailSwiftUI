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

        /// What the countdown counts to, and how to label it.
        var countdownTarget: Date? {
            switch phase {
            case .beforeDeparture, .boarding: departureTime
            case .taxiing, .inAir: arrivalTime
            default: nil
            }
        }

        var countdownLabel: String {
            switch phase {
            case .beforeDeparture: "to departure"
            case .boarding: "boarding · leaves in"
            case .taxiing, .inAir: "to arrival"
            case .landed: "landed"
            case .canceled: "canceled"
            case .diverted: "diverted"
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
        if m <= -5 { return "\(-m)m early" }
        if m < 5 { return "On time" }
        return m >= 60 ? "\(m / 60)h \(m % 60)m late" : "\(m)m late"
    }

    /// 0 on time / early, 1 minor, 2 major.
    static func severity(_ minutes: Int?) -> Int {
        guard let m = minutes else { return 0 }
        return m >= 45 ? 2 : (m >= 15 ? 1 : 0)
    }
}
