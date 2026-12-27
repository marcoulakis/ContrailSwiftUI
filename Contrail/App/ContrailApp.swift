//
//  ContrailApp.swift
//  Contrail
//

import SwiftUI
import SwiftData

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
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
        }
        .modelContainer(container)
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

/// UI state shared across tabs.
@Observable
final class AppState {
    var selectedTab: AppTab = .flights
    /// Navigation paths of the My Flights and Logbook tabs (flight keys).
    var flightsPath: [String] = []
    var logbookPath: [String] = []
    var showingSettings = false
    /// Height of the sheet over the map.
    var detent: PresentationDetent = .medium

    static let peekDetent: PresentationDetent = .height(190)

    /// The flight currently open in the visible tab, if any.
    var focusedKey: String? {
        switch selectedTab {
        case .flights: flightsPath.last
        case .logbook: logbookPath.last
        case .search: nil
        }
    }

    /// Jump to a flight's detail from anywhere (search, live accessory).
    func open(_ key: String) {
        selectedTab = .flights
        flightsPath = [key]
    }
}

enum AppTab: Hashable {
    case flights, logbook, search
}
