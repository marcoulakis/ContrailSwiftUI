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
    // Any minute late shows red; on time or early is green.
    return (minutes ?? 0) > 0 ? .red : .green
}

struct LockScreenFlightView: View {
    let attributes: FlightActivityAttributes
    let state: FlightActivityAttributes.ContentState

    // The Lock Screen gives a Live Activity about 160 points; stay inside it.
    var body: some View {
        let a = attributes, s = state
        let color = tone(s.arrivalDelayMinutes, s)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AirlineBadge(code: a.airlineCode, size: 18)
                    Text(a.flightNumber).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if s.phase == .landed, let code = s.bookingCode {
                        Text("#\(code)").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    } else if s.seat != nil || s.seatSymbol != nil {
                        HStack(spacing: 4) {
                            if let symbol = s.seatSymbol { Image(systemName: symbol).font(.caption) }
                            if let seat = s.seat { Text(seat).font(.subheadline.weight(.medium)) }
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    endpoint(a.originCode, FlightActivityAttributes.time(s.departureTime, a.originTimeZone),
                             FlightActivityAttributes.punctuality(s.departureDelayMinutes), tone(s.departureDelayMinutes, s), .leading,
                             prefix: s.departureTerminal.map { "T\($0)" })
                    DottedRoute().padding(.top, 9)
                    endpoint(a.destinationCode, FlightActivityAttributes.time(s.arrivalTime, a.destinationTimeZone),
                             FlightActivityAttributes.punctuality(s.arrivalDelayMinutes), color, .trailing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if s.phase == .landed {
                Rectangle().fill(.white.opacity(0.15)).frame(height: 1).padding(.top, 10)
                HStack(spacing: 12) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(color, in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(FlightActivityAttributes.arrivedText(s.arrivalDelayMinutes))
                            .font(.headline).foregroundStyle(color)
                        Text(s.arrivalGate.map { "Gate \($0)" } ?? "At \(a.destinationCity)")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer(minLength: 4)
                    if let belt = s.baggageBelt {
                        GatePill(text: FlightActivityAttributes.trimmedBelt(belt), symbol: "suitcase.rolling.fill")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            } else {
                BumpDivider().stroke(color, lineWidth: 2).frame(height: 14).padding(.top, 6)

                VStack(spacing: 1) {
                    Countdown(state: s).font(.title3.weight(.semibold)).foregroundStyle(color)
                    Text(s.countdownCaption).font(.caption2.weight(.medium)).tracking(0.6).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
                .padding(.bottom, 10)
            }
        }
        .foregroundStyle(.white)
    }

    private func endpoint(_ code: String, _ time: String, _ note: String, _ color: Color, _ alignment: HorizontalAlignment,
                          prefix: String? = nil) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            HStack(spacing: 5) {
                if alignment == .trailing { Text(time).foregroundStyle(color) }
                Text(code).fontWeight(.heavy)
                if alignment == .leading { Text(time).foregroundStyle(color) }
            }
            .font(.title3.weight(.semibold))
            .monospacedDigit()
            HStack(spacing: 4) {
                if let prefix {
                    Text(prefix).foregroundStyle(.secondary)
                    Text("•").foregroundStyle(.secondary)
                }
                Text(note).foregroundStyle(color.opacity(0.9))
            }
            .font(.caption.weight(.medium))
        }
        .fixedSize()
    }
}

/// "• • ✈ • •" between the two airports.
struct DottedRoute: View {
    var body: some View {
        HStack(spacing: 7) {
            Spacer(minLength: 0)
            dots
            Image(systemName: "airplane").font(.system(size: 17, weight: .bold)).foregroundStyle(.white.opacity(0.55))
            dots
            Spacer(minLength: 0)
        }
        .frame(height: 16)
        .frame(minWidth: 60)
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(0..<2, id: \.self) { _ in Circle().fill(.white.opacity(0.35)).frame(width: 4, height: 4) }
        }
    }
}

/// A line across the card that rises into a shelf around the countdown.
struct BumpDivider: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let shelf = r.width * 0.16, ramp = r.width * 0.08
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + shelf, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX + shelf + ramp, y: r.minY),
                   control1: CGPoint(x: r.minX + shelf + ramp * 0.5, y: r.maxY),
                   control2: CGPoint(x: r.minX + shelf + ramp * 0.5, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - shelf - ramp, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX - shelf, y: r.maxY),
                   control1: CGPoint(x: r.maxX - shelf - ramp * 0.5, y: r.minY),
                   control2: CGPoint(x: r.maxX - shelf - ramp * 0.5, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        return p
    }
}

/// "1:42:10 to arrival", ticking without updates; plain words once it's due.
struct Countdown: View {
    let state: FlightActivityAttributes.ContentState

    /// Relative style ticks on its own: "1 hr, 5 min" or "1 min, 12 sec".
    var body: some View {
        if let target = state.countdownTarget() {
            Text(target, style: .relative).monospacedDigit().multilineTextAlignment(.center)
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
