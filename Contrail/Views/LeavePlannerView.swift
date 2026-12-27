//
//  LeavePlannerView.swift
//  Contrail
//
//  When to leave: travel time from here (Apple Maps ETA) plus time at the
//  airport, counted back from the departure time.
//

import SwiftUI

struct LeavePlannerView: View {
    let snapshot: FlightSnapshot
    var flightKey: String?
    @Environment(\.dismiss) private var dismiss
    @State private var planner = LeavePlanner()
    @State private var buffer: TimeInterval

    init(snapshot: FlightSnapshot, flightKey: String? = nil) {
        self.snapshot = snapshot
        self.flightKey = flightKey
        _buffer = State(initialValue: LeavePlanner.suggestedBuffer(snapshot).0)
    }

    private var departure: Date? { snapshot.departure.best }
    private var arriveBy: Date? { departure?.addingTimeInterval(-buffer) }
    private var leaveAt: Date? { arriveBy.flatMap { a in planner.travel.map { a.addingTimeInterval(-$0) } } }
    private var tz: TimeZone { snapshot.departure.airport.timeZone }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    step(time: leaveAt.map { Fmt.time($0, in: tz) } ?? "—", title: "Leave", isLast: false) {
                        Card(padding: 16) {
                            Picker("Getting there", selection: $planner.mode) {
                                ForEach(LeavePlanner.Mode.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            if planner.isWorking {
                                ProgressView().frame(maxWidth: .infinity)
                            } else if let t = planner.travel {
                                Text(Fmt.duration(t)).font(.system(size: 34, weight: .bold, design: .rounded))
                                Text("\(planner.mode.label) from your location, with expected traffic").font(.subheadline).foregroundStyle(.secondary)
                            } else {
                                Text(planner.status ?? "Uses your location to estimate travel time.").font(.subheadline).foregroundStyle(.secondary)
                                Button("Use My Location") { Task { await estimate() } }
                                    .buttonStyle(.borderedProminent)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    step(time: arriveBy.map { Fmt.time($0, in: tz) } ?? "—", title: "At the airport", isLast: false) {
                        Card(padding: 16) {
                            Text(snapshot.departure.airport.name + (snapshot.departure.terminal.map { " · Terminal \($0)" } ?? ""))
                                .font(.subheadline).foregroundStyle(.secondary)
                            Stepper(value: $buffer, in: 30 * 60...5 * 3600, step: 15 * 60) {
                                Text(Fmt.duration(buffer)).font(.system(size: 34, weight: .bold, design: .rounded))
                            }
                            let (suggested, reason) = LeavePlanner.suggestedBuffer(snapshot)
                            Text(buffer == suggested ? "Recommended for \(reason)" : "We suggest \(Fmt.duration(suggested)) for \(reason)")
                                .font(.subheadline).foregroundStyle(buffer == suggested ? .green : .secondary)
                        }
                    }
                    step(time: departure.map { Fmt.time($0, in: tz) } ?? "—", title: "Departure", isLast: true) {
                        Text("\(FlightNumber.display(snapshot.number)) to \(snapshot.arrival.airport.displayCity)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(18)
            }
            .navigationTitle("When to Leave")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("When to Leave").font(.headline)
                        Text("\(snapshot.departure.airport.code) → \(snapshot.arrival.airport.code)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: planner.mode) { if planner.travel != nil { Task { await estimate() } } }
            .task { if planner.authorization == .authorizedWhenInUse || planner.authorization == .authorizedAlways { await estimate() } }
        }
        .presentationDetents([.large])
    }

    private func estimate() async {
        guard let arriveBy else { return }
        planner.flightKey = flightKey
        await planner.estimate(to: snapshot.departure.airport, arriving: arriveBy)
    }

    private func step<Content: View>(time: String, title: String, isLast: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 4) {
                Circle().fill(Color.accentColor).frame(width: 12, height: 12).padding(.top, 6)
                if !isLast { Rectangle().fill(Color(.separator)).frame(width: 2) }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.title3.weight(.bold))
                    Spacer()
                    Text(time).font(.title3.weight(.semibold)).monospacedDigit()
                }
                content()
            }
            .padding(.bottom, isLast ? 0 : 24)
        }
    }
}
