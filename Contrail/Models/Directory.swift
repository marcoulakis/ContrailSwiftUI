//
//  Directory.swift
//  Contrail
//
//  Offline reference data for search: airlines and airports.
//

import Foundation

/// One airline brand. Subsidiaries and regional arms flying under the same
/// brand (e.g. LATAM Brasil "JJ" under LATAM "LA") are folded in as aliases.
struct AirlineEntry: Identifiable, Hashable {
    var id: String { iata }
    let iata: String
    let icao: String
    let name: String
    let countryCode: String
    var otherIATA: [String] = []
    var otherICAO: [String] = []

    /// Official site, when known; otherwise a web search for the airline.
    var website: URL {
        if let host = Directory.websites[iata] { return URL(string: "https://www.\(host)")! }
        if let site = AirlineContacts.forAirline(iata)?.website, let url = URL(string: site) { return url }
        let q = "\(name) official site".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        return URL(string: "https://duckduckgo.com/?q=\(q)")!
    }

    var alliance: String? { Directory.alliances.first { $0.value.contains(iata) }?.key }
    var allIATA: [String] { [iata] + otherIATA }
    var allICAO: [String] { [icao] + otherICAO }
    /// "LA · JJ · 4M · LAN · TAM"
    var codesLabel: String { (allIATA + allICAO).joined(separator: " · ") }
}

enum Directory {
    static let websites: [String: String] = [
        "AA": "aa.com", "DL": "delta.com", "UA": "united.com", "WN": "southwest.com", "B6": "jetblue.com",
        "AS": "alaskaair.com", "AC": "aircanada.com", "AM": "aeromexico.com", "LA": "latamairlines.com",
        "G3": "voegol.com.br", "AD": "voeazul.com.br", "AV": "avianca.com", "CM": "copaair.com",
        "AR": "aerolineas.com.ar", "IB": "iberia.com", "UX": "aireuropa.com", "VY": "vueling.com",
        "TP": "flytap.com", "BA": "britishairways.com", "AF": "airfrance.com", "KL": "klm.com",
        "LH": "lufthansa.com", "LX": "swiss.com", "OS": "austrian.com", "SK": "flysas.com",
        "AY": "finnair.com", "AZ": "ita-airways.com", "A3": "aegeanair.com", "TK": "turkishairlines.com",
        "EK": "emirates.com", "QR": "qatarairways.com", "EY": "etihad.com", "AT": "royalairmaroc.com",
        "SQ": "singaporeair.com", "CX": "cathaypacific.com", "JL": "jal.co.jp", "NH": "ana.co.jp",
        "QF": "qantas.com", "NZ": "airnewzealand.com", "FR": "ryanair.com", "U2": "easyjet.com",
    ]

    static let alliances: [String: Set<String>] = [
        "Star Alliance": ["A3", "AC", "AI", "AV", "BR", "CA", "CM", "ET", "LH", "LO", "LX", "MS", "NH", "NZ", "OS", "OU", "OZ", "SA", "SK", "SN", "SQ", "TG", "TK", "TP", "UA", "ZH"],
        "oneworld": ["AA", "AS", "AY", "BA", "CX", "IB", "JL", "MH", "QF", "QR", "RJ", "UL", "AT", "WY", "FJ"],
        "SkyTeam": ["AF", "AM", "AR", "AZ", "CI", "DL", "GA", "KE", "KL", "KQ", "ME", "MU", "RO", "SV", "UX", "VN", "VS", "MF"],
    ]

