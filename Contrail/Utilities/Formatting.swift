//
//  Formatting.swift
//  Contrail
//

import Foundation
import SwiftUI

enum Fmt {
    /// "8:20 PM" in the airport's own time zone (what's printed on the boarding pass).
    static func time(_ date: Date?, in tz: TimeZone) -> String {
        guard let date else { return "--:--" }
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = tz
        return date.formatted(style)
    }

    /// "Fri, Apr 12" in the airport's time zone.
    static func day(_ date: Date?, in tz: TimeZone) -> String {
        guard let date else { return "" }
        var style = Date.FormatStyle().weekday(.abbreviated).month(.abbreviated).day()
        style.timeZone = tz
        return date.formatted(style)
    }

    /// "2h 6m"
    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int((abs(seconds) / 60).rounded())
        let d = total / 1440, h = (total % 1440) / 60, m = total % 60
        if d > 0 { return h > 0 ? "\(d)d \(h)h" : "\(d)d" }
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        return "\(m)m"
    }

    /// "in 1h 16m" / "12m ago"
    static func relative(_ date: Date?, now: Date = .now) -> String {
        guard let date else { return "" }
        let delta = date.timeIntervalSince(now)
        if abs(delta) < 60 { return "now" }
        return delta > 0 ? "in \(duration(delta))" : "\(duration(delta)) ago"
    }

    /// "+25m late" / "8m early" / "On time"
    static func delay(_ minutes: Int?) -> String? {
        guard let minutes else { return nil }
        if minutes >= 1 { return "\(duration(Double(minutes) * 60)) late" }
        if minutes <= -1 { return "\(duration(Double(-minutes) * 60)) early" }
        return "On time"
    }

    static func hoursAloft(_ seconds: TimeInterval) -> String {
        let hours = seconds / 3600
        return hours < 100 ? hours.formatted(.number.precision(.fractionLength(0...1))) : hours.formatted(.number.precision(.fractionLength(0)))
    }
}

enum Theme {
    static let accent = Color.accentColor
    static let route = Color(red: 0.23, green: 0.42, blue: 0.64)
    static let routeHalo = Color(red: 0.62, green: 0.76, blue: 0.92).opacity(0.55)
    static let onTime = Color(red: 0.13, green: 0.62, blue: 0.42)
    static let minorDelay = Color(red: 0.90, green: 0.58, blue: 0.10)
    static let majorDelay = Color(red: 0.86, green: 0.26, blue: 0.22)
    static let canceled = Color(red: 0.75, green: 0.16, blue: 0.20)
    static let gateTag = Color(red: 0.98, green: 0.84, blue: 0.30)

    /// Color reflecting punctuality for a given delay.
    static func punctuality(_ minutes: Int?) -> Color {
        guard let minutes else { return .secondary }
        if minutes < 15 { return onTime }
        if minutes < 45 { return minorDelay }
        return majorDelay
    }

    static func status(_ snapshot: FlightSnapshot) -> Color {
        switch snapshot.status {
        case .canceled, .diverted: return canceled
        case .arrived: return punctuality(snapshot.arrival.delayMinutes)
        case .unknown: return .secondary
        default:
            let delay = snapshot.status.isAirborne ? snapshot.arrival.delayMinutes : snapshot.departure.delayMinutes
            return punctuality(delay)
        }
    }
}
