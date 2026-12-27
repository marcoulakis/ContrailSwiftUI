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

/// Legacy aliases onto the design system (see DesignSystem/Tokens.swift).
enum Theme {
    static let route = CT.Palette.route
    static let routeHalo = CT.Palette.routeHalo
    static let onTime = CT.Palette.onTime
    static let minorDelay = CT.Palette.minorDelay
    static let majorDelay = CT.Palette.majorDelay
    static let canceled = CT.Palette.canceled

    static func punctuality(_ minutes: Int?) -> Color { Tone.punctuality(minutes).color }
    static func status(_ snapshot: FlightSnapshot) -> Color { Tone.status(snapshot).color }
}