    static let airlines: [AirlineEntry] = [
        .init(iata: "AA", icao: "AAL", name: "American Airlines", countryCode: "US", otherIATA: ["MQ", "OH", "PT"], otherICAO: ["ENY", "JIA", "PDT"]),
        .init(iata: "DL", icao: "DAL", name: "Delta Air Lines", countryCode: "US", otherIATA: ["9E"], otherICAO: ["EDV"]),
        .init(iata: "UA", icao: "UAL", name: "United Airlines", countryCode: "US"),
        .init(iata: "WN", icao: "SWA", name: "Southwest Airlines", countryCode: "US"),
        .init(iata: "B6", icao: "JBU", name: "JetBlue", countryCode: "US"),
        .init(iata: "AS", icao: "ASA", name: "Alaska Airlines", countryCode: "US", otherIATA: ["QX"], otherICAO: ["QXE"]),
        .init(iata: "AC", icao: "ACA", name: "Air Canada", countryCode: "CA", otherIATA: ["QK", "RV"], otherICAO: ["JZA", "ROU"]),
        .init(iata: "AM", icao: "AMX", name: "Aeroméxico", countryCode: "MX", otherIATA: ["5D"], otherICAO: ["SLI"]),
        .init(iata: "LA", icao: "LAN", name: "LATAM Airlines", countryCode: "CL",
              otherIATA: ["JJ", "4M", "LP", "XL", "4C", "PZ", "UC"], otherICAO: ["TAM", "DSM", "LPE", "LNE", "ARE", "LAP", "LCO"]),
        .init(iata: "G3", icao: "GLO", name: "GOL", countryCode: "BR"),
        .init(iata: "AD", icao: "AZU", name: "Azul", countryCode: "BR"),
        .init(iata: "AR", icao: "ARG", name: "Aerolíneas Argentinas", countryCode: "AR"),
        .init(iata: "AV", icao: "AVA", name: "Avianca", countryCode: "CO", otherIATA: ["TA", "LR", "2K"], otherICAO: ["TAI", "LRC", "GLG"]),
        .init(iata: "CM", icao: "CMP", name: "Copa Airlines", countryCode: "PA"),
        .init(iata: "IB", icao: "IBE", name: "Iberia", countryCode: "ES", otherIATA: ["I2", "YW"], otherICAO: ["IBS", "ANE"]),
        .init(iata: "UX", icao: "AEA", name: "Air Europa", countryCode: "ES"),
        .init(iata: "VY", icao: "VLG", name: "Vueling", countryCode: "ES"),
        .init(iata: "TP", icao: "TAP", name: "TAP Air Portugal", countryCode: "PT"),
        .init(iata: "BA", icao: "BAW", name: "British Airways", countryCode: "GB", otherIATA: ["CJ"], otherICAO: ["CFE"]),
        .init(iata: "VS", icao: "VIR", name: "Virgin Atlantic", countryCode: "GB"),
        .init(iata: "U2", icao: "EZY", name: "easyJet", countryCode: "GB", otherIATA: ["EC", "DS"], otherICAO: ["EJU", "EZS"]),
        .init(iata: "FR", icao: "RYR", name: "Ryanair", countryCode: "IE", otherIATA: ["RK"], otherICAO: ["RUK", "MAY", "LDA"]),
        .init(iata: "EI", icao: "EIN", name: "Aer Lingus", countryCode: "IE"),
        .init(iata: "AF", icao: "AFR", name: "Air France", countryCode: "FR", otherIATA: ["A5"], otherICAO: ["HOP"]),
        .init(iata: "KL", icao: "KLM", name: "KLM", countryCode: "NL", otherIATA: ["WA"], otherICAO: ["KLC"]),
        .init(iata: "LH", icao: "DLH", name: "Lufthansa", countryCode: "DE", otherIATA: ["CL", "VL"], otherICAO: ["CLH", "LHX"]),
        .init(iata: "LX", icao: "SWR", name: "SWISS", countryCode: "CH"),
        .init(iata: "OS", icao: "AUA", name: "Austrian Airlines", countryCode: "AT"),
        .init(iata: "SK", icao: "SAS", name: "SAS", countryCode: "SE", otherIATA: [], otherICAO: ["SZS", "CNO"]),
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
        .init(iata: "AT", icao: "RAM", name: "Royal Air Maroc", countryCode: "MA"),
        .init(iata: "QF", icao: "QFA", name: "Qantas", countryCode: "AU", otherIATA: ["QQ"], otherICAO: ["UTY"]),
        .init(iata: "NZ", icao: "ANZ", name: "Air New Zealand", countryCode: "NZ", otherIATA: [], otherICAO: ["RLK", "NZM"]),
        .init(iata: "W6", icao: "WZZ", name: "Wizz Air", countryCode: "HU", otherIATA: ["W4", "5W"], otherICAO: ["WMT", "WAZ"]),
        .init(iata: "DY", icao: "NOZ", name: "Norwegian", countryCode: "NO", otherIATA: ["D8"], otherICAO: ["NSZ", "IBK"]),
        .init(iata: "EW", icao: "EWG", name: "Eurowings", countryCode: "DE"),
        .init(iata: "DE", icao: "CFG", name: "Condor", countryCode: "DE"),
        .init(iata: "HV", icao: "TRA", name: "Transavia", countryCode: "NL", otherIATA: ["TO"], otherICAO: ["TVF"]),
        .init(iata: "SN", icao: "BEL", name: "Brussels Airlines", countryCode: "BE"),
        .init(iata: "LG", icao: "LGL", name: "Luxair", countryCode: "LU"),
        .init(iata: "LO", icao: "LOT", name: "LOT Polish Airlines", countryCode: "PL"),
        .init(iata: "OU", icao: "CTN", name: "Croatia Airlines", countryCode: "HR"),
        .init(iata: "JU", icao: "ASL", name: "Air Serbia", countryCode: "RS"),
        .init(iata: "PC", icao: "PGT", name: "Pegasus Airlines", countryCode: "TR"),
        .init(iata: "SU", icao: "AFL", name: "Aeroflot", countryCode: "RU"),
        .init(iata: "S7", icao: "SBI", name: "S7 Airlines", countryCode: "RU"),
        .init(iata: "MS", icao: "MSR", name: "EgyptAir", countryCode: "EG"),
        .init(iata: "SA", icao: "SAA", name: "South African Airways", countryCode: "ZA"),
        .init(iata: "SV", icao: "SVA", name: "Saudia", countryCode: "SA"),
        .init(iata: "RJ", icao: "RJA", name: "Royal Jordanian", countryCode: "JO"),
        .init(iata: "WY", icao: "OMA", name: "Oman Air", countryCode: "OM"),
        .init(iata: "FZ", icao: "FDB", name: "flydubai", countryCode: "AE"),
        .init(iata: "AI", icao: "AIC", name: "Air India", countryCode: "IN", otherIATA: ["IX"], otherICAO: ["AXB"]),
        .init(iata: "6E", icao: "IGO", name: "IndiGo", countryCode: "IN"),
        .init(iata: "QP", icao: "AKJ", name: "Akasa Air", countryCode: "IN"),
        .init(iata: "CA", icao: "CCA", name: "Air China", countryCode: "CN"),
        .init(iata: "MU", icao: "CES", name: "China Eastern Airlines", countryCode: "CN"),
        .init(iata: "CZ", icao: "CSN", name: "China Southern Airlines", countryCode: "CN"),
        .init(iata: "BR", icao: "EVA", name: "EVA Air", countryCode: "TW"),
        .init(iata: "CI", icao: "CAL", name: "China Airlines", countryCode: "TW"),
        .init(iata: "OZ", icao: "AAR", name: "Asiana Airlines", countryCode: "KR"),
        .init(iata: "TG", icao: "THA", name: "Thai Airways", countryCode: "TH"),
        .init(iata: "VN", icao: "HVN", name: "Vietnam Airlines", countryCode: "VN"),
        .init(iata: "MH", icao: "MAS", name: "Malaysia Airlines", countryCode: "MY"),
        .init(iata: "GA", icao: "GIA", name: "Garuda Indonesia", countryCode: "ID"),
        .init(iata: "JT", icao: "LNI", name: "Lion Air", countryCode: "ID"),
        .init(iata: "AK", icao: "AXM", name: "AirAsia", countryCode: "MY", otherIATA: ["D7", "FD", "QZ", "Z2"], otherICAO: ["XAX", "AIQ", "AWQ", "APG"]),
        .init(iata: "WS", icao: "WJA", name: "WestJet", countryCode: "CA"),
        .init(iata: "TS", icao: "TSC", name: "Air Transat", countryCode: "CA"),
        .init(iata: "F9", icao: "FFT", name: "Frontier Airlines", countryCode: "US"),
        .init(iata: "NK", icao: "NKS", name: "Spirit Airlines", countryCode: "US"),
        .init(iata: "3M", icao: "SIL", name: "Silver Airways", countryCode: "US"),
        .init(iata: "Y4", icao: "VOI", name: "Volaris", countryCode: "MX"),
        .init(iata: "H2", icao: "SKU", name: "Sky Airline", countryCode: "CL"),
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
        a("SDU", "SBRJ", "Santos Dumont", "Rio de Janeiro", "BR", -22.9105, -43.1631, "America/Sao_Paulo"),
        a("CNF", "SBCF", "Belo Horizonte/Confins Intl", "Belo Horizonte", "BR", -19.6244, -43.9719, "America/Sao_Paulo"),
        a("POA", "SBPA", "Salgado Filho Intl", "Porto Alegre", "BR", -29.9944, -51.1714, "America/Sao_Paulo"),
        a("REC", "SBRF", "Guararapes Intl", "Recife", "BR", -8.1265, -34.9236, "America/Recife"),
        a("SSA", "SBSV", "Salvador Intl", "Salvador", "BR", -12.9086, -38.3225, "America/Bahia"),
        a("FOR", "SBFZ", "Pinto Martins Intl", "Fortaleza", "BR", -3.7763, -38.5326, "America/Fortaleza"),
        a("FLN", "SBFL", "Hercílio Luz Intl", "Florianópolis", "BR", -27.6703, -48.5525, "America/Sao_Paulo"),
        a("CWB", "SBCT", "Afonso Pena Intl", "Curitiba", "BR", -25.5285, -49.1758, "America/Sao_Paulo"),
        a("VCP", "SBKP", "Viracopos Intl", "Campinas", "BR", -23.0074, -47.1345, "America/Sao_Paulo"),
        a("EWR", "KEWR", "Newark Liberty Intl", "Newark", "US", 40.6895, -74.1745, "America/New_York"),
        a("ORY", "LFPO", "Paris Orly", "Paris", "FR", 48.7262, 2.3652, "Europe/Paris"),
        a("LGW", "EGKK", "London Gatwick", "London", "GB", 51.1537, -0.1821, "Europe/London"),
        a("BER", "EDDB", "Berlin Brandenburg", "Berlin", "DE", 52.3667, 13.5033, "Europe/Berlin"),
        a("VIE", "LOWW", "Vienna Intl", "Vienna", "AT", 48.1103, 16.5697, "Europe/Vienna"),
        a("BRU", "EBBR", "Brussels", "Brussels", "BE", 50.9014, 4.4844, "Europe/Brussels"),
        a("CPH", "EKCH", "Copenhagen", "Copenhagen", "DK", 55.6180, 12.6508, "Europe/Copenhagen"),
        a("DUB", "EIDW", "Dublin", "Dublin", "IE", 53.4264, -6.2499, "Europe/Dublin"),
        a("PMI", "LEPA", "Palma de Mallorca", "Palma", "ES", 39.5517, 2.7388, "Europe/Madrid"),
        a("AGP", "LEMG", "Málaga–Costa del Sol", "Málaga", "ES", 36.6749, -4.4991, "Europe/Madrid"),
        a("FAO", "LPFR", "Faro", "Faro", "PT", 37.0144, -7.9659, "Europe/Lisbon"),
        a("MXP", "LIMC", "Milan Malpensa", "Milan", "IT", 45.6306, 8.7281, "Europe/Rome"),
        a("ATH", "LGAV", "Athens Intl Eleftherios Venizelos", "Athens", "GR", 37.9364, 23.9445, "Europe/Athens"),
        a("JTR", "LGSR", "Santorini (Thira) Intl", "Santorini", "GR", 36.3992, 25.4793, "Europe/Athens"),
        a("JMK", "LGMK", "Mykonos Island National", "Mykonos", "GR", 37.4351, 25.3481, "Europe/Athens"),
        a("HER", "LGIR", "Heraklion Intl", "Heraklion", "GR", 35.3397, 25.1803, "Europe/Athens"),
        a("CMN", "GMMN", "Mohammed V Intl", "Casablanca", "MA", 33.3675, -7.5899, "Africa/Casablanca"),
        a("RAK", "GMMX", "Marrakesh Menara", "Marrakesh", "MA", 31.6069, -8.0363, "Africa/Casablanca"),
        a("ICN", "RKSI", "Incheon Intl", "Seoul", "KR", 37.4602, 126.4407, "Asia/Seoul"),
        a("HKG", "VHHH", "Hong Kong Intl", "Hong Kong", "HK", 22.3080, 113.9185, "Asia/Hong_Kong"),
        a("BKK", "VTBS", "Suvarnabhumi", "Bangkok", "TH", 13.6900, 100.7501, "Asia/Bangkok"),
        a("JNB", "FAOR", "O. R. Tambo Intl", "Johannesburg", "ZA", -26.1337, 28.2420, "Africa/Johannesburg"),
        a("YVR", "CYVR", "Vancouver Intl", "Vancouver", "CA", 49.1967, -123.1815, "America/Vancouver"),
    ]

