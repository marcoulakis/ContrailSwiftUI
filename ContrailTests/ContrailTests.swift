//
//  ContrailTests.swift
//  ContrailTests
//

import XCTest
import CoreLocation
@testable import Contrail

final class AeroDataBoxDecodingTests: XCTestCase {
    let sample = """
    [{
      "greatCircleDistance": {"meter": 975800, "km": 975.8, "mile": 606.3},
      "departure": {
        "airport": {"icao": "KATL", "iata": "ATL", "name": "Atlanta, Hartsfield-Jackson", "shortName": "Hartsfield-Jackson",
                    "municipalityName": "Atlanta", "location": {"lat": 33.6367, "lon": -84.4281}, "countryCode": "US", "timeZone": "America/New_York"},
        "scheduledTime": {"utc": "2024-04-12 23:20Z", "local": "2024-04-12 19:20-04:00"},
        "revisedTime": {"utc": "2024-04-12 23:45Z", "local": "2024-04-12 19:45-04:00"},
        "runwayTime": {"utc": "2024-04-12 23:58Z", "local": "2024-04-12 19:58-04:00"},
        "terminal": "S", "gate": "B12", "quality": ["Basic", "Live"]
      },
      "arrival": {
        "airport": {"icao": "KORD", "iata": "ORD", "name": "Chicago O'Hare", "municipalityName": "Chicago",
                    "location": {"lat": 41.9786, "lon": -87.9048}, "countryCode": "US", "timeZone": "America/Chicago"},
        "scheduledTime": {"utc": "2024-04-13 01:26Z", "local": "2024-04-12 20:26-05:00"},
        "predictedTime": {"utc": "2024-04-13 01:40Z", "local": "2024-04-12 20:40-05:00"},
        "terminal": "2", "baggageBelt": "8", "quality": ["Basic"]
      },
      "lastUpdatedUtc": "2024-04-13 00:10Z",
      "number": "DL 2534", "callSign": "DAL2534", "status": "EnRoute", "codeshareStatus": "IsOperator", "isCargo": false,
      "aircraft": {"reg": "N123DN", "modeS": "A0B1C2", "model": "Boeing 737-900"},
      "airline": {"name": "Delta Air Lines", "iata": "DL", "icao": "DAL"},
      "location": {"pressureAltitude": {"feet": 34000}, "altitude": {"feet": 34100}, "groundSpeed": {"kt": 452},
                   "trueTrack": {"deg": 315}, "reportedAtUtc": "2024-04-13 00:09Z", "lat": 36.1, "lon": -85.9}
    }]
    """

    func testDecodesFlight() throws {
        let flights = try AeroDataBoxProvider.decode(Data(sample.utf8))
        XCTAssertEqual(flights.count, 1)
        let f = try XCTUnwrap(flights.first)
        XCTAssertEqual(f.number, "DL 2534")
        XCTAssertEqual(f.status, .enRoute)
        XCTAssertEqual(f.departure.airport.code, "ATL")
        XCTAssertEqual(f.departure.gate, "B12")
        XCTAssertEqual(f.departure.delayMinutes, 25)
        XCTAssertEqual(f.arrival.delayMinutes, 14)
        XCTAssertEqual(f.arrival.baggageBelt, "8")
        XCTAssertEqual(f.arrival.airport.timeZone.identifier, "America/Chicago")
        XCTAssertEqual(f.aircraftModel, "Boeing 737-900")
        XCTAssertEqual(f.position?.altitudeFeet, 34000)
        XCTAssertEqual(f.position?.headingDegrees, 315)
        XCTAssertEqual(f.distanceKm, 975.8)
        XCTAssertFalse(f.isCodeshare)
        XCTAssertEqual(f.id, "DL2534|ATL|2024-04-12T23:20")
    }

    func testToleratesMissingFields() throws {
        let minimal = #"[{"number":"XX 1","departure":{"airport":{"name":"A"}},"arrival":{"airport":{"name":"B"}}}]"#
        let f = try XCTUnwrap(AeroDataBoxProvider.decode(Data(minimal.utf8)).first)
        XCTAssertEqual(f.status, .unknown)
        XCTAssertNil(f.departure.scheduled)
    }

    func testRequestShape() throws {
        let p = AeroDataBoxProvider(apiKey: "k")
        var comps = DateComponents(); comps.year = 2024; comps.month = 4; comps.day = 12; comps.hour = 12
        let req = try p.makeRequest(number: "dl 2534", date: Calendar.current.date(from: comps)!, apiKey: "k")
        XCTAssertEqual(req.url?.path, "/flights/number/DL2534/2024-04-12")
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-RapidAPI-Key"), "k")
    }

    func testMissingKeyThrows() async {
        do {
            _ = try await AeroDataBoxProvider(apiKey: nil).flights(number: "DL1", on: .now)
            XCTFail("expected throw")
        } catch {
            XCTAssertEqual(error as? ProviderError, .missingAPIKey)
        }
    }
}

final class GeoAndFormattingTests: XCTestCase {
    let atl = CLLocationCoordinate2D(latitude: 33.6407, longitude: -84.4277)
    let ord = CLLocationCoordinate2D(latitude: 41.9786, longitude: -87.9048)

    func testDistance() {
        XCTAssertEqual(GeoMath.distanceKm(atl, ord), 975, accuracy: 10)
    }

    func testInterpolationEndpoints() {
        let start = GeoMath.interpolate(atl, ord, fraction: 0)
        let end = GeoMath.interpolate(atl, ord, fraction: 1)
        XCTAssertEqual(start.latitude, atl.latitude, accuracy: 1e-6)
        XCTAssertEqual(end.longitude, ord.longitude, accuracy: 1e-6)
        let mid = GeoMath.interpolate(atl, ord, fraction: 0.5)
        XCTAssertEqual(GeoMath.distanceKm(atl, mid), GeoMath.distanceKm(mid, ord), accuracy: 0.5)
    }

    func testCentroidAcrossDateLine() {
        let c = GeoMath.centroid([CLLocationCoordinate2D(latitude: 0, longitude: 170), CLLocationCoordinate2D(latitude: 0, longitude: -170)])!
        XCTAssertEqual(abs(c.longitude), 180, accuracy: 0.001)
    }

