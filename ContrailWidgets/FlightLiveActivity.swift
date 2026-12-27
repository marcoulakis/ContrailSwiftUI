//
//  FlightLiveActivity.swift
//  ContrailWidgets
//
//  Lock Screen and Dynamic Island presentation of a tracked flight.
//

import ActivityKit
import WidgetKit
import SwiftUI
import UIKit

struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            LockScreenFlightView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "contrail://flight/\(context.attributes.flightKey.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"))
        } dynamicIsland: { context in
            let a = context.attributes, s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.originCode).font(.title3.weight(.bold))
                        Text(FlightActivityAttributes.time(s.departureTime, a.originTimeZone))
                            .font(.caption.weight(.semibold)).foregroundStyle(tone(s.departureDelayMinutes, s))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(a.destinationCode).font(.title3.weight(.bold))
                        Text(FlightActivityAttributes.time(s.arrivalTime, a.destinationTimeZone))
                            .font(.caption.weight(.semibold)).foregroundStyle(tone(s.arrivalDelayMinutes, s))
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(a.flightNumber).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        RouteTrack(progress: s.progress, color: tone(s.arrivalDelayMinutes, s))
                        HStack {
                            Countdown(state: s)
                            Spacer()
                            if let gate = s.departureGate, s.phase == .beforeDeparture || s.phase == .boarding {
                                GatePill(text: gate)
                            } else if let belt = s.baggageBelt, s.phase == .landed {
                                GatePill(text: belt, symbol: "suitcase.rolling.fill")
                            }
                        }
                    }
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    AirlineBadge(code: a.airlineCode, size: 14, fallback: s.phase == .inAir ? "airplane" : "airplane.departure")
                    Text(s.phase == .inAir ? a.destinationCode : a.originCode).font(.caption.weight(.bold))
                }
                .foregroundStyle(tone(s.departureDelayMinutes, s))
            } compactTrailing: {
                if let target = s.countdownTarget() {
                    Text(timerInterval: Date.now...target, countsDown: true)
                        .monospacedDigit()
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: 52)
                } else {
                    Text(s.departureGate ?? "—").font(.caption.weight(.bold))
                }
            } minimal: {
                AirlineBadge(code: a.airlineCode, size: 18).foregroundStyle(tone(s.arrivalDelayMinutes, s))
            }
            .keylineTint(tone(s.arrivalDelayMinutes, s))
        }
    }
}

private func tone(_ minutes: Int?, _ s: FlightActivityAttributes.ContentState) -> Color {
    if s.phase == .canceled || s.phase == .diverted { return .red }
    switch FlightActivityAttributes.severity(minutes) {
    case 2: return .red
    case 1: return .orange
    default: return .green
    }
}

struct LockScreenFlightView: View {
    let attributes: FlightActivityAttributes
    let state: FlightActivityAttributes.ContentState

    // The Lock Screen gives a Live Activity about 160 points; stay well inside it.
    var body: some View {
        let a = attributes, s = state
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                AirlineBadge(code: a.airlineCode, size: 16).foregroundStyle(.secondary)
                Text("\(a.flightNumber) · \(a.airlineName)").font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 4)
                Text(statusWord(s))
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(tone(s.arrivalDelayMinutes, s).opacity(0.22), in: Capsule())
                    .foregroundStyle(tone(s.arrivalDelayMinutes, s))
            }

            HStack(alignment: .center, spacing: 8) {
                endpoint(a.originCode, FlightActivityAttributes.time(s.departureTime, a.originTimeZone),
                         FlightActivityAttributes.punctuality(s.departureDelayMinutes), tone(s.departureDelayMinutes, s), .leading)
                RouteTrack(progress: s.progress, color: tone(s.arrivalDelayMinutes, s))
                endpoint(a.destinationCode, FlightActivityAttributes.time(s.arrivalTime, a.destinationTimeZone),
                         FlightActivityAttributes.punctuality(s.arrivalDelayMinutes), tone(s.arrivalDelayMinutes, s), .trailing)
            }

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Countdown(state: s).font(.subheadline.weight(.bold))
                    Text(s.headline).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if s.phase == .landed, let belt = s.baggageBelt {
                    GatePill(text: belt, symbol: "suitcase.rolling.fill")
                } else if s.phase == .beforeDeparture || s.phase == .boarding, let gate = s.departureGate {
                    GatePill(text: gate)
                } else if let gate = s.arrivalGate, s.phase == .inAir || s.phase == .taxiing {
                    GatePill(text: gate, symbol: "arrow.down.right")
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func endpoint(_ code: String, _ time: String, _ note: String, _ color: Color, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            HStack(spacing: 5) {
                if alignment == .trailing { Text(time).foregroundStyle(color) }
                Text(code).fontWeight(.heavy)
                if alignment == .leading { Text(time).foregroundStyle(color) }
            }
            .font(.headline)
            .monospacedDigit()
            Text(note).font(.caption2.weight(.medium)).foregroundStyle(color.opacity(0.85))
        }
        .fixedSize()
    }

    private func statusWord(_ s: FlightActivityAttributes.ContentState) -> String {
        switch s.phase {
        case .beforeDeparture: FlightActivityAttributes.severity(s.departureDelayMinutes) > 0 ? "Delayed" : "On schedule"
        case .boarding: "Boarding"
        case .taxiing: "Departed"
        case .inAir: "In the air"
        case .landed: "Landed"
        case .canceled: "Canceled"
        case .diverted: "Diverted"
        }
    }
}

/// "1:42:10 to arrival", ticking without updates; plain words once it's due.
struct Countdown: View {
    let state: FlightActivityAttributes.ContentState

    var body: some View {
        if let target = state.countdownTarget() {
            HStack(spacing: 4) {
                Text(timerInterval: Date.now...target, countsDown: true).monospacedDigit()
                Text(state.countdownSuffix).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
        } else {
            Text(state.settledText)
        }
    }
}

/// Dotted route with a plane at the current progress.
struct RouteTrack: View {
    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let x = max(8, min(w - 8, w * progress))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18)).frame(height: 3)
                Capsule().fill(color).frame(width: x, height: 3)
                Image(systemName: "airplane")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .position(x: x, y: g.size.height / 2)
            }
            .frame(height: g.size.height)
        }
        .frame(height: 14)
        .frame(minWidth: 30)
    }
}

struct GatePill: View {
    let text: String
    var symbol = "figure.walk"

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.caption2.weight(.heavy))
            Text(text).font(.subheadline.weight(.bold)).monospacedDigit()
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Color.yellow, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The airline's symbol from the shared catalog (dark variant, the activity
/// sits on black); an SF Symbol plane when there is none.
struct AirlineBadge: View {
    let code: String
    var size: CGFloat = 16
    var fallback = "airplane"

    var body: some View {
        if let image = UIImage(named: "airline-\(code.lowercased())", in: .main,
                               compatibleWith: UITraitCollection(userInterfaceStyle: .dark)) {
            Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size)
        } else {
            Image(systemName: fallback).font(.system(size: size * 0.75, weight: .bold))
        }
    }
}
