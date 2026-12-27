//
//  Components.swift
//  Contrail Design System
//
//  Reusable building blocks. Screens compose these instead of styling inline.
//

import SwiftUI

// MARK: - Semantic tone

/// The meaning a piece of UI carries. Every status color goes through this.
enum Tone: CaseIterable {
    case onTime, minorDelay, majorDelay, canceled, brand, neutral

    var color: Color {
        switch self {
        case .onTime: CT.Palette.onTime
        case .minorDelay: CT.Palette.minorDelay
        case .majorDelay: CT.Palette.majorDelay
        case .canceled: CT.Palette.canceled
        case .brand: CT.Palette.brand
        case .neutral: CT.Palette.neutral
        }
    }

    var name: String {
        switch self {
        case .onTime: "On time"
        case .minorDelay: "Minor delay"
        case .majorDelay: "Major delay"
        case .canceled: "Canceled"
        case .brand: "Brand"
        case .neutral: "Neutral"
        }
    }

    /// Punctuality by delay in minutes (< 15 on time, < 45 minor, else major).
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

// MARK: - Surfaces

struct CardModifier: ViewModifier {
    var padding: CGFloat = CT.Space.l
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CT.Palette.surface, in: RoundedRectangle(cornerRadius: CT.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CT.Radius.card, style: .continuous).stroke(CT.Palette.stroke, lineWidth: 0.5))
    }
}

extension View {
    func ctCard(padding: CGFloat = CT.Space.l) -> some View { modifier(CardModifier(padding: padding)) }

    /// Screen background for scrolling content and forms.
    func ctScreen() -> some View {
        background(CT.Palette.background.ignoresSafeArea())
            .scrollContentBackground(.hidden)
            .tint(CT.Palette.brand)
    }
}

/// Card title row with optional trailing accessory.
struct CardHeader<Trailing: View>: View {
    let title: String
    var icon: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: CT.Space.s) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CT.Palette.brand)
                    .frame(width: 26, height: 26)
                    .background(CT.Palette.brandSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Text(title).font(CT.Typography.headline).foregroundStyle(CT.Palette.textPrimary)
            Spacer()
            trailing
        }
    }
}

extension CardHeader where Trailing == EmptyView {
    init(title: String, icon: String? = nil) {
        self.init(title: title, icon: icon) { EmptyView() }
    }
}

struct Overline: View {
    let text: String
    var color: Color = CT.Palette.textSecondary
    var body: some View {
        Text(text.uppercased())
            .font(CT.Typography.overline)
            .tracking(0.8)
            .foregroundStyle(color)
    }
}

// MARK: - Chips & tags

/// Rounded status chip, e.g. "On time", "Delayed 25m".
struct StatusChip: View {
    let text: String
    let tone: Tone
    var filled = false

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(filled ? CT.Palette.onBrand : tone.color).frame(width: 6, height: 6)
            Text(text).font(CT.Typography.captionStrong)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(filled ? CT.Palette.onBrand : tone.color)
        .background(filled ? tone.color : tone.color.opacity(0.14), in: Capsule())
    }
}

extension StatusChip {
    init(snapshot s: FlightSnapshot) {
        var text = s.status.label
        if !s.status.isFinal, !s.status.isAirborne, let d = s.departure.delayMinutes, d >= 5 {
            text = "Delayed \(Fmt.duration(Double(d) * 60))"
        }
        self.init(text: text, tone: .status(s))
    }
}

/// Gate / belt / seat token: a bordered "ticket stub" with a label above the value.
struct InfoTag: View {
    let label: String
    let value: String
    var icon: String?
    var emphasized = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.6)
                .opacity(0.75)
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.system(size: 12, weight: .bold)) }
                Text(value).font(.system(size: 17, weight: .heavy, design: .rounded))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(emphasized ? CT.Palette.onBrand : CT.Palette.brand)
        .background(emphasized ? CT.Palette.brand : CT.Palette.brandSoft,
                    in: RoundedRectangle(cornerRadius: CT.Radius.chip, style: .continuous))
    }
}

/// Two-letter airline mark generated from the code; no third-party logos.
struct AirlineMark: View {
    let code: String
    var size: CGFloat = 48

    var body: some View {
        let hue = Double(SimulatedFlightProvider.stableHash(code) % 360) / 360
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.5, brightness: 0.72),
                                          Color(hue: hue, saturation: 0.65, brightness: 0.45)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(
                Text(code)
                    .font(.system(size: size * 0.36, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            )
    }
}

// MARK: - Data display

/// Label-over-value metric.
struct Metric: View {
    let label: String
    let value: String
    var tone: Tone?
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
            Text(value)
                .font(CT.Typography.metric)
                .foregroundStyle(tone?.color ?? CT.Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

/// Big stat tile for the Logbook grid.
struct StatTile: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: CT.Space.s) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(CT.Palette.brand)
            Text(value)
                .font(CT.Typography.title)
                .monospacedDigit()
                .foregroundStyle(CT.Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
        }
        .ctCard(padding: CT.Space.m + 2)
    }
}

/// Progress bar along the route, with a plane riding the fill.
struct RouteProgress: View {
    let fraction: Double
    var tone: Tone = .brand

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x = max(0, min(w, w * fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(CT.Palette.surfaceRaised).frame(height: 4)
                Capsule().fill(tone.color).frame(width: x, height: 4)
                Image(systemName: "airplane")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tone.color)
                    .padding(3)
                    .background(CT.Palette.surface, in: Circle())
                    .offset(x: min(max(0, x - 10), w - 20))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 22)
        .accessibilityElement()
        .accessibilityLabel("Flight progress")
        .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}