    func testBearingRoughlyNorthNorthWest() {
        let b = GeoMath.bearing(atl, ord)
        XCTAssert((330...350).contains(b), "bearing \(b)")
    }

    func testFlightNumberHelpers() {
        XCTAssertEqual(FlightNumber.normalize(" dl-2534 "), "DL2534")
        XCTAssertEqual(FlightNumber.display("dl2534"), "DL 2534")
        XCTAssertEqual(FlightNumber.display("DAL2534"), "DAL 2534")
        XCTAssertEqual(FlightNumber.display("G31452"), "G3 1452")
        XCTAssertTrue(FlightNumber.isPlausible("UA 88"))
        XCTAssertFalse(FlightNumber.isPlausible("hello"))
        XCTAssertFalse(FlightNumber.isPlausible("D"))
    }

    func testDurationFormatting() {
        XCTAssertEqual(Fmt.duration(126 * 60), "2h 6m")
        XCTAssertEqual(Fmt.duration(45 * 60), "45m")
        XCTAssertEqual(Fmt.delay(25), "25m late")
        XCTAssertEqual(Fmt.delay(0), "On time")
    }
}

final class SimulatorAndStatsTests: XCTestCase {
    func testSimulatorIsDeterministic() {
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        let sim = SimulatedFlightProvider(now: { fixed })
        let day = fixed.addingTimeInterval(-10 * 86400)
        XCTAssertEqual(sim.snapshot(number: "UA88", date: day), sim.snapshot(number: "ua 88", date: day))
        XCTAssertNotEqual(sim.snapshot(number: "UA88", date: day).departure.airport,
                          sim.snapshot(number: "UA89", date: day).arrival.airport == sim.snapshot(number: "UA88", date: day).departure.airport ? AirportInfo(iata: "", name: "") : sim.snapshot(number: "UA88", date: day).arrival.airport)
    }

    func testSimulatedPastFlightHasLanded() {
        let now = Date()
        let sim = SimulatedFlightProvider(now: { now })
        let s = sim.snapshot(number: "BA286", date: now.addingTimeInterval(-5 * 86400))
        XCTAssert(s.status == .arrived || s.status == .canceled)
        XCTAssertNotEqual(s.departure.airport.code, s.arrival.airport.code)
    }

    func testStatsAggregate() {
        let now = Date()
        let sim = SimulatedFlightProvider(now: { now })
        let snaps = ["AA100", "AA100", "LH400"].enumerated().map { i, n in
            sim.snapshot(number: n, date: now.addingTimeInterval(-Double(10 + i * 30) * 86400))
        }.filter { $0.status != .canceled }
        let stats = FlightStats(snapshots: snaps)
        XCTAssertEqual(stats.flightCount, snaps.count)
        XCTAssertGreaterThan(stats.distanceKm, 0)
        XCTAssertGreaterThan(stats.airborneSeconds, 0)
        XCTAssertFalse(stats.airports.isEmpty)
        XCTAssertEqual(stats.routes.map(\.count).reduce(0, +), snaps.count)
        XCTAssertNotNil(stats.longest)
    }

    func testBestMatchPrefersSameOriginAndNearestSchedule() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        func snap(_ code: String, _ offset: TimeInterval) -> FlightSnapshot {
            FlightSnapshot(number: "XX1", airline: AirlineInfo(name: "X"), status: .scheduled,
                           departure: FlightEndpoint(airport: AirportInfo(iata: code, name: code), scheduled: base.addingTimeInterval(offset)),
                           arrival: FlightEndpoint(airport: AirportInfo(iata: "ZZZ", name: "Z")))
        }
        let current = snap("AAA", 0)
        let match = FlightRefresher.bestMatch(for: current, in: [snap("BBB", 0), snap("AAA", 7200), snap("AAA", 600)])
        XCTAssertEqual(match?.departure.scheduled, base.addingTimeInterval(600))
        XCTAssertEqual(match?.departure.airport.code, "AAA")
    }
}

final class DirectorySearchTests: XCTestCase {
    func testAirlineCodeFindsAirline() {
        XCTAssertEqual(Directory.search("IB").airlines.first?.name, "Iberia")
        XCTAssertEqual(Directory.search("la").airlines.first?.iata, "LA")
        XCTAssertEqual(Directory.search("IBE").airlines.first?.iata, "IB")
    }

    func testNameSearchIgnoresAccents() {
        XCTAssertTrue(Directory.search("aeromexico").airlines.contains { $0.iata == "AM" })
        XCTAssertTrue(Directory.search("sao paulo").airports.contains { $0.iata == "GRU" })
    }

    func testFlightNumberSurfacesAirline() {
        let r = Directory.search("IB3166")
        XCTAssertEqual(r.flightNumber, "IB3166")
        XCTAssertEqual(r.airlines.first?.iata, "IB")
    }

    func testAirportCode() {
        XCTAssertEqual(Directory.search("MAD").airports.first?.city, "Madrid")
        XCTAssertNil(Directory.search("MAD").flightNumber)
    }

    func testFlagEmoji() {
        XCTAssertEqual(AirportInfo(iata: "MAD", name: "", countryCode: "ES").flag, "🇪🇸")
    }
}

final class AirlineBrandTests: XCTestCase {
    func testSubsidiaryCodesFoldIntoBrand() {
        XCTAssertEqual(Directory.brandCode(for: "JJ"), "LA")
        XCTAssertEqual(Directory.brandCode(for: "tam"), "LA")
        XCTAssertEqual(Directory.brandCode(for: "I2"), "IB")
        XCTAssertEqual(Directory.brandCode(for: "ZZ"), "ZZ")
        XCTAssertEqual(Directory.search("JJ").airlines.first?.name, "LATAM Airlines")
        XCTAssertEqual(Directory.search("JJ3456").airlines.first?.iata, "LA")
        XCTAssertNil(Directory.airlines.first { $0.iata == "JJ" })
    }

    func testStatsCountBrandOnce() {
        func snap(_ code: String) -> FlightSnapshot {
            FlightSnapshot(number: "\(code)1", airline: AirlineInfo(name: code == "JJ" ? "LATAM Brasil" : "LATAM", iata: code),
                           status: .arrived,
                           departure: FlightEndpoint(airport: AirportInfo(iata: "GRU", name: "GRU")),
                           arrival: FlightEndpoint(airport: AirportInfo(iata: "SCL", name: "SCL")))
        }
        let stats = FlightStats(snapshots: [snap("LA"), snap("JJ")])
        XCTAssertEqual(stats.airlines.count, 1)
        XCTAssertEqual(stats.airlines.first?.count, 2)
    }

