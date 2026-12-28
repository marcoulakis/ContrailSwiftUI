//
//  AirportScreen.swift
//  Contrail
//
//  The airport screen that slides over the tabs: header, the overview
//  (operations, performance, weather, daily numbers, stats) and the
//  departures / arrivals boards, switched from the floating bar.
//

import SwiftUI
import SwiftData

struct AirportScreen: View {
    let airport: AirportInfo
    @Environment(AppState.self) private var appState
    @State private var model: AirportModel
    @State private var page: Page = .overview

    enum Page { case overview, departures, arrivals }

    init(airport: AirportInfo) {
        self.airport = airport
        _model = State(initialValue: AirportModel(airport: airport))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AirportHeader(airport: airport) {
                    withAnimation(.snappy) { appState.airport = nil }
                }
                Group {
                    switch page {
                    case .overview: AirportOverview(model: model)
                    case .departures: AirportBoardView(model: model, isDeparture: true)
                    case .arrivals: AirportBoardView(model: model, isDeparture: false)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .contrailBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: BoardRoute.self) { route in
                FlightLookupView(number: route.number, date: route.date)
            }
        }
        .task(id: airport.code) {
            async let weather: Void = model.loadMetar()
            await model.ensure(0)
            await weather
            // Keep today's boards fresh while the screen is open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5 * 60))
                await model.ensure(0, force: true)
                await model.loadMetar()
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                barButton(.departures, symbol: "airplane.departure", label: "Departures")
                barButton(.arrivals, symbol: "airplane.arrival", label: "Arrivals")
                barButton(.overview, symbol: page == .overview ? "star.fill" : "star", label: "Overview")
                Menu {
                    Button { UIPasteboard.general.string = airport.code } label: { Label("Copy \(airport.code)", systemImage: "doc.on.doc") }
                    if let icao = airport.icao {
                        Button { UIPasteboard.general.string = icao } label: { Label("Copy \(icao)", systemImage: "doc.on.doc") }
                    }
                    if let c = airport.coordinate,
                       let url = URL(string: "maps://?ll=\(c.latitude),\(c.longitude)&q=\(airport.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? airport.code)") {
                        Link(destination: url) { Label("Open in Maps", systemImage: "map") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More")
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .frame(maxWidth: 260)
            .glassCapsule()

            Spacer(minLength: 0)

            ShareLink(item: model.shareText()) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(Color.accentColor, in: Circle())
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            }
            .accessibilityLabel("Share airport")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    private func barButton(_ target: Page, symbol: String, label: String) -> some View {
        Button {
            withAnimation(.snappy) { page = target }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(page == target ? Color.accentColor : .primary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct BoardRoute: Hashable {
    var number: String
    var date: Date
}

// MARK: - Header

struct AirportHeader: View {
    let airport: AirportInfo
    let close: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                TimelineView(.periodic(from: .now, by: 20)) { ctx in
                    HStack(spacing: 6) {
                        CodeTag(text: airport.code)
                        if let icao = airport.icao, icao != airport.code { CodeTag(text: icao) }
                        CodeTag(text: "\(Fmt.time(ctx.date, in: airport.timeZone)) \(Self.offset(airport.timeZone, at: ctx.date))")
                    }
                }
                Text(airport.name)
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                HStack(spacing: 8) {
                    CountryFlag(code: airport.countryCode, size: 20)
                    Text(place.uppercased())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 48, height: 48)
                    .glassCircle()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close airport")
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var place: String {
        let country = airport.countryCode.flatMap { Locale(identifier: "en_US").localizedString(forRegionCode: $0) }
        return [airport.city, country].compactMap { $0 }.joined(separator: ", ")
    }

    /// "GMT+1", "GMT-3", "GMT+5:30".
    static func offset(_ tz: TimeZone, at date: Date) -> String {
        let s = tz.secondsFromGMT(for: date)
        let h = abs(s) / 3600, m = abs(s) % 3600 / 60
        if s == 0 { return "GMT" }
        return "GMT\(s < 0 ? "-" : "+")\(h)\(m > 0 ? String(format: ":%02d", m) : "")"
    }
}

struct CodeTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.monospaced().weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(.separator), lineWidth: 1))
    }
}

// MARK: - Shared pieces

enum AirportPalette {
    static let onTime = Color(red: 0.30, green: 0.72, blue: 0.42)
    static let late15 = Color(red: 0.96, green: 0.70, blue: 0.22)
    static let late45 = Color(red: 0.92, green: 0.33, blue: 0.27)
    static let diverted = Color(red: 0.62, green: 0.16, blue: 0.14)
    static let lifr = Color(red: 0.80, green: 0.25, blue: 0.58)
    static let ifr = late45
    static let mvfr = Color(red: 0.25, green: 0.52, blue: 0.95)
    static let vfr = onTime

    static func band(_ b: BoardFlight.Band) -> Color {
        switch b {
        case .onTime: onTime
        case .late15: late15
        case .late45: late45
        case .canceled: Color(white: 0.9)
        case .diverted: diverted
        }
    }

    static func rules(_ r: Metar.Rules) -> Color {
        switch r { case .lifr: lifr; case .ifr: ifr; case .mvfr: mvfr; case .vfr: vfr }
    }

    static func delay(_ minutes: Double) -> Color {
        minutes >= 45 ? late45 : minutes >= 15 ? late15 : onTime
    }
}

/// Diagonal white stripes: the "canceled" fill everywhere.
struct HatchFill: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.85)))
            var p = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 6
            }
            ctx.stroke(p, with: .color(Color(white: 0.55)), lineWidth: 1.2)
        }
    }
}

