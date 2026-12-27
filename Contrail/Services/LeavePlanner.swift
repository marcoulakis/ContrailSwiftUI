//
//  LeavePlanner.swift
//  Contrail
//
//  Works out when to leave for the airport: travel time from the user's
//  location (Apple Maps ETA, with traffic for driving) plus time at the airport.
//

import Foundation
import CoreLocation
import MapKit

@MainActor
@Observable
final class LeavePlanner: NSObject, CLLocationManagerDelegate {
    enum Mode: String, CaseIterable, Identifiable {
        case drive, transit, walk
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        var symbol: String { ["drive": "car.fill", "transit": "tram.fill", "walk": "figure.walk"][rawValue]! }
        var transport: MKDirectionsTransportType { [.automobile, .transit, .walking][Mode.allCases.firstIndex(of: self)!] }
    }

    var mode: Mode = .drive
    var travel: TimeInterval?
    var status: String?
    var isWorking = false
    var flightKey: String?
    var authorization: CLAuthorizationStatus

    private let manager = CLLocationManager()
    private var pending: ((CLLocation?) -> Void)?

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// Suggested time at the airport before departure.
    static func suggestedBuffer(_ s: FlightSnapshot) -> (TimeInterval, String) {
        let from = s.departure.airport.countryCode, to = s.arrival.airport.countryCode
        if from != nil, from == to { return (90 * 60, "domestic flights") }
        if let from, let to, schengen.contains(from), schengen.contains(to) { return (2 * 3600, "flights within the Schengen area") }
        return (3 * 3600, "international flights")
    }

    private static let schengen: Set<String> = ["AT", "BE", "BG", "CH", "CZ", "DE", "DK", "EE", "ES", "FI", "FR", "GR", "HR", "HU", "IS", "IT", "LI", "LT", "LU", "LV", "MT", "NL", "NO", "PL", "PT", "RO", "SE", "SI", "SK"]

    func estimate(to airport: AirportInfo, arriving: Date) async {
        guard let dest = airport.coordinate else { status = "Airport location unknown."; return }
        isWorking = true
        defer { isWorking = false }
        if authorization == .notDetermined { manager.requestWhenInUseAuthorization() }
        guard let here = await currentLocation() else {
            status = "Allow location access to estimate travel time."
            return
        }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: here.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: dest))
        request.transportType = mode.transport
        request.arrivalDate = arriving
        do {
            let eta = try await MKDirections(request: request).calculateETA()
            travel = eta.expectedTravelTime
            status = nil
            if let key = flightKey { UserDefaults.standard.set(eta.expectedTravelTime, forKey: "leave.travel.\(key)") }
        } catch {
            travel = nil
            status = "No \(mode.label.lowercased()) route found."
        }
    }

    private func currentLocation() async -> CLLocation? {
        if let l = manager.location, Date.now.timeIntervalSince(l.timestamp) < 600 { return l }
        return await withCheckedContinuation { cont in
            pending = { cont.resume(returning: $0) }
            manager.requestLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in pending?(l); pending = nil }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in pending?(nil); pending = nil }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            authorization = s
            if s == .denied || s == .restricted { pending?(nil); pending = nil }
        }
    }
}