    func testRemovesSolidWhiteBackground() {
        // 10×10 white square with a red 4×4 center.
        let w = 10, h = 10
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 3..<7 { for x in 3..<7 { let i = (y * w + x) * 4; px[i + 1] = 0; px[i + 2] = 0 } }
        AirlineLogoLoader.removeSolidBackground(&px, w, h)
        XCTAssertEqual(px[3], 0, "corner should be transparent")
        XCTAssertEqual(px[(5 * w + 5) * 4 + 3], 255, "emblem should stay opaque")
    }
}

final class FlightCSVTests: XCTestCase {
    let sample = """
    Date,Flight number,From,To,Dep time,Arr time,Duration,Airline,Aircraft,Registration,Seat number,Seat type,Flight class,Flight reason,Note,Dep_id,Arr_id,Airline_id,Aircraft_id
    2025-12-12,TK16,Buenos Aires (EZE),São Paulo (GRU),23:55:00,02:30:00,02:35:00,Turkish Airlines (TK),,,,0,1,0,PNR: ABC123 | e-ticket: 0000000000001,,,,
    2026-02-10,IB3307,Madrid (MAD),Athens (ATH),,,,Iberia (IB),,,,0,1,0,PNR: XYZ99,,,,
    2026-07-23,IB840,Athens (ATH),Madrid (MAD),,,,Iberia (IB),,,,0,1,0,PNR: XYZ99 (data do check-in),,,,
    2026-04-09,FR5518,Athens (ATH),Santorini (JTR),06:15:00,07:05:00,00:50:00,Ryanair (FR),,,14C,1,1,0,PNR: QWE456,,,,
    bad,row
    """

    func testParsesRows() throws {
        let r = try FlightCSV.parse(sample, now: Date(timeIntervalSince1970: 1_780_000_000))
        XCTAssertEqual(r.entries.count, 4)
        XCTAssertEqual(r.skippedLines, [6])

        let tk = r.entries[0]
        XCTAssertEqual(tk.snapshot.departure.airport.code, "EZE")
        XCTAssertEqual(tk.snapshot.arrival.airport.code, "GRU")
        XCTAssertEqual(tk.confirmationCode, "ABC123")
        XCTAssertEqual(tk.notes, "e-ticket: 0000000000001")
        XCTAssertEqual(tk.cabin, "Economy")
        let dur = tk.snapshot.arrival.scheduled!.timeIntervalSince(tk.snapshot.departure.scheduled!)
        XCTAssertEqual(dur, 2 * 3600 + 35 * 60)

        let ib = r.entries[1]
        XCTAssertNil(ib.snapshot.departure.scheduled)
        XCTAssertNotNil(ib.snapshot.serviceDate)
        XCTAssertEqual(ib.snapshot.airline.iata, "IB")

        XCTAssertEqual(r.entries[2].confirmationCode, "XYZ99")
        XCTAssertEqual(r.entries[2].notes, "(data do check-in)")
        XCTAssertEqual(r.entries[3].seat, "14C")
        // Flights on the same number on different days get different keys.
        XCTAssertNotEqual(r.entries[1].snapshot.id, r.entries[2].snapshot.id)
    }

    func testExportRoundTrips() throws {
        let r = try FlightCSV.parse(sample)
        let flights = r.entries.map { e -> TrackedFlight in
            let f = TrackedFlight(snapshot: e.snapshot)
            f.seat = e.seat; f.cabin = e.cabin; f.confirmationCode = e.confirmationCode; f.notes = e.notes
            return f
        }
        let again = try FlightCSV.parse(FlightCSV.export(flights))
        XCTAssertEqual(again.entries.count, 4)
        XCTAssertEqual(Set(again.entries.map(\.snapshot.id)), Set(r.entries.map(\.snapshot.id)))
        XCTAssertEqual(again.entries.first { $0.seat == "14C" }?.confirmationCode, "QWE456")
    }

    // Made-up rows in the detailed layout (fake codes, no real bookings).
    /// Older detailed layout (Cancelled, Time basis, Verification…), still imported.
    let legacyDetailed = """
    \u{FEFF}Date,Flight number,From,To,Expected Departure,Departure,Departure Delay (min),Expected Arrival,Arrival,Arrival Delay (min),Status,Expected Duration (min),Actual Duration (min),Time basis,Verification,Checked on,Original Date,Original Dep time,Original Arr time,Original Duration,Airline,Aircraft,Registration,Seat number,Seat type,Flight class,Flight reason,Note,Dep_id,Arr_id,Airline_id,Aircraft_id,Dep time,Arr time,Duration
    2025-05-21,TK193,São Paulo (GRU),Buenos Aires (EZE),2025-05-21T19:20-03:00,2025-05-21T22:29-03:00,189,2025-05-21T22:25-03:00,2025-05-22T01:22-03:00,177,Completed,185,173,Gate log,"Checked, arrival next day.",2026-12-28,2025-05-21,22:29:00,01:22:00,02:53:00,Turkish Airlines (TK),Airbus A350-900,TC-AAA,,0,1,0,PNR: FAKE01 | e-ticket: 0000000000002,1001,1002,2001,3001,22:29:00,01:22:00,02:53:00
    2025-03-14,G37715,São Paulo (CGH),Rio de Janeiro (SDU),2025-03-14T12:30-03:00,,,2025-03-14T13:25-03:00,,,Cancelled,55,,Schedule only,,2026-12-28,2025-03-14,12:25:00,13:25:00,01:00:00,GOL Linhas Aéreas (G3),Boeing 737-800,,,0,1,0,PNR: FAKE02,,,,,12:30:00,13:25:00,00:55:00
    2026-04-09,FR5518,Athens (ATH),Santorini (JTR),2026-04-09T06:15+03:00,,,2026-04-09T07:05+03:00,,,Unverified,50,,Schedule only,,2026-12-28,2026-04-09,06:15:00,,,Ryanair (FR),,,14C,1,1,0,,,,,,06:15:00,07:05:00,00:50:00
    2026-12-09,IB540,Lisbon (LIS),Madrid (MAD),2026-12-09T06:30+00:00,2026-12-09T06:44+00:00,14,2026-12-09T08:39+01:00,2026-12-09T08:23+01:00,-16,Completed,69,39,Runway,,2026-12-28,2026-12-09,06:30:00,08:39:00,01:09:00,Iberia (IB),,,31A,1,1,0,,,,,,06:44:00,08:23:00,00:39:00
    2025-08-19,G38831,São Paulo (CGH),Rio de Janeiro (SDU),2025-08-19T16:50-03:00,,,2025-08-19T18:40-03:00,,,Not Boarded,110,,Schedule only,,2026-12-28,2025-08-19,16:50:00,18:40:00,01:50:00,GOL Linhas Aéreas (G3),,,,0,0,0,,,,,,16:50:00,18:40:00,01:50:00
    """

