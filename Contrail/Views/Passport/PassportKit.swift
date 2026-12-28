//
//  PassportKit.swift
//  Contrail
//
//  Pieces shared by the Passport tab and its reports: the pinned report
//  header, year pills, sections with a Share button, bars and rows.
//

import SwiftUI
import UIKit

enum PassportPalette {
    static let purple = Color(red: 0.12, green: 0.04, blue: 0.38)
    static let purpleDeep = Color(red: 0.07, green: 0.02, blue: 0.24)
    static let land = Color(red: 0.36, green: 0.14, blue: 0.98)
    static let bar = Color(red: 0.49, green: 0.36, blue: 0.94)
    static let gold = Color(red: 0.93, green: 0.70, blue: 0.30)
    static let page = Color(red: 0.10, green: 0.10, blue: 0.11)
    static let redTop = Color(red: 0.17, green: 0.06, blue: 0.04)
    static let red = Color(red: 0.53, green: 0.09, blue: 0.07)
    static let late = Color(red: 0.91, green: 0.29, blue: 0.24)
    static let yellow = Color(red: 0.97, green: 0.80, blue: 0.29)
    static let navy = Color(red: 0.11, green: 0.23, blue: 0.43)
}

/// The reports opened from the Passport tab.
enum PassportReport: String, Identifiable {
    case passport, delays, aircraft
    var id: String { rawValue }
}

/// Year filter: "All-Time" plus every year with flights.
struct YearPills: View {
    let years: [Int]
    @Binding var selection: Int?
    var uppercase = false
    var tint: Color = .white
    var selectedFill: Color = Color.white.opacity(0.14)

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                pill(nil, uppercase ? "ALL-TIME" : "All-Time")
                ForEach(years, id: \.self) { pill($0, String($0)) }
            }
        }
        .scrollClipDisabled()
    }

    private func pill(_ value: Int?, _ title: String) -> some View {
        Button {
            withAnimation(.snappy) { selection = value }
        } label: {
            Text(title)
                .font(.body.weight(.medium))
                .foregroundStyle(tint.opacity(selection == value ? 1 : 0.6))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background {
                    if selection == value {
                        Capsule().fill(selectedFill)
                            .overlay(Capsule().strokeBorder(tint.opacity(0.08)))
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

/// Renders a view to an image and opens the share sheet with it.
@MainActor
enum Sharer {
    static func share<V: View>(_ view: V, width: CGFloat = 390, dark: Bool = true) {
        let renderer = ImageRenderer(content: view
            .frame(width: width)
            .environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return }
        present([image])
    }

    static func present(_ items: [Any]) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        top.present(sheet, animated: true)
    }
}

/// "Share" capsule at the top right of a section.
struct SharePill: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Share", systemImage: "square.and.arrow.up")
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
                .background(Capsule().fill(Color.white.opacity(0.04)))
        }
        .buttonStyle(.plain)
    }
}

/// Round glass button of the report header.
struct ReportCircleButton: View {
    let symbol: String
    let label: String
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint.opacity(0.12)))
                .overlay(Circle().strokeBorder(tint.opacity(0.15)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Pinned header of a report: close, title, share, then the year pills.
struct ReportHeader<Title: View>: View {
    let years: [Int]
    @Binding var year: Int?
    var tint: Color = .white
    var pillFill: Color = Color.white.opacity(0.14)
    let onClose: () -> Void
    let onShare: () -> Void
    @ViewBuilder var title: () -> Title

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ReportCircleButton(symbol: "xmark", label: "Close", tint: tint, action: onClose)
                Spacer()
                title().foregroundStyle(tint)
                Spacer()
                ReportCircleButton(symbol: "square.and.arrow.up", label: "Share", tint: tint, action: onShare)
            }
            YearPills(years: years, selection: $year, uppercase: true, tint: tint, selectedFill: pillFill)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

/// A report section: title, Share, then content.
struct ReportSection<Content: View>: View {
    let title: String
    var share: (() -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.title2.weight(.bold))
                Spacer()
                if let share { SharePill(action: share) }
            }
            content()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.1)).frame(height: 0.5) }
        .id(title)
    }
}

/// Debug: `-scrollTo "<section title>"` scrolls a report to that section.
struct DebugScrollTarget: ViewModifier {
    let proxy: ScrollViewProxy
    func body(content: Content) -> some View {
        #if DEBUG
        content.onAppear {
            let args = CommandLine.arguments
            if let i = args.firstIndex(of: "-scrollTo"), i + 1 < args.count {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo(args[i + 1], anchor: .top) }
            }
        }
        #else
        content
        #endif
    }
}

/// "10 total airports": big number, gray caption.
struct BigFigure: View {
    let value: String
    var caption: String = ""
    var size: CGFloat = 46

