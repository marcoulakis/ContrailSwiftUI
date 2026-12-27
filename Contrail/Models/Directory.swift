//
//  Directory.swift
//  Contrail
//
//  Offline reference data for search: airlines and airports.
//

import Foundation

struct AirlineEntry: Identifiable, Hashable {
    var id: String { iata }
    let iata: String
    let icao: String
    let name: String
    let countryCode: String
}

enum Directory {
    static let airlines: [AirlineEntry] = [
        .init(iata: "AA", icao: "AAL", name: "American Airlines", countryCode: "US"),
        .init(iata: "DL", icao: "DAL", name: "Delta Air Lines", countryCode: "US"),
        .init(iata: "UA", icao: "UAL", name: "United Airlines", countryCode: "US"),
        .init(iata: "WN", icao: "SWA", name: "Southwest Airlines", countryCode: "US"),
        .init(iata: "B6", icao: "JBU", name: "JetBlue", countryCode: "US"),
        .init(iata: "AS", icao: "ASA", name: "Alaska Airlines", countryCode: "US"),
        .init(iata: "AC", icao: "ACA", name: "Air Canada", countryCode: "CA"),
        .init(iata: "AM", icao: "AMX", name: "Aeroméxico", countryCode: "MX"),
        .init(iata: "LA", icao: "LAN", name: "LATAM Airlines", countryCode: "CL"),
        .init(iata: "JJ", icao: "TAM", name: "LATAM Brasil", countryCode: "BR"),
        .init(iata: "G3", icao: "GLO", name: "GOL", countryCode: "BR"),
        .init(iata: "AD", icao: "AZU", name: "Azul", countryCode: "BR"),
        .init(iata: "AR", icao: "ARG", name: "Aerolíneas Argentinas", countryCode: "AR"),
        .init(iata: "AV", icao: "AVA", name: "Avianca", countryCode: "CO"),
        .init(iata: "CM", icao: "CMP", name: "Copa Airlines", countryCode: "PA"),
        .init(iata: "IB", icao: "IBE", name: "Iberia", countryCode: "ES"),
        .init(iata: "UX", icao: "AEA", name: "Air Europa", countryCode: "ES"),
        .init(iata: "VY", icao: "VLG", name: "Vueling", countryCode: "ES"),
        .init(iata: "TP", icao: "TAP", name: "TAP Air Portugal", countryCode: "PT"),
        .init(iata: "BA", icao: "BAW", name: "British Airways", countryCode: "GB"),
        .init(iata: "VS", icao: "VIR", name: "Virgin Atlantic", countryCode: "GB"),
        .init(iata: "U2", icao: "EZY", name: "easyJet", countryCode: "GB"),
        .init(iata: "FR", icao: "RYR", name: "Ryanair", countryCode: "IE"),
        .init(iata: "EI", icao: "EIN", name: "Aer Lingus", countryCode: "IE"),
        .init(iata: "AF", icao: "AFR", name: "Air France", countryCode: "FR"),
        .init(iata: "KL", icao: "KLM", name: "KLM", countryCode: "NL"),
        .init(iata: "LH", icao: "DLH", name: "Lufthansa", countryCode: "DE"),
        .init(iata: "LX", icao: "SWR", name: "SWISS", countryCode: "CH"),
        .init(iata: "OS", icao: "AUA", name: "Austrian Airlines", countryCode: "AT"),
        .init(iata: "SK", icao: "SAS", name: "SAS", countryCode: "SE"),
        .init(iata: "AY", icao: "FIN", name: "Finnair", countryCode: "FI"),
        .init(iata: "AZ", icao: "ITY", name: "ITA Airways", countryCode: "IT"),
        .init(iata: "A3", icao: "AEE", name: "Aegean Airlines", countryCode: "GR"),
        .init(iata: "TK", icao: "THY", name: "Turkish Airlines", countryCode: "TR"),
        .init(iata: "EK", icao: "UAE", name: "Emirates", countryCode: "AE"),
        .init(iata: "EY", icao: "ETD", name: "Etihad Airways", countryCode: "AE"),
        .init(iata: "QR", icao: "QTR", name: "Qatar Airways", countryCode: "QA"),
        .init(iata: "ET", icao: "ETH", name: "Ethiopian Airlines", countryCode: "ET"),
        .init(iata: "SQ", icao: "SIA", name: "Singapore Airlines", countryCode: "SG"),
        .init(iata: "CX", icao: "CPA", name: "Cathay Pacific", countryCode: "HK"),
        .init(iata: "NH", icao: "ANA", name: "ANA", countryCode: "JP"),
        .init(iata: "JL", icao: "JAL", name: "Japan Airlines", countryCode: "JP"),
        .init(iata: "KE", icao: "KAL", name: "Korean Air", countryCode: "KR"),
        .init(iata: "QF", icao: "QFA", name: "Qantas", countryCode: "AU"),
        .init(iata: "NZ", icao: "ANZ", name: "Air New Zealand", countryCode: "NZ"),
    ]