    /// Current detailed layout.
    let detailed = """
    Date,Flight number,From,To,Expected Departure,Departure,Expected Arrival,Arrival,Status,Airline,Aircraft,Registration,Seat number,Seat type,Flight class,Flight reason,Booking code,Note,Dep_id,Arr_id,Airline_id,Aircraft_id
    2025-05-21,TK193,São Paulo (GRU),Buenos Aires (EZE),2025-05-21T19:20-03:00,2025-05-21T22:29-03:00,2025-05-21T22:25-03:00,2025-05-22T01:22-03:00,Completed,Turkish Airlines (TK),Airbus A350-900,TC-AAA,,0,1,0,FAKE01,e-ticket: 0000000000002,1001,1002,2001,3001
    2025-03-14,G37715,São Paulo (CGH),Rio de Janeiro (SDU),2025-03-14T12:30-03:00,,2025-03-14T13:25-03:00,,Cancelled,GOL Linhas Aéreas (G3),Boeing 737-800,,,0,1,0,FAKE02,,,,,
    2026-04-09,FR5518,Athens (ATH),Santorini (JTR),2026-04-09T06:15+03:00,,2026-04-09T07:05+03:00,,Unverified,Ryanair (FR),,,14C,1,1,0,,,,,,
    2026-12-09,IB540,Lisbon (LIS),Madrid (MAD),2026-12-09T06:30+00:00,2026-12-09T06:44+00:00,2026-12-09T08:39+01:00,2026-12-09T08:23+01:00,Completed,Iberia (IB),,,31A,1,1,0,,,,,,
    2025-08-19,G38831,São Paulo (CGH),Rio de Janeiro (SDU),2025-08-19T16:50-03:00,,2025-08-19T18:40-03:00,,Not Boarded,GOL Linhas Aéreas (G3),,,,0,0,0,,,,,,
    """

    func testParsesLegacyDetailed() throws {
        let now = FlightCSV.isoDate("2026-12-28T12:00+00:00")!
        let r = try FlightCSV.parse(legacyDetailed, now: now)
        XCTAssertEqual(r.entries.count, 5)
        XCTAssertEqual(r.skippedLines, [])
        XCTAssertTrue(r.entries[4].notBoarded)
        XCTAssertEqual(r.entries[4].snapshot.status, .arrived)
        XCTAssertFalse(r.entries[1].notBoarded)

        let tk = r.entries[0].snapshot
        // Schedule from "Expected", actual from "Departure"/"Arrival".
        XCTAssertEqual(tk.departure.scheduled, FlightCSV.isoDate("2025-05-21T19:20-03:00"))
        XCTAssertEqual(tk.departure.revised, FlightCSV.isoDate("2025-05-21T22:29-03:00"))
        XCTAssertEqual(tk.arrival.delayMinutes, 177)
        XCTAssertEqual(tk.status, .arrived)
        XCTAssertEqual(tk.registration, "TC-AAA")
        XCTAssertEqual(r.entries[0].confirmationCode, "FAKE01")

        XCTAssertEqual(r.entries[1].snapshot.status, .canceled)
        XCTAssertEqual(r.entries[2].record["Status"], "Unverified")
        XCTAssertEqual(r.entries[0].record["Airline_id"], "2001")
        XCTAssertEqual(r.entries[2].snapshot.status, .arrived)
        // Runway basis: actual times are wheels-off / wheels-on too.
        XCTAssertEqual(r.entries[3].snapshot.departure.runway, FlightCSV.isoDate("2026-12-09T06:44+00:00"))
    }

    func testDetailedRoundTrips() throws {
        let now = FlightCSV.isoDate("2026-12-28T12:00+00:00")!
        let r = try FlightCSV.parse(detailed, now: now)
        let flights = r.entries.map { e -> TrackedFlight in
            let f = TrackedFlight(snapshot: e.snapshot)
            f.seat = e.seat; f.cabin = e.cabin; f.confirmationCode = e.confirmationCode; f.notes = e.notes
            f.seatType = e.seatType; f.flightReason = e.reason; f.record = e.record; f.notBoarded = e.notBoarded
            return f
        }
        let text = FlightCSV.export(flights, format: .detailed, now: now)
        let original = FlightCSV.parseRows(detailed).dropFirst().sorted { $0[4] < $1[4] }
        let exported = FlightCSV.parseRows(text).dropFirst().sorted { $0[4] < $1[4] }
        XCTAssertEqual(FlightCSV.parseRows(text).first, FlightCSV.detailedHeader)
        // Every column comes back as it was, except the free-text order of the note.
        for (a, b) in zip(original, exported) {
            for (i, name) in FlightCSV.detailedHeader.enumerated() where name != "Note" {
                XCTAssertEqual(a[i], b[i], "\(a[1]) \(name)")
            }
        }
        // Booking code has its own column; the note keeps the rest.
        XCTAssertEqual(r.entries[0].confirmationCode, "FAKE01")
        XCTAssertEqual(r.entries[0].notes, "e-ticket: 0000000000002")
        XCTAssertTrue(r.entries[4].notBoarded)
        // The myFlightradar24 export of the same flights still imports.
        XCTAssertEqual(try FlightCSV.parse(FlightCSV.export(flights, format: .myFlightradar24)).entries.count, 5)
    }

