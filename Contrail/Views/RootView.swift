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

    /// With nothing selected the map follows the tab: active trips, or every route flown.
    private var mapFlights: [TrackedFlight] {
        if let focusedFlight { return [focusedFlight] }
        switch appState.selectedTab {
        case .flights: return flights.filter { !$0.isPast() }
        case .logbook: return flights.filter { $0.isPast() }
        }
    }
}

/// The sheet: one navigation stack per tab, with the tab bar pinned to the bottom.
struct FlightSheet: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \TrackedFlight.departureDate) private var flights: [TrackedFlight]

    var body: some View {
        @Bindable var appState = appState

        Group {
            switch appState.selectedTab {
            case .flights:
                NavigationStack(path: selectionPath) {
                    FlightListView().navigationDestination(for: String.self, destination: detail)
                }
            case .logbook:
                NavigationStack(path: selectionPath) {
                    LogbookView().navigationDestination(for: String.self, destination: detail)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if appState.selectedFlightKey == nil {
                CTTabBar(selection: $appState.selectedTab) { appState.showingAddFlight = true }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(CT.Motion.standard, value: appState.selectedFlightKey == nil)
        .sheet(isPresented: $appState.showingAddFlight) { AddFlightView() }
        .sheet(isPresented: $appState.showingSettings) { SettingsView() }
    }

    @ViewBuilder
    private func detail(_ key: String) -> some View {
        if let flight = flights.first(where: { $0.key == key }) {
            FlightDetailView(flight: flight)
        } else {
            ContentUnavailableView("Flight removed", systemImage: "airplane.slash")
        }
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