    private static func a(_ iata: String, _ icao: String, _ name: String, _ city: String, _ cc: String,
                          _ lat: Double, _ lon: Double, _ tz: String) -> AirportInfo {
        AirportInfo(iata: iata, icao: icao, name: name, city: city, countryCode: cc,
                    latitude: lat, longitude: lon, timeZoneID: tz)
    }

    /// The brand for any of its IATA or ICAO codes ("JJ" → LATAM).
    static func airline(iata code: String) -> AirlineEntry? {
        let c = code.uppercased()
        return airlines.first { $0.allIATA.contains(c) || $0.allICAO.contains(c) }
    }

    /// The code whose logo and stats represent the brand ("JJ" → "LA").
    static func brandCode(for code: String) -> String {
        airline(iata: code)?.iata ?? code.uppercased()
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

        var rankedAirlines: [(entry: AirlineEntry, rank: Int)] = []
        for entry in airlines {
            let isCode = entry.allIATA.contains(upper) || entry.allICAO.contains(upper)
            if let r = rank(code: isCode, name: entry.name) { rankedAirlines.append((entry, r)) }
        }
        rankedAirlines.sort { $0.rank != $1.rank ? $0.rank < $1.rank : $0.entry.name < $1.entry.name }
        results.airlines = rankedAirlines.map(\.entry)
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