    func testCancelledTripIsNotBoarded() throws {
        // "Cancelled" plus a note saying the traveller didn't go: the flight operated.
        let csv = legacyDetailed.replacingOccurrences(of: "PNR: FAKE02", with: "PNR: FAKE02 | Viagem cancelada - sem embarque.")
        let e = try FlightCSV.parse(csv, now: FlightCSV.isoDate("2026-12-28T12:00+00:00")!).entries[1]
        XCTAssertTrue(e.notBoarded)
        XCTAssertNotEqual(e.snapshot.status, .canceled)
        // Not boarded: listed, kept out of the numbers.
        let f = TrackedFlight(snapshot: e.snapshot); f.notBoarded = true
        let stats = PassportStats(flights: [f])
        XCTAssertEqual(stats.flightCount, 0)
        XCTAssertEqual(stats.notBoardedCount, 1)
    }

    func testQuotedFields() {
        let rows = FlightCSV.parseRows("a,\"b, c\",\"d \"\"e\"\"\"\n1,2,3")
        XCTAssertEqual(rows, [["a", "b, c", "d \"e\""], ["1", "2", "3"]])
    }
}

final class InsightsTests: XCTestCase {
    func testDateSpanMinutes() {
        XCTAssertEqual(FlightInsights.minutes("00:11:00"), 11)
        XCTAssertEqual(FlightInsights.minutes("-00:04:30"), -5)
        XCTAssertEqual(FlightInsights.minutes("01:05:00"), 65)
        XCTAssertEqual(FlightInsights.minutes("1.02:00:00"), 1560)
        XCTAssertNil(FlightInsights.minutes("x"))
    }

    func testPunctualityBuckets() {
        typealias B = FlightInsights.FlightDelaysDTO.Bracket
        let entry = FlightInsights.FlightDelaysDTO.Entry(
            airportIcao: "LEMD", class: "Flight", medianDelay: "00:24:00", numConsideredFlights: 10,
            numFlightsDelayedBrackets: [B(delayedFrom: "-00:30:00", delayedTo: "-00:10:00", num: 1, percentage: nil),
                                        B(delayedFrom: "00:00:00", delayedTo: "00:15:00", num: 3, percentage: nil),
                                        B(delayedFrom: "00:15:00", delayedTo: "00:30:00", num: 3, percentage: nil),
                                        B(delayedFrom: "01:00:00", delayedTo: nil, num: 3, percentage: nil)])
        let r = FlightInsights.record(from: entry)
        XCTAssertEqual(r.medianDelayMinutes, 24)
        XCTAssertEqual(r.buckets.map(\.share), [0.1, 0.3, 0.3, 0, 0.3])
        XCTAssertEqual(r.lateShare, 0.6, accuracy: 0.001)
    }

    func testCountdown() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(FlightRow.countdownParts(to: now.addingTimeInterval(53 * 60), now: now, status: .scheduled).1, "MINUTES")
        XCTAssertEqual(FlightRow.countdownParts(to: now.addingTimeInterval(53 * 60), now: now, status: .scheduled).0, "53")
        XCTAssertEqual(FlightRow.countdownParts(to: now.addingTimeInterval(5 * 3600), now: now, status: .scheduled).0, "5")
    }
}

final class AddFlightTests: XCTestCase {
    func testDayParser() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 12))!   // Sunday
        let br = Locale(identifier: "pt_BR")
        func p(_ s: String) -> DateComponents? {
            DayParser.parse(s, now: now, calendar: cal, locale: br).map { cal.dateComponents([.year, .month, .day], from: $0) }
        }
        XCTAssertEqual(p("amanhã"), DateComponents(year: 2026, month: 12, day: 28))
        XCTAssertEqual(p("Tuesday"), DateComponents(year: 2026, month: 12, day: 29))
        XCTAssertEqual(p("sexta"), DateComponents(year: 2027, month: 1, day: 1))
        XCTAssertEqual(p("10/5"), DateComponents(year: 2027, month: 5, day: 10))
        XCTAssertEqual(p("29/12"), DateComponents(year: 2026, month: 12, day: 29))
        XCTAssertNil(p("banana"))
    }

    func testPastDays() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 12))!
        let br = Locale(identifier: "pt_BR")
        func c(_ s: String) -> [DateComponents] {
            DayParser.candidates(s, now: now, calendar: cal, locale: br).map { cal.dateComponents([.year, .month, .day], from: $0) }
        }
        // No year: next May first, the May just gone second.
        XCTAssertEqual(c("10/5"), [DateComponents(year: 2027, month: 5, day: 10), DateComponents(year: 2026, month: 5, day: 10)])
        XCTAssertEqual(c("10/5/2023"), [DateComponents(year: 2023, month: 5, day: 10)])
        XCTAssertEqual(c("ontem"), [DateComponents(year: 2026, month: 12, day: 26)])
    }

    func testManualFlight() {
        let gru = Directory.airports.first { $0.iata == "GRU" }!
        let lis = Directory.airports.first { $0.iata == "LIS" }!
        let s = ManualFlight.make(number: "tp82", day: DateComponents(year: 2023, month: 5, day: 10), from: gru, to: lis,
                                  departs: DateComponents(hour: 22, minute: 5), arrives: DateComponents(hour: 11, minute: 50))
        XCTAssertEqual(s.number, "TP 82")
        XCTAssertEqual(s.status, .arrived)
        // 22:05 São Paulo (UTC-3) → 11:50 next day Lisbon (UTC+1): 9h 45m.
        XCTAssertEqual(s.arrival.scheduled!.timeIntervalSince(s.departure.scheduled!), 9 * 3600 + 45 * 60)
        let noTimes = ManualFlight.make(number: "TP82", day: DateComponents(year: 2023, month: 5, day: 10), from: gru, to: lis,
                                        departs: nil, arrives: nil)
        XCTAssertNil(noTimes.departure.scheduled)
        XCTAssertNotNil(noTimes.serviceDate)
        XCTAssertGreaterThan(noTimes.resolvedDistanceKm ?? 0, 7000)
    }

    func testCalendarFlightNumbers() {
        XCTAssertEqual(CalendarImporter.flightNumbers(in: "Flight to Athens (A3 701)"), ["A3701"])
        XCTAssertEqual(CalendarImporter.flightNumbers(in: "Voo IB-3166 e depois LA8084"), ["IB3166", "LA8084"])
        XCTAssertEqual(CalendarImporter.flightNumbers(in: "Meeting room AB 12"), [])
    }
}

