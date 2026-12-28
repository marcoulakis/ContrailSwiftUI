//
//  ContrailApp.swift
//  Contrail
//

import SwiftUI
import SwiftData
import BackgroundTasks
import UserNotifications

@main
struct ContrailApp: App {
    @State private var appState = AppState()
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: TrackedFlight.self)
        } catch {
            fatalError("Could not open the flight store: \(error)")
        }
        #if DEBUG
        // `-seedDemo` (scheme launch argument) fills an empty store with simulated flights.
        if CommandLine.arguments.contains("-seedDemo") {
            Self.seedDemo(container.mainContext)
        }
        // `-seedHistory` adds simulated past flights for the Passport.
        if CommandLine.arguments.contains("-seedHistory") {
            PreviewData.insertSampleHistory(into: container.mainContext)
        }
        // `-importCSV <path>` imports a CSV file (simulator testing).
        if let i = CommandLine.arguments.firstIndex(of: "-importCSV"), i + 1 < CommandLine.arguments.count,
           let text = try? String(contentsOfFile: CommandLine.arguments[i + 1], encoding: .utf8),
           let parsed = try? FlightCSV.parse(text) {
            FlightImporter.insert(parsed.entries, into: container.mainContext)
        }
        #endif
    }

    static let refreshTaskID = "com.marcoulakis.contrail.refresh"
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .onAppear { delegate.appState = appState }
                .onOpenURL { url in
                    // contrail://flight/<key> from the Live Activity.
                    guard url.scheme == "contrail", url.host() == "flight",
                          let key = url.pathComponents.dropFirst().first?.removingPercentEncoding else { return }
                    appState.open(key)
                }
        }
        .modelContainer(container)
        .backgroundTask(.appRefresh(Self.refreshTaskID)) {
            await Self.backgroundRefresh(container)
        }
    }

    /// Ask iOS to wake us soon; it decides when (usually 15+ minutes).
    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = .now.addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    @MainActor
    static func backgroundRefresh(_ container: ModelContainer) async {
        scheduleBackgroundRefresh()
        let context = container.mainContext
        let flights = (try? context.fetch(FetchDescriptor<TrackedFlight>())) ?? []
        // Only flights within a day matter in the background.
        let soon = flights.filter { !$0.isPast() && $0.departureDate.timeIntervalSinceNow < 24 * 3600 }
        await FlightRefresher.refreshAll(soon)
        try? context.save()
    }

    #if DEBUG
    @MainActor
    private static func seedDemo(_ context: ModelContext) {
        guard (try? context.fetchCount(FetchDescriptor<TrackedFlight>())) == 0 else { return }
        let sim = SimulatedFlightProvider()
        for number in ["DL2534", "LA3410", "UA88"] {
            context.insert(TrackedFlight(snapshot: sim.snapshot(number: number, date: .now)))
        }
        PreviewData.insertSampleHistory(into: context)
    }
    #endif
}

/// Shows notifications while the app is open and opens the flight on tap.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var appState: AppState?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        ContrailApp.scheduleBackgroundRefresh()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let key = response.notification.request.content.userInfo["flightKey"] as? String {
            appState?.open(key)
        }
    }
}

/// UI state shared across tabs.
@Observable
final class AppState {
    var selectedTab: AppTab = .flights
    /// Navigation paths of the My Flights and Passport tabs (flight keys).
    var flightsPath: [String] = []
    var passportPath: [String] = []
    var showingSettings = false
    /// The airport screen open over the tabs, if any.
    var airport: AirportInfo?
    var showingAirportFinder = false
    var showingWeatherLayers = false
    /// Where the map is looking, for "airports near here".
    var mapCenter: AirportInfo.Coordinate?
    /// Height of the sheet over the map.
    var detent: PresentationDetent = .medium

    static let peekDetent: PresentationDetent = .height(190)

    /// The flight currently open in the visible tab, if any.
    var focusedKey: String? {
        switch selectedTab {
        case .flights: flightsPath.last
        case .passport: passportPath.last
        case .search: nil
        }
    }

    /// Jump to a flight's detail from anywhere (search, live accessory).
    func open(_ key: String) {
        airport = nil
        selectedTab = .flights
        flightsPath = [key]
    }

    /// Opens an airport's screen over the tabs and flies the map to it.
    func openAirport(_ info: AirportInfo) {
        let known = Directory.airports.first { !info.iata.isEmpty && $0.iata == info.iata }
            ?? Directory.airports.first { info.icao != nil && $0.icao == info.icao }
        var merged = known ?? info
        if merged.coordinate == nil { merged.latitude = info.latitude; merged.longitude = info.longitude }
        if merged.countryCode == nil { merged.countryCode = info.countryCode }
        if merged.timeZoneID == nil { merged.timeZoneID = info.timeZoneID }
        if merged.icao == nil { merged.icao = info.icao }
        if merged.city == nil { merged.city = info.city }
        withAnimation(.snappy) {
            airport = merged
            detent = .large
        }
    }

    func openAirport(code: String) {
        if let a = Directory.airports.first(where: { $0.iata == code || $0.icao == code }) { openAirport(a) }
    }
}

enum AppTab: Hashable {
    case flights, passport, search
}
