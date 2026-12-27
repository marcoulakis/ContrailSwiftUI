//
//  RootView.swift
//  Contrail
//
//  A full-screen map with a persistent bottom sheet, the sheet holding the
//  flight list and pushing flight details.
//

import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        @Bindable var appState = appState

        FlightMapView(flights: mapFlights, focused: focusedFlight)
            .ignoresSafeArea()
            .sheet(isPresented: .constant(true)) {
                FlightSheet()
                    .presentationDetents([AppState.collapsedDetent, .medium, .large], selection: $appState.detent)
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                    .presentationCornerRadius(CT.Radius.sheet)
                    .presentationBackground(CT.Palette.background)
                    .interactiveDismissDisabled()
            }
            #if DEBUG
            .onAppear {
                if CommandLine.arguments.contains("-openFirst") {
                    appState.selectedFlightKey = flights.first { !$0.isPast() }?.key
                    appState.detent = .large
                }
            }
            #endif
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                // Periodic background-of-the-UI refresh while the app is open.
                while !Task.isCancelled {
                    await FlightRefresher.refreshAll(flights)
                    try? await Task.sleep(for: .seconds(30))
                }
            }
    }

    private var focusedFlight: TrackedFlight? {
        flights.first { $0.key == appState.selectedFlightKey }
    }

    /// With nothing selected the map shows every upcoming trip.
    private var mapFlights: [TrackedFlight] {
        if let focusedFlight { return [focusedFlight] }
        return flights.filter { !$0.isPast() }
    }
}

/// The sheet's navigation stack.
struct FlightSheet: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        @Bindable var appState = appState

        NavigationStack(path: selectionPath) {
            FlightListView()
                .navigationDestination(for: String.self) { key in
                    if let flight = flights.first(where: { $0.key == key }) {
                        FlightDetailView(flight: flight)
                    } else {
                        ContentUnavailableView("Flight removed", systemImage: "airplane.slash")
                    }
                }
        }
        .sheet(isPresented: $appState.showingAddFlight) { AddFlightView() }
        .sheet(isPresented: $appState.showingSettings) { SettingsView() }
        .sheet(isPresented: $appState.showingLogbook) { LogbookView() }
    }

    /// Keeps the navigation path and the map focus in sync.
    private var selectionPath: Binding<[String]> {
        Binding(
            get: { appState.selectedFlightKey.map { [$0] } ?? [] },
            set: { appState.selectedFlightKey = $0.last }
        )
    }
}

#Preview {
    RootView()
        .environment(AppState())
        .modelContainer(PreviewData.container)
}