final class RefreshMergeTests: XCTestCase {
    func testKeepsPlaneWhenUpdateOmitsIt() {
        let ap = AirportInfo(iata: "MAD", name: "Madrid")
        var old = FlightSnapshot(number: "A3 701", airline: AirlineInfo(name: "Aegean", iata: "A3"), status: .scheduled,
                                 departure: FlightEndpoint(airport: ap), arrival: FlightEndpoint(airport: AirportInfo(iata: "ATH", name: "Athens")))
        old.registration = "SX-ABC"
        old.departure.gate = "E69"
        var new = old
        new.registration = nil
        new.departure.gate = nil
        new.status = .boarding
        let m = FlightRefresher.merged(new, keeping: old)
        XCTAssertEqual(m.registration, "SX-ABC")
        XCTAssertEqual(m.departure.gate, "E69")
        XCTAssertEqual(m.status, .boarding)
    }
}

final class AlertTests: XCTestCase {
    private func flight() -> FlightSnapshot {
        var s = FlightSnapshot(number: "A3 701", airline: AirlineInfo(name: "Aegean", iata: "A3"), status: .scheduled,
                               departure: FlightEndpoint(airport: AirportInfo(iata: "MAD", name: "Madrid", city: "Madrid", timeZoneID: "Europe/Madrid"),
                                                         scheduled: Date(timeIntervalSince1970: 1_800_000_000)),
                               arrival: FlightEndpoint(airport: AirportInfo(iata: "ATH", name: "Athens", city: "Athens", timeZoneID: "Europe/Athens")))
        s.departure.terminal = "1"
        return s
    }

    func testGateChangeAndDelay() {
        var old = flight(); old.departure.gate = "E60"
        var new = old
        new.departure.gate = "E69"
        new.departure.revised = old.departure.scheduled!.addingTimeInterval(25 * 60)
        let c = FlightAlerts.changes(from: old, to: new)
        XCTAssertTrue(c.contains { $0.title.hasPrefix("Gate change") && $0.body.contains("E69") && $0.body.contains("was E60") })
        XCTAssertTrue(c.contains { $0.title.contains("delayed 25m") })
    }

    func testNoAlertWhenNothingChanged() {
        XCTAssertTrue(FlightAlerts.changes(from: flight(), to: flight()).isEmpty)
    }

    func testCanceled() {
        var new = flight(); new.status = .canceled
        XCTAssertEqual(FlightAlerts.changes(from: flight(), to: new).first?.title, "A3 701 canceled")
    }

    @MainActor
    func testLiveActivityPhases() {
        var s = flight()
        let now = s.departure.scheduled!.addingTimeInterval(-3600)
        XCTAssertEqual(LiveActivities.contentState(for: s, now: now).phase, .beforeDeparture)
        s.status = .boarding
        XCTAssertEqual(LiveActivities.contentState(for: s, now: now).phase, .boarding)
        s.status = .arrived
        XCTAssertEqual(LiveActivities.contentState(for: s, now: now).progress, 1)
    }
}

final class LiveActivityPhaseTests: XCTestCase {
    @MainActor
    func testInfersFlightAfterDepartureTime() {
        let dep = Date(timeIntervalSince1970: 1_800_000_000)
        var s = FlightSnapshot(number: "A3 701", airline: AirlineInfo(name: "Aegean", iata: "A3"), status: .boarding,
                               departure: FlightEndpoint(airport: AirportInfo(iata: "MAD", name: "Madrid"), scheduled: dep),
                               arrival: FlightEndpoint(airport: AirportInfo(iata: "ATH", name: "Athens"), scheduled: dep.addingTimeInterval(3.4 * 3600)))
        XCTAssertEqual(LiveActivities.contentState(for: s, now: dep.addingTimeInterval(-600)).phase, .boarding)
        XCTAssertEqual(LiveActivities.contentState(for: s, now: dep.addingTimeInterval(5 * 60)).phase, .taxiing)
        let inAir = LiveActivities.contentState(for: s, now: dep.addingTimeInterval(25 * 60))
        XCTAssertEqual(inAir.phase, .inAir)
        XCTAssertEqual(inAir.countdownTarget(now: dep.addingTimeInterval(25 * 60)), s.arrival.scheduled)
        s.status = .scheduled
        XCTAssertEqual(LiveActivities.contentState(for: s, now: dep.addingTimeInterval(4 * 3600)).phase, .landed)
    }
}

final class BookingFieldsCSVTests: XCTestCase {
    func testSeatTypeAndReasonRoundTrip() throws {
        let csv = """
        Date,Flight number,From,To,Dep time,Arr time,Duration,Airline,Aircraft,Registration,Seat number,Seat type,Flight class,Flight reason,Note,Dep_id,Arr_id,Airline_id,Aircraft_id
        2026-03-01,IB3166,Madrid (MAD),Athens (ATH),10:00:00,14:30:00,03:30:00,Iberia (IB),,,28A,1,1,2,PNR: ABC123,,,,
        """
        let e = try XCTUnwrap(FlightCSV.parse(csv).entries.first)
        XCTAssertEqual(e.seat, "28A")
        XCTAssertEqual(e.seatType, "Window")
        XCTAssertEqual(e.reason, "Business")
        XCTAssertEqual(e.confirmationCode, "ABC123")
        XCTAssertEqual(e.notes, "")
    }
}

final class AirlineContactsTests: XCTestCase {
    func testContactsLookup() {
        let a3 = AirlineContacts.forAirline("a3")
        XCTAssertEqual(a3?.instagram, "aegeanairlines")
        XCTAssertEqual(a3?.callsign, "AEGEAN")
        XCTAssertNil(a3?.phone)   // only a foreign office number is listed upstream
        XCTAssertNotNil(AirlineContacts.forAirline("UA")?.phone)
    }
}

