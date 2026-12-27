//
//  AirlineContacts.swift
//  Contrail
//
//  Generated from Wikidata (CC0) on 2026-12-27: X and Instagram accounts,
//  a phone number when its country code matches the airline, website and
//  radio callsign. Regenerate rather than hand-edit.
//

import Foundation

struct AirlineContacts {
    let x: String?
    let instagram: String?
    let phone: String?
    let website: String?
    let callsign: String?
    let wikidata: String

    static func forAirline(_ iata: String) -> AirlineContacts? { all[iata.uppercased()] }

    static let all: [String: AirlineContacts] = [
        "3M": .init(x: nil, instagram: nil, phone: nil, website: "https://silverairways.com", callsign: "SILVER WINGS", wikidata: "Q1554309"),
        "6E": .init(x: "IndiGo6E", instagram: "indigo.6e", phone: nil, website: "https://www.goindigo.in", callsign: "IFLY", wikidata: "Q1057110"),
        "A3": .init(x: "aegeanairlines", instagram: "aegeanairlines", phone: nil, website: "http://www.aegeanair.com", callsign: "AEGEAN", wikidata: "Q380580"),
        "AA": .init(x: "AmericanAir", instagram: "americanair", phone: nil, website: "https://www.aa.com", callsign: "AMERICAN", wikidata: "Q32396"),
        "AC": .init(x: "AirCanada", instagram: "aircanada", phone: "+1-888-247-2262", website: "https://www.aircanada.com", callsign: "AIR CANADA", wikidata: "Q185339"),
        "AD": .init(x: "azulinhasaereas", instagram: "azulinhasaereas", phone: nil, website: "http://www.voeazul.com.br/", callsign: "AZUL", wikidata: "Q794272"),
        "AF": .init(x: "airfrance", instagram: "airfrance", phone: nil, website: "https://www.airfrance.com/", callsign: "AIRFRANS", wikidata: "Q131005"),
        "AI": .init(x: "airindia", instagram: "air.india.insta", phone: nil, website: "https://www.airindia.com", callsign: "AIRINDIA", wikidata: "Q69906"),
        "AK": .init(x: "AirAsia", instagram: "airasia", phone: nil, website: "http://www.airasia.com/", callsign: "ASIAN EXPRESS", wikidata: "Q406643"),
        "AM": .init(x: "aeromexico", instagram: "aeromexico", phone: "+52-55-5133-4000", website: "https://aeromexico.com/", callsign: "AEROMEXICO", wikidata: "Q381563"),
        "AR": .init(x: "Aerolineas_AR", instagram: "aerolineas_argentinas", phone: nil, website: "https://www.aerolineas.com.ar/en-us", callsign: "ARGENTINA", wikidata: "Q83535"),
        "AS": .init(x: "AlaskaAir", instagram: "alaskaair", phone: nil, website: "https://www.alaskaair.com", callsign: "ALASKA", wikidata: "Q822614"),
        "AT": .init(x: "RAM_Maroc", instagram: "royalairmaroc", phone: nil, website: "http://www.royalairmaroc.com", callsign: "ROYAL AIR MAROC", wikidata: "Q866103"),
        "AV": .init(x: nil, instagram: "avianca", phone: nil, website: "https://www.avianca.com", callsign: "AVIANCA", wikidata: "Q308911"),
        "AY": .init(x: "finnair", instagram: "feelfinnair", phone: nil, website: "https://www.finnair.com/", callsign: "FINNAIR", wikidata: "Q201821"),
        "AZ": .init(x: "ITAAirways", instagram: "itaairways", phone: nil, website: "https://www.ita-airways.com/", callsign: "ITARROW", wikidata: "Q108251249"),
        "B6": .init(x: "JetBlue", instagram: "jetblue", phone: nil, website: "https://www.jetblue.com/", callsign: "JETBLUE", wikidata: "Q161086"),
        "BA": .init(x: "British_Airways", instagram: "british_airways", phone: nil, website: "https://britishairways.com/", callsign: "SPEEDBIRD", wikidata: "Q8766"),
        "BR": .init(x: nil, instagram: "evaairways", phone: nil, website: "https://www.evaair.com/", callsign: "EVA", wikidata: "Q715113"),
        "CA": .init(x: "airchina", instagram: "airchinalimited", phone: nil, website: "http://www.airchina.com/", callsign: "AIR CHINA", wikidata: "Q51747"),
        "CI": .init(x: nil, instagram: nil, phone: nil, website: "https://www.china-airlines.com", callsign: "DYNASTY", wikidata: "Q51756"),
        "CM": .init(x: "CopaAirlines", instagram: "copaairlines", phone: nil, website: "https://www.copaair.com", callsign: "COPA", wikidata: "Q849404"),
        "CX": .init(x: "cathaypacific", instagram: "cathaypacific", phone: nil, website: "https://www.cathaypacific.com", callsign: "CATHAY", wikidata: "Q32141"),
        "CZ": .init(x: "CSAIRGlobal", instagram: "china_southern", phone: nil, website: "http://www.csair.com/", callsign: "CHINA SOUTHERN", wikidata: "Q291090"),
        "DE": .init(x: "condor", instagram: "condorairlines", phone: nil, website: "https://www.condor.com", callsign: "CONDOR", wikidata: "Q312517"),
        "DL": .init(x: "Delta", instagram: "delta", phone: nil, website: "https://www.delta.com/", callsign: "DELTA", wikidata: "Q188920"),
        "DY": .init(x: "Fly_Norwegian", instagram: "flynorwegian", phone: nil, website: "https://www.norwegian.no/", callsign: "REDNOSE", wikidata: "Q215392"),
        "EI": .init(x: "AerLingus", instagram: "aerlingus", phone: nil, website: "https://www.aerlingus.com", callsign: "SHAMROCK", wikidata: "Q83716"),
        "EK": .init(x: "emirates", instagram: "emirates", phone: nil, website: "https://www.emirates.com/", callsign: "EMIRATES", wikidata: "Q180432"),
        "ET": .init(x: "flyethiopian", instagram: "fly.ethiopian", phone: nil, website: "https://www.ethiopianairlines.com", callsign: "ETHIOPIAN", wikidata: "Q245233"),
        "EW": .init(x: "eurowings", instagram: "eurowings", phone: nil, website: "https://www.eurowings.com/", callsign: "EUROWINGS", wikidata: "Q168836"),
        "EY": .init(x: "etihad", instagram: "etihadairways", phone: nil, website: "https://www.etihad.com/", callsign: "ETIHAD", wikidata: "Q212304"),
        "F9": .init(x: "FlyFrontier", instagram: "flyfrontier", phone: "+1-801-401-9000", website: "https://www.flyfrontier.com/", callsign: "FRONTIER FLIGHT", wikidata: "Q1139541"),
        "FR": .init(x: "Ryanair", instagram: "ryanair", phone: nil, website: "https://www.ryanair.com/", callsign: "RYANAIR", wikidata: "Q170614"),
        "FZ": .init(x: nil, instagram: nil, phone: nil, website: "https://www.flydubai.com/", callsign: "SKY DUBAI", wikidata: "Q1048495"),
        "G3": .init(x: "VoeGOLoficial", instagram: "voegoloficial", phone: nil, website: "http://www.voegol.com.br", callsign: "GOL", wikidata: "Q691637"),
        "GA": .init(x: "IndonesiaGaruda", instagram: "garuda.indonesia", phone: nil, website: "https://www.garuda-indonesia.com/", callsign: "INDONESIA", wikidata: "Q512468"),
        "H2": .init(x: nil, instagram: nil, phone: nil, website: "http://www.skyairline.com", callsign: "AEROSKY", wikidata: "Q1427299"),
        "HV": .init(x: "transavia", instagram: "transavia", phone: nil, website: "http://www.transavia.com", callsign: "TRANSAVIA", wikidata: "Q246952"),
        "IB": .init(x: "Iberia", instagram: "iberia", phone: nil, website: "https://www.iberia.com/", callsign: "IBERIA", wikidata: "Q187972"),
        "JL": .init(x: "JAL_flight_info", instagram: "japanairlines_jal", phone: nil, website: "https://www.jal.co.jp/jp/", callsign: "JAPAN AIR", wikidata: "Q213140"),
        "JT": .init(x: nil, instagram: "lionairgroup", phone: nil, website: "http://www.lionair.co.id/", callsign: "LION INTER", wikidata: "Q1056794"),
        "JU": .init(x: "airserbia", instagram: "airserbia", phone: nil, website: "https://www.airserbia.com/", callsign: "AIR SERBIA", wikidata: "Q460373"),
        "KE": .init(x: "KoreanAir", instagram: "koreanair", phone: nil, website: "https://www.koreanair.com/", callsign: "KOREAN AIR", wikidata: "Q213147"),
        "KL": .init(x: "KLM", instagram: "klm", phone: nil, website: "https://www.klm.com", callsign: "KLM", wikidata: "Q181912"),
        "LA": .init(x: nil, instagram: "latamairlines", phone: nil, website: "http://www.latam.com/", callsign: "LAN CHILE", wikidata: "Q649178"),
        "LG": .init(x: nil, instagram: "luxairairlines", phone: nil, website: "http://www.luxair.lu/", callsign: "LUXAIR", wikidata: "Q726813"),
        "LH": .init(x: "Lufthansa_DE", instagram: "lufthansa", phone: nil, website: "https://lufthansa.com", callsign: "LUFTHANSA", wikidata: "Q9325"),
        "LO": .init(x: nil, instagram: "flylot", phone: nil, website: "https://www.lot.com", callsign: "POLLOT", wikidata: "Q204268"),
        "LX": .init(x: "FlySWISS", instagram: "flyswiss", phone: "+41-61-5820000", website: "https://www.swiss.com", callsign: "SWISS", wikidata: "Q156776"),
        "MH": .init(x: "mas", instagram: "malaysiaairlines", phone: nil, website: "https://www.malaysiaairlines.com/", callsign: "MALAYSIAN", wikidata: "Q308952"),
        "MS": .init(x: "EGYPTAIR", instagram: "egyptair", phone: nil, website: "https://www.egyptair.com/", callsign: "EGYPTAIR", wikidata: "Q374740"),
        "MU": .init(x: "ceairlines", instagram: "china_eastern_airlines", phone: nil, website: "http://global.ceair.com", callsign: "CHINA EASTERN", wikidata: "Q291796"),
        "NH": .init(x: "FlyANA_official", instagram: "ana.japan", phone: nil, website: "https://www.ana.co.jp", callsign: "ALL NIPPON", wikidata: "Q204284"),
        "NZ": .init(x: "FlyAirNZ", instagram: "airnz", phone: nil, website: "https://www.airnewzealand.com", callsign: "NEW ZEALAND", wikidata: "Q204296"),
        "OS": .init(x: "_austrian", instagram: "austrianairlines", phone: nil, website: "https://www.austrian.com/", callsign: "AUSTRIAN", wikidata: "Q781770"),
        "OU": .init(x: "croatiaairlines", instagram: "croatia.airlines", phone: nil, website: "https://www.croatiaairlines.com/", callsign: "CROATIA", wikidata: "Q308974"),
        "OZ": .init(x: "Flyasiana", instagram: "asianaairlines", phone: nil, website: "https://www.flyasiana.com", callsign: "ASIANA", wikidata: "Q211165"),
        "PC": .init(x: "flymepegasus", instagram: "pegasusairlines", phone: nil, website: "https://www.flypgs.com/", callsign: "SUNTURK", wikidata: "Q1100424"),
        "QF": .init(x: "Qantas", instagram: "qantas", phone: nil, website: "https://www.qantas.com", callsign: "QANTAS", wikidata: "Q32491"),
        "QP": .init(x: nil, instagram: nil, phone: nil, website: "http://akasaair.com/", callsign: nil, wikidata: "Q109536115"),
        "QR": .init(x: "qatarairways", instagram: "qatarairways", phone: nil, website: "https://www.qatarairways.com/", callsign: "QATARI", wikidata: "Q208033"),
        "RJ": .init(x: "RoyalJordanian", instagram: "royaljordanianairlines", phone: nil, website: "http://www.rj.com", callsign: "JORDANIAN", wikidata: "Q824225"),
        "S7": .init(x: nil, instagram: "s7airlines", phone: nil, website: "https://www.s7.ru/", callsign: "SIBERIAN AIRLINES", wikidata: "Q740844"),
        "SA": .init(x: "flysaa", instagram: "flysaa", phone: nil, website: "https://www.flysaa.com", callsign: "SPRINGBOK", wikidata: "Q223763"),
        "SK": .init(x: "SAS", instagram: "flysas", phone: nil, website: "https://www.sas.se/", callsign: "SCANDINAVIAN", wikidata: "Q187854"),
        "SN": .init(x: "FlyingBrussels", instagram: "flyingbrussels", phone: nil, website: "https://www.brusselsairlines.com", callsign: "BEELINE", wikidata: "Q153571"),
        "SQ": .init(x: "SingaporeAir", instagram: "singaporeairid", phone: "+65-6223-8888", website: "https://www.singaporeair.com/", callsign: "SINGAPORE", wikidata: "Q32245"),
        "SU": .init(x: "aeroflot", instagram: "aeroflot", phone: nil, website: "https://aeroflot.com", callsign: "AEROFLOT", wikidata: "Q58707"),
        "SV": .init(x: "Saudia_Care", instagram: "saudi_airlines", phone: nil, website: "https://www.saudia.com/", callsign: "SAUDIA", wikidata: "Q541179"),
        "TG": .init(x: "ThaiAirways", instagram: "thaiairways", phone: nil, website: "http://www.thaiairways.com", callsign: "THAI", wikidata: "Q188710"),
        "TK": .init(x: "TurkishAirlines", instagram: "turkishairlines", phone: nil, website: "https://www.turkishairlines.com/", callsign: "TURKISH", wikidata: "Q4548"),
        "TP": .init(x: "tapairportugal", instagram: "tapairportugal", phone: nil, website: "https://www.flytap.com/", callsign: "AIR PORTUGAL", wikidata: "Q208232"),
        "TS": .init(x: "airtransat", instagram: "airtransat", phone: nil, website: "https://www.airtransat.com/en-CA/home", callsign: "AIR TRANSAT", wikidata: "Q407869"),
        "U2": .init(x: "easyJet", instagram: "easyjet", phone: nil, website: "https://easyjet.com", callsign: "EASY", wikidata: "Q191551"),
        "UA": .init(x: "united", instagram: "united", phone: "+1-800-864-8331", website: "https://www.united.com", callsign: "UNITED", wikidata: "Q174769"),
        "UX": .init(x: "aireuropa", instagram: "aireuropa", phone: nil, website: "https://www.aireuropa.com/us/en/home", callsign: "EUROPA", wikidata: "Q332980"),
        "VN": .init(x: nil, instagram: "vietnamairlines", phone: nil, website: "http://www.vietnamairlines.com/", callsign: "VIETNAM AIRLINES", wikidata: "Q174386"),
        "VS": .init(x: "VirginAtlantic", instagram: "virginatlantic", phone: nil, website: "https://www.virginatlantic.com/", callsign: "VIRGIN", wikidata: "Q32277"),
        "VY": .init(x: "vueling", instagram: "vueling", phone: "+34 930 400 050", website: "https://www.vueling.com", callsign: "VUELING", wikidata: "Q646741"),
        "W6": .init(x: "wizzair", instagram: "wizzair", phone: nil, website: "https://wizzair.com", callsign: "WIZZ AIR", wikidata: "Q335147"),
        "WN": .init(x: "SouthwestAir", instagram: "southwestair", phone: "+1-800-435-9792", website: "https://www.southwest.com/", callsign: "SOUTHWEST", wikidata: "Q503308"),
        "WS": .init(x: "westjet", instagram: "westjet", phone: "+1-888-937-8538", website: "https://www.westjet.com/en-ca", callsign: "WESTJET", wikidata: "Q1059770"),
        "WY": .init(x: "omanair", instagram: "omanairofficial", phone: nil, website: "http://www.omanair.com", callsign: "OMAN AIR", wikidata: "Q860379"),
        "Y4": .init(x: "flyvolaris", instagram: "viajavolaris", phone: nil, website: "http://www.volaris.com", callsign: "VOLARIS", wikidata: "Q431757"),
    ]
}