/// On time / delayed / canceled as three capsules side by side.
struct PerformanceBar: View {
    let performance: AirportStats.Performance
    var height: CGFloat = 7

    var body: some View {
        GeometryReader { g in
            let p = performance
            let gap: CGFloat = 4
            let parts = [(p.onTime, 0), (p.delayed, 1), (p.canceled, 2)].filter { $0.0 > 0 }
            let avail = max(0, g.size.width - gap * CGFloat(max(0, parts.count - 1)))
            HStack(spacing: gap) {
                if parts.isEmpty {
                    Capsule().fill(Color(.tertiarySystemFill))
                }
                ForEach(parts, id: \.1) { count, kind in
                    let w = max(height * 1.6, avail * CGFloat(p.share(count)))
                    Group {
                        switch kind {
                        case 0: Capsule().fill(AirportPalette.onTime)
                        case 1: Capsule().fill(AirportPalette.late45)
                        default: HatchFill().clipShape(Capsule())
                        }
                    }
                    .frame(width: w)
                }
            }
        }
        .frame(height: height)
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String?
    var info: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title2.weight(.bold))
            if let subtitle {
                HStack(spacing: 5) {
                    Text(subtitle)
                    if let info {
                        InfoButton(text: info)
                    }
                }
                .font(.body)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InfoButton: View {
    let text: String
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: { Image(systemName: "info.circle") }
            .buttonStyle(.plain)
            .popover(isPresented: $showing) {
                Text(text).font(.subheadline).padding().frame(idealWidth: 280).presentationCompactAdaptation(.popover)
            }
    }
}

/// Pill tabs: the selected one sits on a filled capsule.
struct PillTabs<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, title in
                Button {
                    withAnimation(.snappy) { selection = value }
                } label: {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(selection == value ? .primary : .secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background {
                            if selection == value { Capsule().fill(Color(.tertiarySystemFill)) }
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Yesterday / Today / Tomorrow.
enum DayChoice {
    static let offsets = [-1, 0, 1]
    static func title(_ offset: Int) -> String {
        switch offset { case -1: "Yesterday"; case 0: "Today"; case 1: "Tomorrow"; default: "Day \(offset)" }
    }
}

struct DayMenu: View {
    @Binding var offset: Int
    var bordered = false

    var body: some View {
        Menu {
            Picker("Day", selection: $offset) {
                ForEach(DayChoice.offsets, id: \.self) { Text(DayChoice.title($0)).tag($0) }
            }
        } label: {
            HStack(spacing: 8) {
                if bordered { Image(systemName: "calendar") }
                Text(DayChoice.title(offset))
                Image(systemName: "chevron.down").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background {
                if bordered { Capsule().strokeBorder(Color(.separator), lineWidth: 1) } else { Capsule().fill(Color(.tertiarySystemFill)) }
            }
        }
    }
}

/// Shown where AeroDataBox data would go when there is none.
struct BoardUnavailable: View {
    let model: AirportModel
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(spacing: 10) {
            if !model.loading.isEmpty {
                ProgressView()
            } else if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if error == InsightError.needsLiveData.errorDescription {
                    Button("Open Settings") { appState.showingSettings = true }
                }
            } else {
                Text("No flights published for this day.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}
