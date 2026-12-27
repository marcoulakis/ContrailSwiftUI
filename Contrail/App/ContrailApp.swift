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

/// UI state shared between the map and the sheet.
@Observable
final class AppState {
    static let collapsedDetent: PresentationDetent = .height(210)

    var selectedFlightKey: String?
    var detent: PresentationDetent = .medium
    var showingAddFlight = false
    var showingSettings = false
    var selectedTab: AppTab = .flights
}

enum AppTab: String, CaseIterable, Identifiable {
    case flights, logbook
    var id: String { rawValue }
    var title: String { self == .flights ? "My Flights" : "Logbook" }
    var icon: String { self == .flights ? "airplane" : "book.closed.fill" }
}