    static let airports: [AirportInfo] = SimulatedFlightProvider.airports + [
        a("BCN", "LEBL", "Josep Tarradellas Barcelona–El Prat", "Barcelona", "ES", 41.2974, 2.0833, "Europe/Madrid"),
        a("VLC", "LEVC", "Valencia", "Valencia", "ES", 39.4893, -0.4816, "Europe/Madrid"),
        a("OPO", "LPPR", "Francisco Sá Carneiro", "Porto", "PT", 41.2481, -8.6814, "Europe/Lisbon"),
        a("FCO", "LIRF", "Rome Fiumicino", "Rome", "IT", 41.8003, 12.2389, "Europe/Rome"),
        a("MUC", "EDDM", "Munich", "Munich", "DE", 48.3538, 11.7861, "Europe/Berlin"),
        a("ZRH", "LSZH", "Zurich", "Zurich", "CH", 47.4581, 8.5555, "Europe/Zurich"),
        a("IST", "LTFM", "Istanbul", "Istanbul", "TR", 41.2753, 28.7519, "Europe/Istanbul"),
        a("DOH", "OTHH", "Hamad Intl", "Doha", "QA", 25.2731, 51.6081, "Asia/Qatar"),
        a("BSB", "SBBR", "Brasília Intl", "Brasília", "BR", -15.8697, -47.9208, "America/Sao_Paulo"),
        a("CGH", "SBSP", "São Paulo/Congonhas", "São Paulo", "BR", -23.6261, -46.6564, "America/Sao_Paulo"),
        a("SCL", "SCEL", "Arturo Merino Benítez Intl", "Santiago", "CL", -33.3930, -70.7858, "America/Santiago"),
        a("BOG", "SKBO", "El Dorado Intl", "Bogotá", "CO", 4.7016, -74.1469, "America/Bogota"),
        a("LIM", "SPJC", "Jorge Chávez Intl", "Lima", "PE", -12.0219, -77.1143, "America/Lima"),
        a("PTY", "MPTO", "Tocumen Intl", "Panama City", "PA", 9.0714, -79.3835, "America/Panama"),
        a("CUN", "MMUN", "Cancún Intl", "Cancún", "MX", 21.0365, -86.8771, "America/Cancun"),
    ]

    private static func a(_ iata: String, _ icao: String, _ name: String, _ city: String, _ cc: String,
                          _ lat: Double, _ lon: Double, _ tz: String) -> AirportInfo {
        AirportInfo(iata: iata, icao: icao, name: name, city: city, countryCode: cc,
                    latitude: lat, longitude: lon, timeZoneID: tz)
    }

    static func airline(iata: String) -> AirlineEntry? {
        airlines.first { $0.iata == iata.uppercased() }
    }

    // MARK: Search

    struct Results {
        var flightNumber: String?
        var airlines: [AirlineEntry] = []
        var airports: [AirportInfo] = []
        var isEmpty: Bool { flightNumber == nil && airlines.isEmpty && airports.isEmpty }
    }

    /// Matches a free-text query against flight numbers, airlines and airports.
    static func search(_ raw: String) -> Results {
        let query = raw.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return Results() }
        let q = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let upper = query.uppercased()
        var results = Results()

        if FlightNumber.isPlausible(query), FlightNumber.normalize(query).contains(where: \.isNumber) {
            results.flightNumber = FlightNumber.normalize(query)
        }

        // Exact code matches first, then name prefix, then name contains.
        func rank(code: Bool, name: String) -> Int? {
            let n = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            if code { return 0 }
            if n.hasPrefix(q) { return 1 }
            if n.contains(q) { return 2 }
            return nil
        }

        results.airlines = airlines
            .compactMap { a in rank(code: a.iata == upper || a.icao == upper || (upper.count == 2 && FlightNumber.normalize(query).hasPrefix(a.iata) && results.flightNumber != nil), name: a.name).map { (a, $0) } }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.name < $1.0.name }
            .map(\.0)
        // A flight number like "IB3166" should surface Iberia too.
        if let number = results.flightNumber, results.airlines.isEmpty,
           let prefix = FlightNumber.display(number).split(separator: " ").first,
           let airline = airline(iata: String(prefix)) {
            results.airlines = [airline]
        }

        results.airports = airports
            .compactMap { ap -> (AirportInfo, Int)? in
                if ap.iata == upper || ap.icao == upper { return (ap, 0) }
                guard query.count >= 2 else { return nil }
                if let r = rank(code: false, name: ap.city ?? "") ?? rank(code: false, name: ap.name) { return (ap, r) }
                return nil
            }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.iata < $1.0.iata }
            .map(\.0)
        return results
    }
}

extension AirportInfo {
    /// Regional-indicator flag emoji for the airport's country, e.g. "🇪🇸".
    var flag: String {
        guard let cc = countryCode?.uppercased(), cc.count == 2 else { return "🌐" }
        return String(cc.unicodeScalars.compactMap { UnicodeScalar(127_397 + $0.value) }.map(Character.init))
    }
}
