//
//  Style.swift
//  Contrail
//
//  Contrail follows the Apple Human Interface Guidelines: system colors,
//  Dynamic Type text styles, grouped lists and Liquid Glass on iOS 26+.
//  This file holds the few app-specific pieces built on top of that.
//

import SwiftUI

/// The meaning a status carries, mapped onto Apple system colors.
enum Tone {
    case onTime, minorDelay, majorDelay, canceled, accent, neutral

    var color: Color {
        switch self {
        case .onTime: .green
        case .minorDelay: .orange
        case .majorDelay: .red
        case .canceled: .red
        case .accent: .accentColor
        case .neutral: .secondary
        }
    }

    /// Under 15 min late is on time, under 45 min a minor delay, otherwise major.
    static func punctuality(_ minutes: Int?) -> Tone {
        guard let minutes else { return .neutral }
        if minutes < 15 { return .onTime }
        if minutes < 45 { return .minorDelay }
        return .majorDelay
    }

    static func status(_ s: FlightSnapshot) -> Tone {
        switch s.status {
        case .canceled, .diverted: return .canceled
        case .arrived: return punctuality(s.arrival.delayMinutes)
        case .unknown: return .neutral
        default: return punctuality(s.status.isAirborne ? s.arrival.delayMinutes : s.departure.delayMinutes)
        }
    }
}

/// Status text in its tone color, e.g. "On Time", "Delayed 25m".
struct StatusBadge: View {
    let snapshot: FlightSnapshot

    var body: some View {
        let tone = Tone.status(snapshot)
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tone.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.color.opacity(0.15), in: Capsule())
    }

    private var text: String {
        let s = snapshot
        if !s.status.isFinal, !s.status.isAirborne, let d = s.departure.delayMinutes, d >= 5 {
            return "Delayed \(Fmt.duration(Double(d) * 60))"
        }
        return s.status.label
    }
}

/// Rounded-square mark with the airline code (no third-party logos).
struct AirlineMark: View {
    let code: String
    var size: CGFloat = 40

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(Color(.tertiarySystemFill))
            .frame(width: size, height: size)
            .overlay(
                Text(code)
                    .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
            )
            .accessibilityHidden(true)
    }
}

/// Round country flag icon (bundled circle-flags, MIT), a globe when the
/// country is unknown.
struct CountryFlag: View {
    let code: String?
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let code, code.count == 2, let image = UIImage(named: "flag-\(code.lowercased())") {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: "globe")
                    .font(.system(size: size * 0.55))
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
                    .background(Color(.tertiarySystemFill), in: Circle())
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Country flag in a circle, for airport rows.
struct AirportFlag: View {
    let airport: AirportInfo
    var size: CGFloat = 40

    var body: some View { CountryFlag(code: airport.countryCode, size: size) }
}

extension FlightSnapshot {
    var airlineCode: String { airline.iata ?? String(FlightNumber.display(number).prefix(2)) }
}

extension View {
    /// Liquid Glass capsule on iOS 26+, regular material before that.
    @ViewBuilder
    func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
        }
    }

    /// Liquid Glass circle on iOS 26+, regular material before that.
    @ViewBuilder
    func glassCircle() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: .circle)
        } else {
            background(.regularMaterial, in: Circle())
        }
    }
}

/// The app's background: the system background (the dark gray the rest of
/// the app shows in dark mode), so every screen matches the main list.
struct ContrailBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.background { Color(.systemBackground).ignoresSafeArea() }
    }
}

/// Sheets presented on top keep the same system background.
struct ContrailSheetBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.presentationBackground(Color(.systemBackground))
    }
}

extension View {
    func contrailBackground() -> some View { modifier(ContrailBackground()) }
    func contrailSheetBackground() -> some View { modifier(ContrailSheetBackground()) }
}

/// Detail screens raise the main sheet to full height when they open; the
/// user can still drag it down.
struct ExpandsSheet: ViewModifier {
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content.onAppear {
            if appState.detent != .large { withAnimation(.snappy) { appState.detent = .large } }
        }
    }
}

extension View {
    func expandsSheet() -> some View { modifier(ExpandsSheet()) }
}

/// A tab's big title with its buttons on the same line, centered on each
/// other (the system large title sits below the toolbar buttons).
struct TabHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 6)
    }
}

/// Round glass icon button used in tab headers.
struct HeaderIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .glassCircle()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