final class LivePhaseTests: XCTestCase {
    func testPhasesFollowTheClock() {
        let dep = Date(timeIntervalSince1970: 1_800_000_000), arr = dep.addingTimeInterval(3 * 3600)
        let s = FlightSnapshot(number: "A3 701", airline: AirlineInfo(name: "Aegean", iata: "A3"), status: .scheduled,
                               departure: FlightEndpoint(airport: AirportInfo(iata: "MAD", name: "Madrid"), scheduled: dep),
                               arrival: FlightEndpoint(airport: AirportInfo(iata: "ATH", name: "Athens"), scheduled: arr))
        XCTAssertEqual(s.livePhase(at: dep.addingTimeInterval(-3600)), .upcoming)
        XCTAssertEqual(s.livePhase(at: dep.addingTimeInterval(5 * 60)), .departed)
        XCTAssertEqual(s.livePhase(at: dep.addingTimeInterval(3600)), .inAir)
        XCTAssertEqual(s.livePhase(at: arr.addingTimeInterval(-10 * 60)), .landing)
        XCTAssertEqual(s.livePhase(at: arr.addingTimeInterval(15 * 60)), .arrived)
        XCTAssertEqual(FlightRow.phaseBadge(.inAir)?.1, "IN AIR")
        XCTAssertNil(FlightRow.phaseBadge(.upcoming))
    }
}

final class LiveTrackerTests: XCTestCase {
    @MainActor
    func testCallsignCandidates() {
        let s = FlightSnapshot(number: "A3 0701", airline: AirlineInfo(name: "Aegean", iata: "A3"), status: .enRoute,
                               departure: FlightEndpoint(airport: AirportInfo(iata: "MAD", name: "Madrid")),
                               arrival: FlightEndpoint(airport: AirportInfo(iata: "ATH", name: "Athens")))
        XCTAssertEqual(LiveTracker.callsigns(for: s), ["AEE701"])
    }

    func testDestinationEast() {
        let p = GeoMath.destination(from: .init(latitude: 0, longitude: 0), bearing: 90, meters: 111_195)
        XCTAssertEqual(p.longitude, 1, accuracy: 0.01)
        XCTAssertEqual(p.latitude, 0, accuracy: 0.001)
    }
}

final class LiveActivityTextTests: XCTestCase {
    func testArrivedTextAndBelt() {
        XCTAssertEqual(FlightActivityAttributes.arrivedText(1), "Arrived 1m Late")
        XCTAssertEqual(FlightActivityAttributes.arrivedText(0), "Arrived On Time")
        XCTAssertEqual(FlightActivityAttributes.arrivedText(-5), "Arrived 5m Early")
        XCTAssertEqual(FlightActivityAttributes.punctuality(2), "2m late")
        XCTAssertEqual(FlightActivityAttributes.trimmedBelt("07"), "7")
        XCTAssertEqual(FlightActivityAttributes.trimmedBelt("B12"), "B12")
    }
}

final class AirportBoardTests: XCTestCase {
    func testFIDSDecodingAndBands() throws {
        let json = """
        {"departures":[
          {"movement":{"airport":{"iata":"FCO","icao":"LIRF","name":"Rome"},
            "scheduledTime":{"utc":"2026-12-27 11:40Z"},"revisedTime":{"utc":"2026-12-27 11:58Z"},"gate":"E70"},
           "number":"UX 1041","status":"Delayed","codeshareStatus":"IsOperator","airline":{"name":"Air Europa","iata":"UX"}},
          {"movement":{"airport":{"iata":"EZE","name":"Buenos Aires"},"scheduledTime":{"utc":"2026-12-26 23:05Z"}},
           "number":"IB 101","status":"Canceled","airline":{"name":"Iberia","iata":"IB"}},
          {"movement":{"airport":{"iata":"LHR","name":"London"},"scheduledTime":{"utc":"2026-12-27 11:40Z"}},
           "number":"BA 7000","status":"Expected","codeshareStatus":"IsCodeshared","airline":{"name":"British Airways","iata":"BA"}}
        ],"arrivals":[]}
        """
        let day = try FlightInsights.decodeBoard(Data(json.utf8))
        XCTAssertEqual(day.departures.count, 2, "codeshares are dropped")
        let rome = try XCTUnwrap(day.departures.first { $0.other.code == "FCO" })
        XCTAssertEqual(rome.delayMinutes, 18)
        XCTAssertEqual(rome.band, .late15)
        XCTAssertEqual(rome.gate, "E70")
        XCTAssertEqual(day.departures.first { $0.number == "IB 101" }?.band, .canceled)
        let p = AirportStats.performance(day.departures)
        XCTAssertEqual(p.total, 2)
        XCTAssertEqual(p.delayed, 1)
        XCTAssertEqual(p.canceled, 1)
    }

    func testMetarDecoding() throws {
        let json = """
        [{"icaoId":"LEMD","obsTime":1798385400,"temp":12,"wdir":"VRB","wspd":1,"visib":"6+",
          "rawOb":"METAR LEMD 271530Z VRB01KT CAVOK 12/05 Q1027 NOSIG","cover":"CAVOK","clouds":[],"fltCat":"VFR"},
         {"icaoId":"XXXX"}]
        """
        let m = try XCTUnwrap(FlightInsights.decodeMetar(Data(json.utf8)))
        XCTAssertEqual(m.station, "LEMD")
        XCTAssertNil(m.windDirection)
        XCTAssertEqual(m.rules, .vfr)
        XCTAssertEqual(m.visibilityText, "10+ km")
        XCTAssertEqual(m.ceilingText, "None")
        XCTAssertEqual(m.condition, "Clear")
    }

    func testFlightRulesFromCeilingAndVisibility() {
        XCTAssertEqual(Metar.Rules.ceiling(400), .lifr)
        XCTAssertEqual(Metar.Rules.ceiling(800), .ifr)
        XCTAssertEqual(Metar.Rules.ceiling(2500), .mvfr)
        XCTAssertEqual(Metar.Rules.visibility(2), .ifr)
        XCTAssertEqual(AirportHeader.offset(TimeZone(identifier: "Europe/Madrid")!, at: Date(timeIntervalSince1970: 1798385400)), "GMT+1")
        XCTAssertEqual(AirportHeader.offset(TimeZone(identifier: "Asia/Kolkata")!, at: .now), "GMT+5:30")
    }
}

