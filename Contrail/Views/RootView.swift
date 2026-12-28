//
//  RootView.swift
//  Contrail
//
//  A full-screen map with a sheet floating over it. The sheet holds a native
//  TabView: My Flights, Passport and Search. On iOS 26+ the sheet and tab bar
//  are Liquid Glass, Search is the separate round glass button, and a live
//  flight rides above the tab bar as an accessory.
//

import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        @Bindable var appState = appState

        FlightMapView(flights: appState.airport == nil ? mapFlights : [], airport: appState.airport,
                      onCenterChange: { appState.mapCenter = .init(latitude: $0.latitude, longitude: $0.longitude) },
                      onTower: { appState.showingAirportFinder = true },
                      onWeather: { appState.showingWeatherLayers = true })
            .ignoresSafeArea()
            .sheet(isPresented: .constant(true)) {
                ZStack {
                    tabs
                    if let airport = appState.airport {
                        AirportScreen(airport: airport)
                            .id(airport.code)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .background {
                    Color.clear.sheet(isPresented: $appState.showingAirportFinder) {
                        AirportFinder(center: appState.mapCenter) { appState.openAirport($0) }
                    }
                    Color.clear.sheet(isPresented: $appState.showingWeatherLayers) { WeatherLayersSheet() }
                }
                    .presentationDetents([AppState.peekDetent, .medium, .large], selection: $appState.detent)
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationDragIndicator(.visible)
                    .modifier(DarkSheetBackground(isDark: colorScheme == .dark))
                    .interactiveDismissDisabled()
                    .sheet(isPresented: $appState.showingSettings) { SettingsView() }
            }
            #if DEBUG
            .onAppear(perform: applyDebugArguments)
            #endif
            .task(id: scenePhase) {
                if scenePhase == .background { ContrailApp.scheduleBackgroundRefresh() }
                guard scenePhase == .active else { return }
                if !flights.isEmpty { await FlightAlerts.requestPermission() }
                await LiveActivities.sync(flights)
                for f in flights where !f.isPast() { FlightAlerts.scheduleReminders(for: f) }
                // Schedules and gates (AeroDataBox) every 30 s within each flight's
                // own interval; the live position (adsb.lol) every 10 s while flying.
                var tick = 0
                while !Task.isCancelled {
                    if tick % 3 == 0 { await FlightRefresher.refreshAll(flights) }
                    await LiveTracker.shared.poll(flights)
                    tick += 1
                    try? await Task.sleep(for: .seconds(10))
                }
            }
    }

    @ViewBuilder
    private var tabs: some View {
        @Bindable var appState = appState
        if #available(iOS 18.0, *) {
            TabView(selection: $appState.selectedTab) {
                Tab("My Flights", systemImage: "airplane", value: AppTab.flights) { MyFlightsView() }
                Tab("Passport", image: "passport", value: AppTab.passport) { PassportView() }
                Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) { SearchFlightsView() }
            }
            .modifier(LiquidGlassTabBar(liveFlight: liveFlight) { appState.open($0) })
        } else {
            TabView(selection: $appState.selectedTab) {
                MyFlightsView().tabItem { Label("My Flights", systemImage: "airplane") }.tag(AppTab.flights)
                PassportView().tabItem { Label("Passport", image: "passport") }.tag(AppTab.passport)
                SearchFlightsView().tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(AppTab.search)
            }
        }
    }

    /// What the map behind the sheet shows: the open flight, else the tab's flights.
    private var mapFlights: [TrackedFlight] {
        if let key = appState.focusedKey, let flight = flights.first(where: { $0.key == key }) { return [flight] }
        switch appState.selectedTab {
        case .passport: return flights.filter { $0.isPast() }
        case .flights, .search: return flights.filter { !$0.isPast() }
        }
    }

    /// The flight to surface above the tab bar: airborne first, else the next one leaving soon.
    private var liveFlight: TrackedFlight? {
        let current = flights.filter { $0.isCurrent() }
        return current.first { $0.snapshot.status.isAirborne } ?? current.first
    }

    #if DEBUG
    private func applyDebugArguments() {
        let args = CommandLine.arguments
        if args.contains("-passport") { appState.selectedTab = .passport }
        if args.contains("-large") { appState.detent = .large }
        if args.contains("-openSearch") { appState.selectedTab = .search }
        if args.contains("-openFirst"), let key = flights.first(where: { !$0.isPast() })?.key { appState.open(key) }
        if let i = args.firstIndex(of: "-openFlight"), i + 1 < args.count,
           let key = flights.first(where: { $0.flightNumber == args[i + 1] })?.key { appState.open(key) }
    }
    #endif
}

/// In dark mode the glass sheet lets the bright satellite map through, so the
/// sheet gets a solid black background instead. Light mode keeps
/// the system glass.
private struct DarkSheetBackground: ViewModifier {
    let isDark: Bool

    func body(content: Content) -> some View {
        if isDark {
            content
                .presentationBackground(Color.black)
        } else {
            content
        }
    }
}

/// iOS 26 tab bar behaviors, applied only where available.
private struct LiquidGlassTabBar: ViewModifier {
    let liveFlight: TrackedFlight?
    let open: (String) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory(isEnabled: liveFlight != nil) {
                    if let liveFlight { LiveFlightAccessory(flight: liveFlight) { open(liveFlight.key) } }
                }
        } else if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}

/// Compact "now flying" strip shown above the tab bar.
private struct LiveFlightAccessory: View {
    let flight: TrackedFlight
    let action: () -> Void

    var body: some View {
        let s = flight.snapshot
        Button(action: action) {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                HStack(spacing: 10) {
                    ThemedPlane(size: 24, heading: s.status.isAirborne ? 90 : 45)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(FlightNumber.display(s.number))  \(s.departure.airport.code) → \(s.arrival.airport.code)")
                            .font(.subheadline.weight(.semibold))
                        Text(s.status.isAirborne
                             ? "Lands \(Fmt.relative(s.arrival.best, now: ctx.date))"
                             : "Departs \(Fmt.relative(s.departure.best, now: ctx.date))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if s.status.isAirborne {
                        Gauge(value: s.progress(at: ctx.date)) { EmptyView() }
                            .gaugeStyle(.accessoryCircularCapacity)
                            .tint(Tone.status(s).color)
                            .scaleEffect(0.55)
                            .frame(width: 30, height: 30)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open live flight")
    }
}

#Preview {
    RootView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
