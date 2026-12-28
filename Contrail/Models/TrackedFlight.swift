//
//  TrackedFlight.swift
//  Contrail
//
//  The persisted flight. The provider snapshot is stored as JSON so that
//  provider schema changes never require a SwiftData migration; the fields
//  we sort or filter on are promoted to real columns.
//

import Foundation
import SwiftData

@Model
final class TrackedFlight {
    @Attribute(.unique) var key: String
    var flightNumber: String
    var departureDate: Date
    var arrivalDate: Date
    var snapshotData: Data
    var addedAt: Date
    var lastRefreshed: Date?
    var lastRefreshError: String?

    // User-entered booking details.
    var seat: String = ""
    var cabin: String = ""
    var confirmationCode: String = ""
    /// Aisle, Middle, Window, Pilot, Captain or Jumpseat.
    var seatType: String = ""
    /// Personal, Business or Crew.
    var flightReason: String = ""
    /// JSON list of FlightUpdate, newest first.
    var updatesData: Data = Data()
    var notes: String = ""
    /// Came from a CSV import rather than a live search.
    var isImported: Bool = false
    /// Last successful update from a live provider (nil: never had live data).
    var liveRefreshedAt: Date?
    /// Where an imported flight's times came from (Time basis, Source,
    /// Verification, Original times…), JSON [String: String], kept so the
    /// detailed CSV export gives them back.
    var recordData: Data = Data()
    /// The flight went but the user didn't (trip cancelled, no-show). Listed,
    /// never counted in the Passport.
    var notBoarded: Bool = false

    var record: [String: String] {
        get { (try? JSONDecoder().decode([String: String].self, from: recordData)) ?? [:] }
        set { recordData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    init(snapshot: FlightSnapshot) {
        key = snapshot.id
        flightNumber = FlightNumber.normalize(snapshot.number)
        let departure = snapshot.departure.scheduled ?? snapshot.departure.best ?? snapshot.serviceDate ?? .now
        departureDate = departure
        arrivalDate = snapshot.arrival.best ?? snapshot.arrival.scheduled ?? departure
        snapshotData = (try? JSONEncoder.contrail.encode(snapshot)) ?? Data()
        addedAt = .now
        lastRefreshed = snapshot.fetchedAt
    }

    @Transient private var cachedSnapshot: FlightSnapshot?

    var snapshot: FlightSnapshot {
        get {
            if let cachedSnapshot { return cachedSnapshot }
            let decoded = (try? JSONDecoder.contrail.decode(FlightSnapshot.self, from: snapshotData)) ?? .placeholder(number: flightNumber, date: departureDate)
            cachedSnapshot = decoded
            return decoded
        }
        set {
            cachedSnapshot = newValue
            snapshotData = (try? JSONEncoder.contrail.encode(newValue)) ?? snapshotData
            // Keep the sort column on the *scheduled* day so the identity stays stable.
            departureDate = newValue.departure.scheduled ?? newValue.departure.best ?? newValue.serviceDate ?? departureDate
            arrivalDate = newValue.arrival.best ?? newValue.arrival.scheduled ?? arrivalDate
        }
    }

    /// Current = happening now: airborne, at the gate, or leaving within the next 6 hours.
    func isCurrent(now: Date = .now) -> Bool {
        guard !isPast(now: now) else { return false }
        let s = snapshot
        if s.status.isAirborne || [.boarding, .gateClosed, .checkIn].contains(s.status) { return true }
        let departure = s.departure.best ?? departureDate
        return departure.timeIntervalSince(now) < 6 * 3600
    }

    /// Past = finished, or well beyond its arrival time.
    func isPast(now: Date = .now) -> Bool {
        let s = snapshot
        if s.status == .canceled { return departureDate < now }
        if s.status.isFinal { return true }
        return arrivalDate.addingTimeInterval(3 * 3600) < now
    }
}

extension FlightSnapshot {
    static func placeholder(number: String, date: Date) -> FlightSnapshot {
        let unknown = AirportInfo(iata: "", name: "Unknown")
        return FlightSnapshot(
            number: number,
            airline: AirlineInfo(name: ""),
            status: .unknown,
            departure: FlightEndpoint(airport: unknown, scheduled: date),
            arrival: FlightEndpoint(airport: unknown)
        )
    }
}

extension JSONEncoder {
    static let contrail: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}

extension JSONDecoder {
    static let contrail: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

/// One change seen on refresh: gate, delay, status…
struct FlightUpdate: Codable, Hashable {
    var date: Date
    var title: String
    var detail: String
}

extension TrackedFlight {
    var updates: [FlightUpdate] {
        (try? JSONDecoder().decode([FlightUpdate].self, from: updatesData)) ?? []
    }

    func logUpdates(_ new: [FlightUpdate]) {
        guard !new.isEmpty else { return }
        let list = Array((new + updates).prefix(60))
        updatesData = (try? JSONEncoder().encode(list)) ?? updatesData
    }
}