@MainActor
final class WeatherLayerTests: XCTestCase {
    func testTileMathRoundTrips() {
        XCTAssertEqual(WeatherTiles.lon(x: WeatherTiles.tileX(-3.7, z: 6), z: 6), -3.7, accuracy: 1e-9)
        XCTAssertEqual(WeatherTiles.lat(y: WeatherTiles.tileY(40.4, z: 6), z: 6), 40.4, accuracy: 1e-9)
        XCTAssertEqual(Int(WeatherTiles.tileX(0, z: 1)), 1)
    }

    func testTilesStayInsideTheLayerAndAreCapped() {
        // Whole world asked of US radar: only tiles over the US.
        let us = WeatherTiles.tiles(layer: .usRadar, south: -85, north: 85, west: -180, east: 180, widthPoints: 390)
        XCTAssertFalse(us.isEmpty)
        XCTAssertTrue(us.allSatisfy { WeatherTiles.lon(x: Double($0.x), z: $0.z) < -55 })
        // Europe asked of US radar: nothing.
        XCTAssertTrue(WeatherTiles.tiles(layer: .usRadar, south: 35, north: 60, west: -10, east: 30, widthPoints: 390).isEmpty)
        let close = WeatherTiles.tiles(layer: .euRadar, south: 40, north: 41, west: -4, east: -3, widthPoints: 390)
        XCTAssertTrue(close.allSatisfy { $0.z <= WeatherLayer.euRadar.maxZoom })
        XCTAssertLessThanOrEqual(WeatherTiles.tiles(layer: .global, south: -85, north: 85, west: -180, east: 180, widthPoints: 1200).count, 42)
    }

    func testOverzoomUsesTheParentTile() {
        let p = WeatherTileOverlay.parent(of: TileKey(z: 9, x: 300, y: 197), maxZoom: 7)
        XCTAssertEqual(p.key, TileKey(z: 7, x: 75, y: 49))
        XCTAssertEqual(p.depth, 2)
        XCTAssertEqual(p.offset.x, 0); XCTAssertEqual(p.offset.y, 1)
    }
}

final class LiveryTests: XCTestCase {
    func testAircraftNamesMapToBases() {
        XCTAssertEqual(AircraftModels.key(for: "Airbus A320 NEO"), "Airbus-A320neo")
        XCTAssertEqual(AircraftModels.key(for: "Airbus A320"), "Airbus-A320-200")
        XCTAssertEqual(AircraftModels.key(for: "Boeing 737-800"), "Boeing-737-800")
        XCTAssertEqual(AircraftModels.key(for: "Boeing 737 MAX 8"), "Boeing-737-MAX-8")
        XCTAssertEqual(AircraftModels.key(for: "Boeing 787-9 Dreamliner"), "Boeing-787-9")
        XCTAssertEqual(AircraftModels.key(for: "Boeing 777-300ER"), "Boeing-777-300ER")
        XCTAssertEqual(AircraftModels.key(for: "Airbus A350-1000"), "Airbus-A350-1000")
        XCTAssertEqual(AircraftModels.key(for: "Embraer 195"), "Embraer-E195")
        XCTAssertEqual(AircraftModels.key(for: "ATR 72-600"), "ATR-72-600")
        XCTAssertEqual(AircraftModels.key(for: "De Havilland Canada Dash 8-400"), "De-Havilland-Dash-8-Q400")
        XCTAssertEqual(AircraftModels.key(for: "Airbus A330-900"), "Airbus-A330-900neo")
        XCTAssertNil(AircraftModels.key(for: "Cessna 172"))
        XCTAssertNil(AircraftModels.key(for: nil))
    }
}

final class PassportStatsTests: XCTestCase {
    private func leg(_ from: (String, String), _ to: (String, String), dep: TimeInterval, minutes: Double, late: Int,
                     airline: String = "A3") -> FlightSnapshot {
        let d = Date(timeIntervalSince1970: 1_790_000_000 + dep)
        let a = d.addingTimeInterval(minutes * 60)
        return FlightSnapshot(number: "\(airline) 1", airline: AirlineInfo(name: airline, iata: airline), status: .arrived,
                              departure: FlightEndpoint(airport: AirportInfo(iata: from.0, name: from.0, countryCode: from.1), scheduled: d),
                              arrival: FlightEndpoint(airport: AirportInfo(iata: to.0, name: to.0, countryCode: to.1),
                                                      scheduled: a, revised: a.addingTimeInterval(Double(late) * 60)),
                              distanceKm: 500)
    }

    func testConnectionsCountOnceAndDelaysAddUp() {
        let s = PassportStats(snapshots: [
            leg(("SKG", "GR"), ("ATH", "GR"), dep: 0, minutes: 50, late: 20),
            // Leaves ATH 3 hours later: one visit to ATH.
            leg(("ATH", "GR"), ("MAD", "ES"), dep: 3 * 3600, minutes: 200, late: 5, airline: "IB"),
            leg(("MAD", "ES"), ("PRG", "CZ"), dep: 4 * 86_400, minutes: 170, late: -14, airline: "IB"),
        ])
        XCTAssertEqual(s.flightCount, 3)
        XCTAssertEqual(s.airports.first { $0.key == "ATH" }?.count, 1)
        XCTAssertEqual(s.airports.first { $0.key == "MAD" }?.count, 2)
        XCTAssertEqual(s.domestic, 1)
        XCTAssertEqual(s.international, 2)
        XCTAssertEqual(s.delayedCount, 2)
        XCTAssertEqual(s.minutesLost, 25)
        XCTAssertEqual(s.averageDelay, 12)
        XCTAssertEqual(s.worstDelay?.minutes, 20)
        XCTAssertEqual(s.cumulativeArrival, 11)
        XCTAssertEqual(s.buckets[.early], 1)
        XCTAssertEqual(s.buckets[.onTime], 1)
        XCTAssertEqual(s.buckets[.late15], 1)
        XCTAssertEqual(s.airlineLateMinutes.first?.key, "A3")
        XCTAssertEqual(s.countries.first { $0.key == "GR" }?.count, 2)
        XCTAssertEqual(s.regions.first { $0.region == .europe }?.visited, 3)
        XCTAssertEqual(s.byDistance.count, 3)
    }

    func testYardsticks() {
        XCTAssertEqual(PassportFormat.multiple(0.0315), PassportFormat.number(0.03, digits: 2))
        XCTAssertEqual(Regions.region("TR"), .europe)
        XCTAssertEqual(Regions.region("CL"), .southAmerica)
    }
}
