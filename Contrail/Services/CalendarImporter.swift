//
//  CalendarImporter.swift
//  Contrail
//
//  Finds flights in the user's calendars: events whose title, location or
//  notes mention a flight number of a known airline ("IB 3166", "LA8084").
//  Nothing leaves the device; only matches are shown.
//

import Foundation
import EventKit

struct CalendarFlight: Identifiable, Hashable {
    var id: String { "\(number)|\(Int(start.timeIntervalSince1970))" }
    let number: String
    let start: Date
    let title: String
    let airline: AirlineEntry?
}

enum CalendarImporter {
    static let store = EKEventStore()

    static func requestAccess() async -> Bool {
        if #available(iOS 17.0, *) {
            return (try? await store.requestFullAccessToEvents()) ?? false
        }
        return (try? await store.requestAccess(to: .event)) ?? false
    }

    /// Flights from 30 days ago to a year ahead.
    static func scan(now: Date = .now) -> [CalendarFlight] {
        let start = Calendar.current.date(byAdding: .day, value: -30, to: now)!
        let end = Calendar.current.date(byAdding: .year, value: 1, to: now)!
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
        var seen = Set<String>()
        var found: [CalendarFlight] = []
        for e in events where !e.isAllDay || e.title.localizedCaseInsensitiveContains("flight") || e.title.localizedCaseInsensitiveContains("voo") {
            let text = [e.title, e.location, e.notes].compactMap { $0 }.joined(separator: " ")
            for number in flightNumbers(in: text) {
                let f = CalendarFlight(number: number, start: e.startDate, title: e.title ?? "",
                                       airline: Directory.airline(iata: String(FlightNumber.display(number).prefix(while: { $0 != " " }))))
                if seen.insert(f.id).inserted { found.append(f) }
            }
        }
        return found.sorted { $0.start < $1.start }
    }

    /// Flight numbers whose airline code we know, so "AB 12" in prose isn't a match.
    static func flightNumbers(in text: String) -> [String] {
        let pattern = #"\b([A-Z][A-Z0-9]|[0-9][A-Z])\s?-?\s?(\d{1,4})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var out: [String] = []
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let code = ns.substring(with: m.range(at: 1)), digits = ns.substring(with: m.range(at: 2))
            guard Directory.airline(iata: code) != nil else { continue }
            let n = FlightNumber.normalize(code + digits)
            if !out.contains(n) { out.append(n) }
        }
        return out
    }
}
