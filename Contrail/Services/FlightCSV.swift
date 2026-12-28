//
//  FlightCSV.swift
//  Contrail
//
//  Import and export flights as CSV, in two layouts:
//
//  myFlightradar24: Date,Flight number,From,To,Dep time,Arr time,Duration,
//  Airline,Aircraft,Registration,Seat number,Seat type,Flight class,
//  Flight reason,Note,Dep_id,Arr_id,Airline_id,Aircraft_id
//
//  Detailed: the same columns plus scheduled and actual times with their
//  UTC offset ("2025-05-21T19:20-03:00"), delays, Status (Completed,
//  Scheduled, Unverified, Cancelled, Not Boarded, Diverted), durations and
//  how the times were checked (Time basis, Verification, Checked on,
//  Original…). Import tells them apart by the header, and still reads
//  older files with Cancelled / Source columns.
//
//  Places look like "Madrid (MAD)", airlines like "Iberia (IB)" or
//  "Iberia (IB/IBE)". Plain times are local to each airport.
//

import Foundation

enum FlightCSV {
    static let header = ["Date", "Flight number", "From", "To", "Dep time", "Arr time", "Duration", "Airline",
                         "Aircraft", "Registration", "Seat number", "Seat type", "Flight class", "Flight reason",
                         "Note", "Dep_id", "Arr_id", "Airline_id", "Aircraft_id"]

    static let detailedHeader = ["Date", "Flight number", "From", "To", "Expected Departure", "Departure", "Departure Delay (min)",
                                 "Expected Arrival", "Arrival", "Arrival Delay (min)", "Status",
                                 "Expected Duration (min)", "Actual Duration (min)", "Time basis", "Verification",
                                 "Checked on", "Original Date", "Original Dep time", "Original Arr time",
                                 "Original Duration", "Airline", "Aircraft", "Registration", "Seat number", "Seat type",
                                 "Flight class", "Flight reason", "Note", "Dep_id", "Arr_id", "Airline_id", "Aircraft_id",
                                 "Dep time", "Arr time", "Duration"]

    /// Columns kept with the flight as they were, for export. The ids are
    /// myFlightradar24's own: kept when a file has them, never made up.
    static let recordColumns = ["Status", "Time basis", "Verification", "Checked on",
                                "Original Date", "Original Dep time", "Original Arr time", "Original Duration",
                                "Dep_id", "Arr_id", "Airline_id", "Aircraft_id"]

    enum Format: String, CaseIterable, Identifiable {
        case detailed, myFlightradar24
        var id: Self { self }
        var title: String { self == .detailed ? "Detailed CSV" : "myFlightradar24 CSV" }
        var filename: String { self == .detailed ? "contrail-flights" : "contrail-flights-myflightradar24" }
    }

    /// One parsed row, ready to become a TrackedFlight.
    struct Entry {
        var snapshot: FlightSnapshot
        var seat = ""
        var cabin = ""
        var confirmationCode = ""
        var seatType = ""
        var reason = ""
        var notes = ""
        var record: [String: String] = [:]
        /// The flight went but the user didn't.
        var notBoarded = false
    }

    struct ImportResult {
        var entries: [Entry] = []
        var skippedLines: [Int] = []
    }

    enum CSVError: LocalizedError {
        case notFlightCSV
        var errorDescription: String? {
            "This file isn't a flight CSV. Expected the columns Date, Flight number, From, To… (myFlightradar24 or Contrail's detailed CSV)."
        }
    }

    // MARK: Import