    var body: some View {
        (Text(value).font(.system(size: size, weight: .bold)).foregroundStyle(.white)
         + Text(caption.isEmpty ? "" : " \(caption)").font(.system(size: size * 0.75, weight: .regular)).foregroundStyle(.white.opacity(0.55)))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// "17h 39m" with the units smaller and gray.
struct DurationText: View {
    let seconds: TimeInterval
    var size: CGFloat = 24
    var weight: Font.Weight = .semibold

    var body: some View {
        let total = Int((seconds / 60).rounded())
        let h = total / 60, m = total % 60
        let unit = Font.system(size: size * 0.8, weight: .regular)
        Group {
            if h > 0 {
                Text("\(h)").font(.system(size: size, weight: weight)) + Text("h ").font(unit).foregroundStyle(.white.opacity(0.55))
                    + Text("\(m)").font(.system(size: size, weight: weight)) + Text("m").font(unit).foregroundStyle(.white.opacity(0.55))
            } else {
                Text("\(m)").font(.system(size: size, weight: weight)) + Text("m").font(unit).foregroundStyle(.white.opacity(0.55))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// Label, proportional bar, value.
struct RankBar<Label: View>: View {
    let fraction: Double
    let value: String
    var color: Color = PassportPalette.bar
    var labelWidth: CGFloat? = nil
    @ViewBuilder var label: () -> Label

    var body: some View {
        HStack(spacing: 12) {
            label().frame(width: labelWidth, alignment: .leading)
            GeometryReader { g in
                Capsule().fill(color)
                    .frame(width: max(14, g.size.width * min(1, max(0, fraction))))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 18)
            Text(value).font(.body.weight(.medium)).monospacedDigit().foregroundStyle(.white.opacity(0.75))
        }
    }
}

/// "Show More" link.
struct ShowMoreButton: View {
    @Binding var expanded: Bool
    var body: some View {
        Button(expanded ? "Show Less" : "Show More") { withAnimation(.snappy) { expanded.toggle() } }
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.blue)
            .buttonStyle(.plain)
    }
}

/// Round flag icon.
struct FlagCircle: View {
    let code: String
    var size: CGFloat = 26

    var body: some View { CountryFlag(code: code, size: size) }
}

/// "Thessaloniki ➜ Athens / A3 123 • 24 Nov 2026 / value".
struct RecordRow: View {
    let flight: FlightSnapshot
    let value: String

    var body: some View {
        HStack(spacing: 14) {
            AirlineLogo(code: flight.airlineCode, size: 32)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(flight.departure.airport.displayCity)
                    Image(systemName: "arrow.right.circle.fill").font(.body)
                    Text(flight.arrival.airport.displayCity)
                }
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Text("\(FlightNumber.display(flight.number)) • \(PassportFormat.day(flight))")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 8)
            Text(value).font(.title3.weight(.medium)).monospacedDigit().lineLimit(1)
        }
    }
}

enum PassportFormat {
    static func day(_ s: FlightSnapshot) -> String {
        guard let date = s.departure.scheduled ?? s.serviceDate else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = s.departure.airport.timeZone
        f.dateFormat = "d MMM yyyy"
        return f.string(from: date)
    }

    static func number(_ x: Double, digits: Int = 0) -> String {
        x.formatted(.number.precision(.fractionLength(digits)))
    }

    /// "0,3" / "0,03" / "0,003": enough digits to show something.
    static func multiple(_ x: Double) -> String {
        if x >= 10 || x == 0 { return number(x) }
        if x >= 1 { return number(x, digits: 1) }
        let digits = min(6, max(1, Int(ceil(-log10(x)))))
        return number(x, digits: digits)
    }

    static func minutes(_ m: Int) -> String {
        abs(m) >= 60 ? "\(abs(m) / 60)h \(abs(m) % 60)m" : "\(abs(m))m"
    }

    /// "175h 53m": hours and minutes, never days.
    static func hours(_ seconds: TimeInterval) -> String {
        let m = Int((seconds / 60).rounded())
        return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }

    static func percent(_ x: Double) -> String { x.formatted(.percent.precision(.fractionLength(0))) }
}

/// Scroll hint between the colored hero and the rest of a report.
struct ScrollChevron: View {
    var tint: Color = .white
    var body: some View {
        Image(systemName: "chevron.compact.down")
            .font(.system(size: 32, weight: .semibold))
            .foregroundStyle(tint.opacity(0.85))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .accessibilityHidden(true)
    }
}

/// The international biometric passport (e-passport) symbol: a circle
/// between two bands, 1.75:1.
struct EPassportSymbol: Shape {
    func path(in rect: CGRect) -> Path {
        let h = min(rect.height, rect.width / 1.75), w = h * 1.75
        let o = CGPoint(x: rect.midX - w / 2, y: rect.midY - h / 2)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var bands = Path()
        bands.addRect(CGRect(x: o.x, y: o.y, width: w, height: h * 0.45))
        bands.addRect(CGRect(x: o.x, y: o.y + h * 0.55, width: w, height: h * 0.45))
        let outer = h / 3, inner = h * 0.2333
        let ring = Path(ellipseIn: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2))
        let dot = Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2))
        return bands.subtracting(ring).union(dot)
    }
}

/// "PASSPORT • PASS • PASAPORTE" with the e-passport symbol.
struct PassportKindLine: View {
    var font: Font = .headline
    var body: some View {
        HStack(spacing: 8) {
            EPassportSymbol().frame(width: 26, height: 15)
            Text("PASSPORT • PASS • PASAPORTE")
        }
        .font(font)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}
