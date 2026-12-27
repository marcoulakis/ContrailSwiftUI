//
//  PreviewData.swift
//  Contrail
//

import Foundation
import SwiftData

@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(for: TrackedFlight.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let sim = SimulatedFlightProvider()
        for number in ["DL2534", "UA88", "LA3410"] {
            container.mainContext.insert(TrackedFlight(snapshot: sim.snapshot(number: number, date: .now)))
        }
        insertSampleHistory(into: container.mainContext)
        return container
    }()

    /// Twelve simulated completed flights spread over the past two years.
    static func insertSampleHistory(into context: ModelContext) {
        let numbers = ["AA100", "BA286", "AF22", "DL44", "UA901", "LH400", "KL641", "AC872", "EK202", "G31452", "AD4010", "TP210"]
        for (i, number) in numbers.enumerated() {
            let date = Calendar.current.date(byAdding: .day, value: -(20 + i * 53), to: .now)!
            let snapshot = SimulatedFlightProvider().snapshot(number: number, date: date)
            let key = snapshot.id
            if (try? context.fetch(FetchDescriptor<TrackedFlight>(predicate: #Predicate { $0.key == key })))?.isEmpty ?? true {
                context.insert(TrackedFlight(snapshot: snapshot))
            }
        }
        try? context.save()
    }
}
