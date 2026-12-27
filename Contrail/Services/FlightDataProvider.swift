//
//  FlightDataProvider.swift
//  Contrail
//

import Foundation

protocol FlightDataProvider {
    var displayName: String { get }
    /// All legs operating under `number` whose *local departure date* is `date`'s calendar day.
    func flights(number: String, on date: Date) async throws -> [FlightSnapshot]
}

enum ProviderError: LocalizedError, Equatable {
    case missingAPIKey
    case invalidFlightNumber
    case unauthorized
    case rateLimited
    case server(Int)
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: "Add your RapidAPI key in Settings to load live flight data."
        case .invalidFlightNumber: "That doesn't look like a flight number. Try something like DL 2534."
        case .unauthorized: "The API key was rejected. Check it in Settings, and that you're subscribed to AeroDataBox on RapidAPI."
        case .rateLimited: "You've hit the API's rate limit or monthly quota. Try again later."
        case .server(let code): "The flight data service returned an error (\(code))."
        case .network(let message): "Network problem: \(message)"
        case .decoding(let message): "Couldn't read the flight data: \(message)"
        }
    }
}

enum ProviderKind: String, CaseIterable, Identifiable {
    case aeroDataBox, simulated
    var id: String { rawValue }
    var label: String {
        switch self {
        case .aeroDataBox: "AeroDataBox (live)"
        case .simulated: "Simulated (offline demo)"
        }
    }
}

enum ProviderFactory {
    /// Live data is on when AeroDataBox is chosen and a key is saved.
    static var isLive: Bool {
        UserDefaults.standard.string(forKey: SettingsKeys.provider) == ProviderKind.aeroDataBox.rawValue
            && !(Keychain.string(for: SettingsKeys.rapidAPIKey) ?? "").isEmpty
    }

    static func current(defaults: UserDefaults = .standard) -> FlightDataProvider {
        let kind = ProviderKind(rawValue: defaults.string(forKey: SettingsKeys.provider) ?? "") ?? .simulated
        switch kind {
        case .aeroDataBox:
            return AeroDataBoxProvider(apiKey: Keychain.string(for: SettingsKeys.rapidAPIKey))
        case .simulated:
            return SimulatedFlightProvider()
        }
    }
}

enum SettingsKeys {
    static let provider = "provider"
    static let units = "distanceUnits"
    static let rapidAPIKey = "rapidapi.aerodatabox.key"
    static let isPro = "contrailPro"
}

enum DistanceUnit: String, CaseIterable, Identifiable {
    case miles, kilometers
    var id: String { rawValue }
    var label: String { self == .miles ? "Miles" : "Kilometers" }

    func format(km: Double, compact: Bool = false) -> String {
        let value = self == .miles ? km * 0.621371 : km
        let unit = self == .miles ? "mi" : "km"
        if compact && value >= 10_000 {
            return value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) + " \(unit)"
        }
        return value.formatted(.number.precision(.fractionLength(0))) + " \(unit)"
    }
}
