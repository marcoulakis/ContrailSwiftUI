//
//  FlightAlerts.swift
//  Contrail
//
//  Local notifications:
//  - changes spotted on refresh (gate, terminal, delay, cancel, departed, landed, bags)
//  - reminders scheduled ahead (check-in opens, time to leave, boarding soon)
//

import Foundation
import UserNotifications

enum AlertKind: String, CaseIterable, Identifiable {
    case changes, checkIn, leave, boarding
    var id: String { rawValue }
    var key: String { "alerts.\(rawValue)" }
    var title: String {
        switch self {
        case .changes: "Gate, delay and status changes"
        case .checkIn: "Check-in opens"
        case .leave: "Time to leave for the airport"
        case .boarding: "Boarding soon"
        }
    }
    var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
}

enum FlightAlerts {
    static let center = UNUserNotificationCenter.current()

    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge, .timeSensitive])) ?? false
    }

    // MARK: Changes

    struct Change: Equatable {
        let title: String
        let body: String
        let id: String
    }

    /// What's worth telling the user between two versions of a flight.
    static func changes(from old: FlightSnapshot, to new: FlightSnapshot) -> [Change] {
        let n = FlightNumber.display(new.number)
        let route = "\(n) to \(new.arrival.airport.displayCity)"
        var out: [Change] = []
        func add(_ title: String, _ body: String, _ tag: String) {
            out.append(Change(title: title, body: body, id: "\(new.id)|\(tag)"))
        }

        if old.status != new.status {
            switch new.status {
            case .canceled: add("\(n) canceled", "Your flight to \(new.arrival.airport.displayCity) was canceled. Check with the airline for options.", "canceled")
            case .diverted: add("\(n) diverted", "Your flight is heading somewhere other than \(new.arrival.airport.code).", "diverted")
            case .boarding: add("Boarding · \(route)", new.departure.gate.map { "Boarding at gate \($0)." } ?? "Boarding has started.", "boarding")
            case .arrived:
                add("Landed in \(new.arrival.airport.displayCity)",
                    [new.arrival.gate.map { "Gate \($0)" }, new.arrival.baggageBelt.map { "bags at belt \($0)" }]
                        .compactMap { $0 }.joined(separator: ", ").capitalizedFirst.ifEmpty("\(n) has arrived."), "arrived")
            default:
                if new.status.isAirborne && !old.status.isAirborne {
                    add("\(n) took off", "Arriving \(Fmt.time(new.arrival.best, in: new.arrival.airport.timeZone)) local in \(new.arrival.airport.displayCity).", "departed")
                }
            }
        }

        if let g = new.departure.gate, g != old.departure.gate, !new.status.isAirborne, !new.status.isFinal {
            let where_ = [new.departure.terminal.map { "Terminal \($0)" }, "Gate \(g)"].compactMap { $0 }.joined(separator: " · ")
            add(old.departure.gate == nil ? "Gate assigned · \(route)" : "Gate change · \(route)",
                old.departure.gate == nil ? "\(new.departure.airport.code) \(where_)" : "Now \(where_) (was \(old.departure.gate!))", "gate-\(g)")
        } else if let t = new.departure.terminal, let ot = old.departure.terminal, t != ot, !new.status.isAirborne {
            add("Terminal change · \(route)", "Now Terminal \(t) (was \(ot))", "terminal-\(t)")
        }

        let oldDelay = old.departure.delayMinutes ?? 0, newDelay = new.departure.delayMinutes ?? 0
        if !new.status.isAirborne, !new.status.isFinal, abs(newDelay - oldDelay) >= 10 {
            let time = Fmt.time(new.departure.best, in: new.departure.airport.timeZone)
            if newDelay >= 5 {
                add("\(n) delayed \(Fmt.duration(Double(newDelay) * 60))", "Now leaving \(new.departure.airport.code) at \(time).", "delay-\(newDelay / 5)")
            } else {
                add("\(n) back on time", "Leaving \(new.departure.airport.code) at \(time).", "ontime-\(newDelay)")
            }
        }

        if let belt = new.arrival.baggageBelt, belt != old.arrival.baggageBelt, new.status == old.status {
            add("Bags at belt \(belt)", "\(n) at \(new.arrival.airport.displayCity).", "belt-\(belt)")
        }
        return out
    }

    static func post(_ changes: [Change], flightKey: String) {
        guard AlertKind.changes.isOn else { return }
        for c in changes {
            let content = UNMutableNotificationContent()
            content.title = c.title
            content.body = c.body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.threadIdentifier = flightKey
            content.userInfo = ["flightKey": flightKey]
            center.add(UNNotificationRequest(identifier: c.id, content: content, trigger: nil))
        }
    }

    // MARK: Reminders

    /// Replaces this flight's scheduled reminders with fresh ones.
    static func scheduleReminders(for flight: TrackedFlight, now: Date = .now) {
        let s = flight.snapshot
        let prefix = "reminder|\(flight.key)|"
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
            guard !s.status.isFinal, !s.status.isAirborne, let dep = s.departure.best else { return }
            let n = FlightNumber.display(s.number)
            let city = s.arrival.airport.displayCity
            let airline = s.airline.iata.flatMap(Directory.airline(iata:))
            let tz = s.departure.airport.timeZone

            func schedule(_ kind: AlertKind, at date: Date, _ title: String, _ body: String) {
                guard kind.isOn, date > now else { return }
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                content.interruptionLevel = .timeSensitive
                content.threadIdentifier = flight.key
                content.userInfo = ["flightKey": flight.key]
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                center.add(UNNotificationRequest(identifier: prefix + kind.rawValue, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }

            let checkInHours = airline.map { checkInWindowHours($0.iata) } ?? 24
            schedule(.checkIn, at: dep.addingTimeInterval(-Double(checkInHours) * 3600),
                     "Check-in is open · \(n)",
                     "Check in for your flight to \(city)" + (airline.map { " at \($0.website.host() ?? "the airline's site")" } ?? "") + ".")

            let (buffer, _) = LeavePlanner.suggestedBuffer(s)
            let travel = UserDefaults.standard.double(forKey: "leave.travel.\(flight.key)")
            let leaveAt = dep.addingTimeInterval(-buffer - (travel > 0 ? travel : 45 * 60))
            schedule(.leave, at: leaveAt, "Time to head out · \(n)",
                     "Leave now to reach \(s.departure.airport.code) \(Fmt.duration(buffer)) before your \(Fmt.time(dep, in: tz)) departure.")

            schedule(.boarding, at: dep.addingTimeInterval(-45 * 60), "Boarding soon · \(n)",
                     s.departure.gate.map { "Head to gate \($0)." } ?? "Check the departures board for your gate.")
        }
    }

    static func cancelReminders(for key: String) {
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix("reminder|\(key)|") })
        }
    }

    /// Typical online check-in windows; most airlines open 24 hours out.
    static func checkInWindowHours(_ iata: String) -> Int {
        switch iata {
        case "FR": 24 * 2      // free online check-in opens 48h before (paid seats earlier)
        case "U2": 24 * 30
        case "LH", "LX", "OS", "SN": 23
        case "AF", "KL": 30
        case "EK", "QR", "TK": 48
        default: 24
        }
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