/// Status message bar on top of the flight detail.
struct StatusBar: View {
    let message: String
    let tone: Tone
    var tag: (label: String, value: String)?

    var body: some View {
        HStack(spacing: CT.Space.m) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tone.color)
            Text(message)
                .font(CT.Typography.bodyStrong)
                .foregroundStyle(CT.Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let tag { InfoTag(label: tag.label, value: tag.value, emphasized: true) }
        }
        .padding(.vertical, CT.Space.m)
        .padding(.horizontal, CT.Space.l)
        .background(tone.color.opacity(0.12), in: RoundedRectangle(cornerRadius: CT.Radius.control, style: .continuous))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(tone.color).frame(width: 4).padding(.vertical, 10)
        }
    }

    private var icon: String {
        switch tone {
        case .onTime: "checkmark.circle.fill"
        case .minorDelay, .majorDelay: "clock.badge.exclamationmark.fill"
        case .canceled: "xmark.octagon.fill"
        case .brand, .neutral: "info.circle.fill"
        }
    }
}

// MARK: - Controls

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CT.Typography.headline)
            .foregroundStyle(CT.Palette.onBrand)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(CT.Palette.brand.opacity(isEnabled ? 1 : 0.4),
                        in: RoundedRectangle(cornerRadius: CT.Radius.control, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(CT.Motion.quick, value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CT.Typography.bodyStrong)
            .foregroundStyle(CT.Palette.brand)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(CT.Palette.brandSoft, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Circular icon button for toolbars and the map.
struct IconButton: View {
    let systemName: String
    let label: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(prominent ? CT.Palette.onBrand : CT.Palette.textPrimary)
                .frame(width: 36, height: 36)
                .background(prominent ? AnyShapeStyle(CT.Palette.brand) : AnyShapeStyle(CT.Palette.surfaceRaised), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Selectable capsule used for quick-date and filter choices.
struct ChoiceChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(CT.Typography.captionStrong)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? CT.Palette.onBrand : CT.Palette.textPrimary)
                .background(selected ? CT.Palette.brand : CT.Palette.surfaceRaised, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Navigation

/// Bottom tab bar for the sheet: a floating capsule with a sliding highlight,
/// plus an optional round search button beside it.
struct CTTabBar: View {
    @Binding var selection: AppTab
    var onSearch: (() -> Void)?
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: CT.Space.s) {
            tabs
            if let onSearch {
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(CT.Palette.onBrand)
                        .frame(width: 52, height: 52)
                        .background(CT.Palette.brand, in: Circle())
                        .overlay(Circle().stroke(CT.Palette.stroke, lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search flights")
            }
        }
        .padding(.horizontal, CT.Space.l)
        .padding(.top, CT.Space.s)
        .padding(.bottom, CT.Space.xs)
    }

    private var tabs: some View {
        HStack(spacing: CT.Space.xs) {
            ForEach(AppTab.allCases) { tab in
                let selected = tab == selection
                Button {
                    withAnimation(CT.Motion.standard) { selection = tab }
                } label: {
                    HStack(spacing: CT.Space.s) {
                        Image(systemName: tab.icon).font(.system(size: 14, weight: .bold))
                        Text(tab.title).font(CT.Typography.bodyStrong)
                    }
                    .foregroundStyle(selected ? CT.Palette.onBrand : CT.Palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        if selected {
                            Capsule().fill(CT.Palette.brand).matchedGeometryEffect(id: "tab", in: highlight)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .background(CT.Palette.surface, in: Capsule())
        .overlay(Capsule().stroke(CT.Palette.stroke, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}

// MARK: - Modal chrome

/// Shared header for every modal: grabber, title, subtitle and a close button.
struct ModalHeader: View {
    let title: String
    var subtitle: String?
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CT.Typography.title).foregroundStyle(CT.Palette.textPrimary)
                if let subtitle {
                    Text(subtitle).font(CT.Typography.caption).foregroundStyle(CT.Palette.textSecondary)
                }
            }
            Spacer()
            IconButton(systemName: "xmark", label: "Close", action: onClose)
        }
        .padding(.horizontal, CT.Space.l + 4)
        .padding(.top, CT.Space.xl)
        .padding(.bottom, CT.Space.s)
    }
}

extension View {
    /// Standard presentation for every Contrail modal.
    func ctModal(detents: Set<PresentationDetent> = [.large]) -> some View {
        presentationDetents(detents)
            .presentationCornerRadius(CT.Radius.sheet)
            .presentationDragIndicator(.visible)
            .presentationBackground(CT.Palette.background)
    }
}

/// Empty / zero state.
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: CT.Space.m) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(CT.Palette.brand)
                .frame(width: 72, height: 72)
                .background(CT.Palette.brandSoft, in: Circle())
            Text(title).font(CT.Typography.title).foregroundStyle(CT.Palette.textPrimary)
            Text(message)
                .font(CT.Typography.body)
                .foregroundStyle(CT.Palette.textSecondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, CT.Space.s)
                    .padding(.horizontal, CT.Space.xxl)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, CT.Space.xl)
    }
}
