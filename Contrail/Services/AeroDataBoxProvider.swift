//
//  AeroDataBoxProvider.swift
//  Contrail
//
//  https://rapidapi.com/aedbx-aedbx/api/aerodatabox
//  GET /flights/number/{flightNumber}/{dateLocal}
//

import Foundation

struct AeroDataBoxProvider: FlightDataProvider {
    let apiKey: String?
    var session: URLSession = .shared
    var host = "aerodatabox.p.rapidapi.com"

    var displayName: String { "AeroDataBox" }

    func flights(number: String, on date: Date) async throws -> [FlightSnapshot] {
        guard let apiKey, !apiKey.isEmpty else { throw ProviderError.missingAPIKey }
        guard FlightNumber.isPlausible(number) else { throw ProviderError.invalidFlightNumber }

        let request = try makeRequest(number: number, date: date, apiKey: apiKey)
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ProviderError.network(error.localizedDescription)
        }

        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch code {
        case 200: break
        case 204, 404: return []          // no such flight on that day
        case 401, 403: throw ProviderError.unauthorized
        case 429: throw ProviderError.rateLimited
        default: throw ProviderError.server(code)
        }
        return try Self.decode(data)
    }

    func makeRequest(number: String, date: Date, apiKey: String) throws -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/flights/number/\(FlightNumber.normalize(number))/\(Self.dayString(date))"
        components.queryItems = [
            URLQueryItem(name: "withAircraftImage", value: "false"),
            URLQueryItem(name: "withLocation", value: "true"),
            URLQueryItem(name: "dateLocalRole", value: "Departure"),
        ]
        guard let url = components.url else { throw ProviderError.invalidFlightNumber }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(apiKey, forHTTPHeaderField: "X-RapidAPI-Key")
        request.setValue(host, forHTTPHeaderField: "X-RapidAPI-Host")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// The calendar day the user picked, independent of time zones.
    static func dayString(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func decode(_ data: Data) throws -> [FlightSnapshot] {
        do {
            let dtos = try JSONDecoder().decode([DTO.Flight].self, from: data)
            return dtos.compactMap { $0.snapshot() }
        } catch {
            throw ProviderError.decoding(String(describing: error))
        }
    }
}

// MARK: - Wire format

extension AeroDataBoxProvider {
    enum DTO {
        struct Flight: Decodable {
            var number: String?
            var callSign: String?
            var status: String?
            var codeshareStatus: String?
            var lastUpdatedUtc: String?
            var departure: Movement?
            var arrival: Movement?
            var aircraft: Aircraft?
            var airline: Airline?
            var location: Location?
            var greatCircleDistance: Distance?

            func snapshot() -> FlightSnapshot? {
                guard let number, let dep = departure?.endpoint(), let arr = arrival?.endpoint() else { return nil }
                return FlightSnapshot(
                    number: number,
                    callSign: callSign,
                    airline: AirlineInfo(name: airline?.name ?? "", iata: airline?.iata, icao: airline?.icao),
                    status: FlightStatus(providerString: status),
                    departure: dep,
                    arrival: arr,
                    aircraftModel: aircraft?.model,
                    registration: aircraft?.reg,
                    distanceKm: greatCircleDistance?.km,
                    position: location?.position(),
                    isCodeshare: codeshareStatus?.lowercased() == "iscodeshared",
                    lastUpdated: lastUpdatedUtc.flatMap(DTO.parseTime),
                    fetchedAt: .now
                )
            }
        }

        struct Movement: Decodable {
            var airport: Airport?
            var scheduledTime: Time?
            var revisedTime: Time?
            var predictedTime: Time?
            var runwayTime: Time?
            var terminal: String?
            var gate: String?
            var checkInDesk: String?
            var baggageBelt: String?

            func endpoint() -> FlightEndpoint? {
                guard let airport else { return nil }
                return FlightEndpoint(
                    airport: AirportInfo(
                        iata: airport.iata ?? "",
                        icao: airport.icao,
                        name: airport.name ?? airport.shortName ?? airport.iata ?? "Unknown airport",
                        city: airport.municipalityName,
                        countryCode: airport.countryCode,
                        latitude: airport.location?.lat,
                        longitude: airport.location?.lon,
                        timeZoneID: airport.timeZone
                    ),
                    scheduled: scheduledTime?.date,
                    revised: revisedTime?.date,
                    predicted: predictedTime?.date,
                    runway: runwayTime?.date,
                    terminal: terminal.nilIfBlank,
                    gate: gate.nilIfBlank,
                    checkInDesk: checkInDesk.nilIfBlank,
                    baggageBelt: baggageBelt.nilIfBlank
                )
            }
        }

        struct Airport: Decodable {
            var icao: String?
            var iata: String?
            var name: String?
            var shortName: String?
            var municipalityName: String?
            var countryCode: String?
            var timeZone: String?
            var location: LatLon?
        }

        struct LatLon: Decodable { var lat: Double; var lon: Double }

        struct Time: Decodable {
            var utc: String?
            var local: String?
            var date: Date? { utc.flatMap(DTO.parseTime) ?? local.flatMap(DTO.parseTime) }
        }

        struct Aircraft: Decodable { var reg: String?; var model: String? }
        struct Airline: Decodable { var name: String?; var iata: String?; var icao: String? }
        struct Distance: Decodable { var km: Double? }

        struct Location: Decodable {
            var lat: Double?
            var lon: Double?
            var reportedAtUtc: String?
            var altitude: Measure?
            var pressureAltitude: Measure?
            var groundSpeed: Measure?
            var trueTrack: Measure?

            func position() -> LivePosition? {
                guard let lat, let lon else { return nil }
                return LivePosition(latitude: lat, longitude: lon,
                                    altitudeFeet: (pressureAltitude ?? altitude)?.feet,
                                    groundSpeedKnots: groundSpeed?.kt,
                                    headingDegrees: trueTrack?.deg,
                                    reportedAt: reportedAtUtc.flatMap(DTO.parseTime))
            }
        }

        struct Measure: Decodable { var feet: Double?; var kt: Double?; var deg: Double? }

        /// AeroDataBox times look like "2024-04-12 23:20Z" or "2024-04-12 19:20-04:00".
        static func parseTime(_ raw: String) -> Date? {
            for formatter in formatters {
                if let d = formatter.date(from: raw) { return d }
            }
            return ISO8601DateFormatter().date(from: raw)
        }

        private static let formatters: [DateFormatter] = ["yyyy-MM-dd HH:mmXXXXX", "yyyy-MM-dd HH:mm:ssXXXXX", "yyyy-MM-dd'T'HH:mmXXXXX"].map {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.calendar = Calendar(identifier: .gregorian)
            f.dateFormat = $0
            return f
        }
    }
}

extension Optional where Wrapped == String {
    var nilIfBlank: String? {
        guard let s = self?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        return s
    }
}
