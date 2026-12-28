//
//  PassportView.swift
//  Contrail
//
//  The Passport tab: this year's passport, the passport card, delays and the
//  most flown aircraft, each opening its full report, then past flights.
//

import SwiftUI
import SwiftData

struct PassportView: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \TrackedFlight.departureDate, order: .reverse) private var flights: [TrackedFlight]
    @AppStorage(SettingsKeys.isPro) private var isPro = false
    @State private var year: Int? = nil
    @State private var report: PassportReport?
    @State private var reportYear: Int?

    private var past: [TrackedFlight] { flights.filter { $0.isPast() } }
    private var thisYear: Int { Calendar.current.component(.year, from: .now) }

    var body: some View {
        let past = past
        let years = FlightStats.years(in: past.map(\.snapshot))
        let filtered = year.map { y in past.filter { Calendar.current.component(.year, from: $0.departureDate) == y } } ?? past
        let stats = PassportStats(snapshots: filtered.map(\.snapshot))
        let hasThisYear = past.contains { Calendar.current.component(.year, from: $0.departureDate) == thisYear }

        NavigationStack(path: Bindable(appState).passportPath) {
            ScrollViewReader { proxy in
            ScrollView {
                if past.isEmpty {
                    ContentUnavailableView("No Flights Yet", image: "passport",
                                           description: Text("Flights you take appear in your passport after they land."))
                        .padding(.top, 60)
                } else {
                    VStack(spacing: 14) {
                        YearPills(years: years, selection: $year, tint: .primary, selectedFill: Color(.tertiarySystemFill))
                            .padding(.bottom, 6)
                        if hasThisYear, year == nil || year == thisYear {
                            YearPassportCard(year: thisYear,
                                             onShare: { sharePassport(year: thisYear) },
                                             onReplay: { open(.passport, year: thisYear) })
                        }
                        PassportCard(stats: stats, year: year,
                                     onShare: { sharePassport(year: year) },
                                     onOpen: { open(.passport, year: year) })
                        DelayCard(stats: stats,
                                  onShare: { Sharer.share(DelayHero(stats: stats, year: year).background(PassportPalette.red)) },
                                  onOpen: { open(.delays, year: year) })
                            .id("delays")
                        if let top = stats.aircraft.first {
                            AircraftCard(top: top, onOpen: { open(.aircraft, year: year) })
                        }
                        if !isPro { ProStatsCard { appState.showingSettings = true } }
                        pastFlights(filtered)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
            .modifier(DebugScrollTarget(proxy: proxy))
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                TabHeader(title: "Passport") {
                    HeaderIconButton(symbol: "square.and.arrow.up", label: "Share passport") { sharePassport(year: year) }
                    HeaderIconButton(symbol: "person.crop.circle", label: "Profile and settings") { appState.showingSettings = true }
                }
                .background(Color(.systemBackground))
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { FlightDestination(key: $0) }
            .navigationDestination(for: SearchRoute.self) { route in
                switch route {
                case .flight(let number): FlightLookupView(number: number)
                case .airport(let code): AirportView(code: code)
                case .route: RouteSearchView()
                }
            }
            #if DEBUG
            // `-openReport passport|delays|aircraft` opens a report on launch.
            .onAppear {
                let args = CommandLine.arguments
                if let i = args.firstIndex(of: "-openReport"), i + 1 < args.count, let r = PassportReport(rawValue: args[i + 1]) {
                    open(r, year: nil)
                }
            }
            #endif
            .fullScreenCover(item: $report) { r in
                switch r {
                case .passport: PassportDetailView(flights: past, year: reportYear)
                case .delays: DelayReportView(flights: past, year: reportYear)
                case .aircraft: AircraftStatsView(flights: past, year: reportYear)
                }
            }
        }
    }

    private func open(_ r: PassportReport, year: Int?) {
        reportYear = year
        report = r
    }

    private func sharePassport(year: Int?) {
        let list = year.map { y in past.filter { Calendar.current.component(.year, from: $0.departureDate) == y } } ?? past
        Sharer.share(PassportPage(stats: PassportStats(snapshots: list.map(\.snapshot)), year: year, showsMap: true)
            .background(PassportPalette.purple))
    }

    private func pastFlights(_ list: [TrackedFlight]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Past Flights").id("past").font(.title2.weight(.bold)).padding(.top, 24).padding(.bottom, 8)
            ForEach(list, id: \.key) { flight in
                NavigationLink(value: flight.key) {
                    FlightRow(flight: flight).padding(.vertical, 10).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider()
            }
        }
    }
}

// MARK: - Cards

/// "Your 2026 Passport": share or replay this year's passport.
private struct YearPassportCard: View {
    let year: Int
    let onShare: () -> Void
    let onReplay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your \(String(year)) Passport").font(.title3.weight(.bold))
            Text("See your map, your miles, and share your pages.")
                .font(.subheadline).foregroundStyle(Color(red: 0.32, green: 0.4, blue: 0.5))
                .padding(.trailing, 120)
            HStack(spacing: 14) {
                Button(action: onShare) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.white.opacity(0.85), in: Capsule())
                        .fixedSize()
                }
                Button(action: onReplay) { Label("Replay", systemImage: "arrow.counterclockwise").font(.headline).fixedSize() }
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .foregroundStyle(Color(red: 0.08, green: 0.12, blue: 0.2))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        // The drawing sits behind the text so it never widens the card.
        .background(alignment: .trailing) {
            PassportBook(year: year).frame(width: 128, height: 120).scaleEffect(0.88).padding(.trailing, 4)
        }
        .background(
            LinearGradient(colors: [Color(red: 0.8, green: 0.9, blue: 1), Color(red: 0.55, green: 0.75, blue: 0.97)],
                           startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// Small drawing of an open passport.
private struct PassportBook: View {
    let year: Int
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(PassportPalette.navy)
                .overlay {
                    VStack(spacing: 8) {
                        Text("PASSPORT").font(.system(size: 13, weight: .semibold, design: .serif)).foregroundStyle(PassportPalette.gold)
                        ZStack {
                            Image(systemName: "globe").font(.system(size: 24, weight: .ultraLight))
                            Image(systemName: "airplane").font(.system(size: 18, weight: .bold)).rotationEffect(.degrees(-30))
                        }
                        .foregroundStyle(PassportPalette.gold)
                        Text(String(year)).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                        EPassportSymbol().fill(PassportPalette.gold).frame(width: 14, height: 8)
                    }
                }
                .frame(width: 78, height: 104)
                .offset(x: 26)
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.white)
                .overlay {
                    VStack(alignment: .leading, spacing: 4) {
                        WorldMapView(flights: [], land: Color(red: 0.82, green: 0.84, blue: 0.92)).frame(height: 30)
                        Text("\(String(year)) PASSPORT").font(.system(size: 7, weight: .bold)).foregroundStyle(PassportPalette.navy)
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(Color(white: 0.85)).frame(height: 3)
                        }
                    }
                    .padding(8)
                }
                .frame(width: 80, height: 98)
                .rotationEffect(.degrees(-6))
                .offset(x: -30, y: 6)
                .shadow(color: .black.opacity(0.2), radius: 6, y: 4)
        }
    }
}

/// "ALL-TIME CONTRAIL PASSPORT" card.
private struct PassportCard: View {
    let stats: PassportStats
    let year: Int?
    let onShare: () -> Void
    let onOpen: () -> Void
    @AppStorage(SettingsKeys.units) private var units: DistanceUnit = .miles

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(year.map(String.init) ?? "ALL-TIME") CONTRAIL PASSPORT").font(.system(size: 21, weight: .medium).width(.condensed))
                        .tracking(1).lineLimit(1).minimumScaleFactor(0.5)
                    PassportKindLine(font: PassportType.kind).foregroundStyle(PassportType.lavender)
                }
                Spacer()
                Button(action: onShare) { Image(systemName: "square.and.arrow.up").font(.title3) }
                    .buttonStyle(.plain).accessibilityLabel("Share passport")
            }
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 16) {
                    figure("FLIGHTS", PassportNumber(value: "\(stats.flightCount)", size: 30),
                           sub: stats.longHaul > 0 ? "\(stats.longHaul) long haul" : nil)
                    figure("DISTANCE", PassportNumber(distance: units.format(km: stats.distanceKm), size: 30),
                           sub: "\(PassportFormat.multiple(stats.timesAroundEarth))x around the world")
                }
                HStack(alignment: .top, spacing: 16) {
                    figure("FLIGHT TIME", PassportNumber(seconds: stats.flightSeconds, size: 30), sub: nil)
                    HStack(alignment: .top, spacing: 12) {
                        figure("AIRPORTS", PassportNumber(value: "\(stats.airports.count)", size: 30), sub: nil)
                        figure("AIRLINES", PassportNumber(value: "\(stats.airlines.count)", size: 30), sub: nil)
                    }
                }
            }
            CardLink(title: "All Flight Stats", fill: Color.white.opacity(0.12), action: onOpen)
        }
        .foregroundStyle(.white)
        .padding(22)
        .background(
            LinearGradient(colors: [PassportPalette.purpleDeep, Color(red: 0.12, green: 0.22, blue: 0.55)],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .holographic(intensity: 0.8, cornerRadius: 24)
    }

    private func figure(_ title: String, _ value: PassportNumber, sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(PassportType.label).tracking(1).foregroundStyle(PassportType.lavender).lineLimit(1).minimumScaleFactor(0.5)
            value
            if let sub { Text(sub).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.7) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "17 minutes lost from delays" card.
private struct DelayCard: View {
    let stats: PassportStats
    let onShare: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text("\(stats.minutesLost)").font(.system(size: 69, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.5)
                Spacer()
                Button(action: onShare) { Image(systemName: "square.and.arrow.up").font(.title3) }
                    .buttonStyle(.plain).accessibilityLabel("Share delays")
            }
            Text("minute\(stats.minutesLost == 1 ? "" : "s") lost from delays").font(.title3.weight(.bold))
            Text(stats.delayedCount > 0 ? "Delayed flights averaged \(PassportFormat.minutes(stats.averageDelay)) late" : "No delayed arrivals")
                .font(.body).foregroundStyle(.white.opacity(0.6))
            CardLink(title: "All Delay Stats", fill: Color.white.opacity(0.12), action: onOpen).padding(.top, 18)
        }
        .foregroundStyle(.white)
        .padding(22)
        .background(
            LinearGradient(colors: [Color(red: 0.6, green: 0.12, blue: 0.1), Color(red: 0.3, green: 0.05, blue: 0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
    }
}

/// "Most flown aircraft" card.
private struct AircraftCard: View {
    let top: PassportStats.Item
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Most flown aircraft").font(.title3.weight(.semibold))
            Text(AircraftModels.shortName(top.key)).font(.system(size: 46, weight: .medium)).lineLimit(1).minimumScaleFactor(0.5)
            Text("\(top.count) flight\(top.count == 1 ? "" : "s")").font(.title3).foregroundStyle(PassportPalette.navy.opacity(0.7))
            PlaneSide(model: top.key, airline: top.label)
                .frame(height: 100)
                .padding(.vertical, 10)
            CardLink(title: "All Aircraft Stats", fill: PassportPalette.navy.opacity(0.12), action: onOpen)
        }
        .foregroundStyle(PassportPalette.navy)
        .padding(22)
        .background(
            LinearGradient(colors: [Color(red: 0.82, green: 0.82, blue: 0.97), Color(red: 0.7, green: 0.8, blue: 0.95)],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .environment(\.colorScheme, .light)
    }
}

/// "PRO · Complete Your Map & Stats".
private struct ProStatsCard: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    ProTag()
                    Text("Complete Your Map & Stats").font(.body.weight(.semibold)).foregroundStyle(.purple)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.purple)
                }
                Text("Import your past flights to fill in your passport.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(18)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.purple.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

/// Wide "All … Stats ›" button at the foot of a card.
private struct CardLink: View {
    let title: String
    let fill: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).font(.body.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right").font(.body)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