    static func parse(_ text: String, now: Date = .now) throws -> ImportResult {
        let rows = parseRows(text)
        guard let head = rows.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }),
              let col = Columns(head) else { throw CSVError.notFlightCSV }

        var result = ImportResult()
        for (offset, row) in rows.dropFirst().enumerated() {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            if let entry = entry(from: row, col, now: now) {
                result.entries.append(entry)
            } else {
                result.skippedLines.append(offset + 2)
            }
        }
        return result
    }

    private struct Columns {
        let date, number, from, to: Int
        let dep, arr, duration, airline, aircraft, registration, seat, seatType, flightClass, reason, note: Int?
        // Detailed layout.
        let expectedDep, actualDep, expectedArr, actualArr, cancelled, status: Int?
        let record: [(String, Int)]

        init?(_ head: [String]) {
            func i(_ name: String) -> Int? { head.firstIndex(of: name) }
            guard let date = i("date"), let number = i("flight number"), let from = i("from"), let to = i("to") else { return nil }
            self.date = date; self.number = number; self.from = from; self.to = to
            dep = i("dep time"); arr = i("arr time"); duration = i("duration"); airline = i("airline")
            aircraft = i("aircraft"); registration = i("registration"); seat = i("seat number"); seatType = i("seat type")
            flightClass = i("flight class"); reason = i("flight reason"); note = i("note")
            expectedDep = i("expected departure"); actualDep = i("departure")
            expectedArr = i("expected arrival"); actualArr = i("arrival")
            cancelled = i("cancelled"); status = i("status")
            record = FlightCSV.recordColumns.compactMap { name in i(name.lowercased()).map { (name, $0) } }
        }
    }

    private static func entry(from row: [String], _ c: Columns, now: Date) -> Entry? {
        func v(_ i: Int?) -> String {
            guard let i, i < row.count else { return "" }
            return row[i].trimmingCharacters(in: .whitespaces)
        }
        guard let day = DateComponents.day(v(c.date)) else { return nil }
        let number = FlightNumber.normalize(v(c.number))
        guard !number.isEmpty,
              let fromCode = code(in: v(c.from)), let toCode = code(in: v(c.to)) else { return nil }

        let dep = airport(fromCode, label: v(c.from))
        let arr = airport(toCode, label: v(c.to))
        // Detailed files carry the schedule with its offset; plain "Dep time"
        // there is the actual time, so it's only the fallback.
        let expectedDep = isoDate(v(c.expectedDep)), expectedArr = isoDate(v(c.expectedArr))
        let actualDep = isoDate(v(c.actualDep)), actualArr = isoDate(v(c.actualArr))
        let depTime = expectedDep ?? localDate(day, time: v(c.dep), tz: dep.timeZone)
        var arrTime: Date? = expectedArr
        if arrTime == nil, let depTime, let duration = seconds(v(c.duration)), duration > 0 {
            arrTime = depTime.addingTimeInterval(duration)
        } else if arrTime == nil, let depTime, var t = localDate(day, time: v(c.arr), tz: arr.timeZone) {
            // Arrival is often the next day (e.g. 23:55 → 02:30).
            var guardCount = 0
            while t <= depTime && guardCount < 3 { t.addTimeInterval(86_400); guardCount += 1 }
            arrTime = t
        }

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = dep.timeZone
        let serviceDate = gregorian.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))

        let airlineField = v(c.airline)
        let airlineCodes = codes(in: airlineField)
        let brand = (airlineCodes.first.flatMap(Directory.airline(iata:)))
            ?? Directory.airline(iata: String(FlightNumber.display(number).prefix(while: { $0 != " " })))
        let airlineName = airlineField.isEmpty ? (brand?.name ?? "") : stripParenthesis(airlineField)

        let finished = (actualArr ?? arrTime ?? depTime ?? serviceDate ?? now) < now
        let statusText = v(c.status).lowercased()
        let cancelledFlag = ["true", "yes", "1"].contains(v(c.cancelled).lowercased())
        // "Cancelled" in a trip log often means the traveller cancelled while
        // the flight still operated: that's "not boarded", not a cancellation.
        let hints = (v(c.record.first { $0.0 == "Verification" }?.1) + " " + v(c.note)).lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
        let notBoarded = ["not boarded", "no-show", "no show", "did not fly", "didn't fly"].contains { statusText.contains($0) }
            || ((cancelledFlag || statusText.hasPrefix("cancel"))
                && ["sem embarque", "nao embarc", "passageir", "passenger", "not boarded", "no-show", "voo operado", "flight operated"].contains { hints.contains($0) })
        let status: FlightStatus =
            notBoarded ? (finished ? .arrived : .scheduled)
            : cancelledFlag || statusText.hasPrefix("cancel") ? .canceled
            : statusText.hasPrefix("divert") ? .diverted
            : statusText == "completed" || finished ? .arrived
            : .scheduled
        let runway = v(c.record.first { $0.0 == "Time basis" }?.1).lowercased() == "runway"
        var departure = FlightEndpoint(airport: dep, scheduled: depTime, revised: actualDep)
        var arrival = FlightEndpoint(airport: arr, scheduled: arrTime, revised: actualArr)
        if runway { departure.runway = actualDep; arrival.runway = actualArr }
        var snapshot = FlightSnapshot(
            number: FlightNumber.display(number),
            airline: AirlineInfo(name: airlineName, iata: airlineCodes.first ?? brand?.iata, icao: airlineCodes.dropFirst().first ?? brand?.icao),
            status: status,
            departure: departure,
            arrival: arrival,
            aircraftModel: v(c.aircraft).isEmpty ? nil : v(c.aircraft),
            registration: v(c.registration).isEmpty ? nil : v(c.registration),
            fetchedAt: now
        )
        snapshot.serviceDate = serviceDate

        var entry = Entry(snapshot: snapshot)
        entry.seat = v(c.seat)
        entry.seatType = seatType(v(c.seatType))
        entry.cabin = cabin(v(c.flightClass))
        let (pnr, rest) = splitNote(v(c.note))
        entry.confirmationCode = pnr ?? ""
        entry.reason = reason(v(c.reason)) ?? ""
        entry.notes = rest
        entry.notBoarded = notBoarded
        for (name, i) in c.record { entry.record[name] = v(i) }   // blanks too: they mean "unknown"
        return entry
    }

    /// "Madrid (MAD)" → "MAD"; a bare "MAD" works too.
    static func code(in field: String) -> String? {
        if let c = codes(in: field).first { return c }
        let bare = field.trimmingCharacters(in: .whitespaces).uppercased()
        return (3...4).contains(bare.count) && bare.allSatisfy(\.isLetter) ? bare : nil
    }

    /// Codes inside the last parenthesis, split on "/": "Iberia (IB/IBE)" → ["IB", "IBE"].
    static func codes(in field: String) -> [String] {
        guard let open = field.lastIndex(of: "("), let close = field.lastIndex(of: ")"), open < close else { return [] }
        return field[field.index(after: open)..<close]
            .split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .filter { !$0.isEmpty }
    }

    private static func stripParenthesis(_ field: String) -> String {
        guard let open = field.lastIndex(of: "(") else { return field }
        return field[..<open].trimmingCharacters(in: .whitespaces)
    }

    private static func airport(_ code: String, label: String) -> AirportInfo {
        if let known = Directory.airports.first(where: { $0.iata == code || $0.icao == code }) { return known }
        let city = stripParenthesis(label)
        return AirportInfo(iata: code.count == 3 ? code : "", icao: code.count == 4 ? code : nil,
                           name: city.isEmpty ? code : city, city: city.isEmpty ? nil : city)
    }

    /// "2025-05-21T19:20-03:00" (seconds optional; "Z" works too).
    static func isoDate(_ s: String) -> Date? {
        guard !s.isEmpty else { return nil }
        for pattern in ["yyyy-MM-dd'T'HH:mmXXXXX", "yyyy-MM-dd'T'HH:mm:ssXXXXX"] {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.calendar = Calendar(identifier: .gregorian)
            f.dateFormat = pattern
            if let d = f.date(from: s) { return d }
        }
        return nil
    }

    private static func localDate(_ day: DateComponents, time: String, tz: TimeZone) -> Date? {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day,
                                             hour: parts[0], minute: parts[1], second: parts.count > 2 ? parts[2] : 0))
    }

    /// "03:05:00" → 11100
    static func seconds(_ hms: String) -> TimeInterval? {
        let p = hms.split(separator: ":").compactMap { Double($0) }
        guard p.count >= 2 else { return nil }
        return p[0] * 3600 + p[1] * 60 + (p.count > 2 ? p[2] : 0)
    }

    private static func cabin(_ value: String) -> String {
        switch value {
        case "1": "Economy"
        case "2": "Business"
        case "3": "First"
        case "4": "Premium Economy"
        case "5": "Private"
        default: ""
        }
    }

    private static func cabinCode(_ cabin: String) -> String {
        switch cabin {
        case "Economy": "1"
        case "Business": "2"
        case "First": "3"
        case "Premium Economy": "4"
        case "Private": "5"
        default: "0"
        }
    }

    private static func reason(_ value: String) -> String? {
        switch value {
        case "1": "Personal"
        case "2": "Business"
        case "3": "Crew"
        default: nil
        }
    }

    private static func reasonCode(_ reason: String) -> String {
        switch reason {
        case "Personal": "1"
        case "Business": "2"
        case "Crew": "3"
        default: "0"
        }
    }

    // 1 = Window is confirmed by real exports; 2 and 3 follow the same order.
    private static func seatType(_ value: String) -> String {
        switch value {
        case "1": "Window"
        case "2": "Middle"
        case "3": "Aisle"
        default: ""
        }
    }

    private static func seatTypeCode(_ type: String) -> String {
        switch type {
        case "Window": "1"
        case "Middle": "2"
        case "Aisle": "3"
        default: "0"
        }
    }

    /// "PNR: ABC123 | Ticket: 000…" → ("ABC123", "Ticket: 000…")
    static func splitNote(_ note: String) -> (pnr: String?, rest: String) {
        var pnr: String?
        var rest: [String] = []
        for part in note.split(separator: "|").map({ $0.trimmingCharacters(in: .whitespaces) }) where !part.isEmpty {
            let lower = part.lowercased()
            if pnr == nil, lower.hasPrefix("pnr") || lower.hasPrefix("booking") || lower.hasPrefix("localizador") {
                let value = part.split(separator: ":", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
                // Keep only the code; anything after it (e.g. "(data do check-in)") stays a note.
                let code = value.prefix(while: { !$0.isWhitespace })
                pnr = code.isEmpty ? nil : String(code)
                let extra = value.dropFirst(code.count).trimmingCharacters(in: .whitespaces)
                if !extra.isEmpty { rest.append(extra) }
            } else {
                rest.append(part)
            }
        }
        return (pnr, rest.joined(separator: " | "))
    }

    // MARK: Export

    static func export(_ flights: [TrackedFlight], format layout: Format = .myFlightradar24, now: Date = .now) -> String {
        if layout == .detailed { return exportDetailed(flights, now: now) }
        var lines = [header.joined(separator: ",")]
        for f in flights.sorted(by: { $0.departureDate < $1.departureDate }) {
            let s = f.snapshot
            let dep = s.departure, arr = s.arrival
            let depDay = dep.scheduled ?? s.serviceDate ?? f.departureDate
            var note: [String] = []
            if !f.confirmationCode.isEmpty { note.append("PNR: \(f.confirmationCode)") }
            if !f.notes.isEmpty { note.append(f.notes.replacingOccurrences(of: "\n", with: " ")) }
            let duration = (dep.scheduled != nil && arr.scheduled != nil) ? arr.scheduled!.timeIntervalSince(dep.scheduled!) : nil
            let airline = s.airline.name.isEmpty ? "" : "\(s.airline.name)\(s.airline.iata.map { " (\($0))" } ?? "")"
            let row: [String] = [
                format(depDay, "yyyy-MM-dd", dep.airport.timeZone),
                FlightNumber.normalize(s.number),
                place(dep.airport), place(arr.airport),
                dep.scheduled.map { format($0, "HH:mm:ss", dep.airport.timeZone) } ?? "",
                arr.scheduled.map { format($0, "HH:mm:ss", arr.airport.timeZone) } ?? "",
                duration.map(hms) ?? "",
                airline,
                s.aircraftModel ?? "", s.registration ?? "",
                f.seat, seatTypeCode(f.seatType), cabinCode(f.cabin), reasonCode(f.flightReason),
                note.joined(separator: " | "),
            ] + ids(f.record)
            lines.append(row.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func exportDetailed(_ flights: [TrackedFlight], now: Date = .now) -> String {
        var lines = [detailedHeader.joined(separator: ",")]
        for f in flights.sorted(by: { $0.departureDate < $1.departureDate }) {
            let s = f.snapshot, rec = f.record
            let dep = s.departure, arr = s.arrival
            let depTZ = dep.airport.timeZone, arrTZ = arr.airport.timeZone
            let depDay = dep.scheduled ?? s.serviceDate ?? f.departureDate
            // Actual times only once the flight has happened.
            let happened = f.isPast(now: now) || s.status.isAirborne
            let actualDep = happened && s.status != .canceled ? (dep.runway ?? dep.revised) : nil
            let actualArr = happened && s.status != .canceled ? (arr.runway ?? arr.revised) : nil
            func minutes(_ a: Date?, _ b: Date?) -> String {
                guard let a, let b else { return "" }
                return String(Int((b.timeIntervalSince(a) / 60).rounded()))
            }
            let flightStatus: String = switch s.status {
            case .canceled: "Cancelled"
            case .diverted: "Diverted"
            default: !f.isPast(now: now) ? "Scheduled"
                : actualDep != nil || actualArr != nil ? "Completed"
                : rec["Status"].flatMap { $0.isEmpty ? nil : $0 } ?? "Completed"
            }
            let status = f.notBoarded ? "Not Boarded" : flightStatus
            let basis = rec["Time basis"].flatMap { $0.isEmpty ? nil : $0 } ?? (actualDep != nil || actualArr != nil ? (dep.runway != nil ? "Runway" : "Live data") : "Schedule only")
            let checked = rec["Checked on"] ?? (f.liveRefreshedAt ?? f.lastRefreshed).map { format($0, "yyyy-MM-dd", depTZ) } ?? ""
            let shownDep = actualDep ?? dep.scheduled, shownArr = actualArr ?? arr.scheduled
            var note: [String] = []
            if !f.confirmationCode.isEmpty { note.append("PNR: \(f.confirmationCode)") }
            if !f.notes.isEmpty { note.append(f.notes.replacingOccurrences(of: "\n", with: " ")) }
            let airline = s.airline.name.isEmpty ? "" : "\(s.airline.name)\(s.airline.iata.map { " (\($0))" } ?? "")"
            let schedDuration = (dep.scheduled != nil && arr.scheduled != nil) ? arr.scheduled!.timeIntervalSince(dep.scheduled!) : nil
            let shownDuration = (shownDep != nil && shownArr != nil) ? shownArr!.timeIntervalSince(shownDep!) : nil
            let day = format(depDay, "yyyy-MM-dd", depTZ)
            var row: [String] = [day, FlightNumber.normalize(s.number), place(dep.airport), place(arr.airport)]
            let expDep: String = dep.scheduled.map { iso($0, depTZ) } ?? ""
            let actDep: String = actualDep.map { iso($0, depTZ) } ?? ""
            let expArr: String = arr.scheduled.map { iso($0, arrTZ) } ?? ""
            let actArr: String = actualArr.map { iso($0, arrTZ) } ?? ""
            row += [expDep, actDep, minutes(dep.scheduled, actualDep)]
            row += [expArr, actArr, minutes(arr.scheduled, actualArr)]
            row += [status]
            row += [minutes(dep.scheduled, arr.scheduled), minutes(actualDep, actualArr), basis]
            row += [rec["Verification"] ?? "", checked]
            let origDep: String = rec["Original Dep time"] ?? dep.scheduled.map { format($0, "HH:mm:ss", depTZ) } ?? ""
            let origArr: String = rec["Original Arr time"] ?? arr.scheduled.map { format($0, "HH:mm:ss", arrTZ) } ?? ""
            let origDuration: String = rec["Original Duration"] ?? schedDuration.map(hms) ?? ""
            row += [rec["Original Date"] ?? day, origDep, origArr, origDuration]
            row += [airline, s.aircraftModel ?? "", s.registration ?? ""]
            row += [f.seat, seatTypeCode(f.seatType), cabinCode(f.cabin), reasonCode(f.flightReason)]
            row += [note.joined(separator: " | ")] + ids(rec)
            let depShown: String = shownDep.map { format($0, "HH:mm:ss", depTZ) } ?? ""
            let arrShown: String = shownArr.map { format($0, "HH:mm:ss", arrTZ) } ?? ""
            row += [depShown, arrShown, shownDuration.map(hms) ?? ""]
            lines.append(row.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Dep_id, Arr_id, Airline_id, Aircraft_id as imported, or blank.
    private static func ids(_ rec: [String: String]) -> [String] {
        ["Dep_id", "Arr_id", "Airline_id", "Aircraft_id"].map { rec[$0] ?? "" }
    }

    /// "2025-05-21T19:20-03:00" in the airport's zone.
    private static func iso(_ date: Date, _ tz: TimeZone) -> String { format(date, "yyyy-MM-dd'T'HH:mmxxxxx", tz) }

    private static func place(_ a: AirportInfo) -> String { "\(a.displayCity) (\(a.code))" }

    private static func hms(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    private static func format(_ date: Date, _ pattern: String, _ tz: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = tz
        f.dateFormat = pattern
        return f.string(from: date)
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: RFC 4180 rows

    static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"))
        if chars.first == "\u{FEFF}" { chars.removeFirst() }
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if quoted {
                if ch == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
                } else {
                    field.append(ch)
                }
            } else {
                switch ch {
                case "\"": quoted = true
                case ",": row.append(field); field = ""
                case "\n": row.append(field); rows.append(row); row = []; field = ""
                default: field.append(ch)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}

private extension DateComponents {
    /// "2025-03-14" → year/month/day
    static func day(_ s: String) -> DateComponents? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        return DateComponents(year: p[0], month: p[1], day: p[2])
    }
}
