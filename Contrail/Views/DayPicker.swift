//
//  DayPicker.swift
//  Contrail
//
//  Pick a departure day: type it ("10/5", "Friday", "tomorrow", "amanhã")
//  or tap it in a scrolling run of month grids.
//

import SwiftUI

struct DayPicker: View {
    var selected: Date?
    /// Days to highlight, e.g. dates the user already has flights.
    var marked: Set<DateComponents> = []
    var onPick: (Date) -> Void

    @State private var typed = ""
    @FocusState private var typing: Bool
    private let calendar = Calendar.current

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar").foregroundStyle(.secondary)
                        TextField("10/5, Friday or tomorrow", text: $typed)
                            .focused($typing)
                            .submitLabel(.go)
                            .autocorrectionDisabled()
                            .onSubmit { if let d = DayParser.parse(typed) { onPick(d) } }
                        if let d = DayParser.parse(typed) {
                            Button(d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) { onPick(d) }
                                .font(.subheadline.weight(.semibold))
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    ForEach(months, id: \.self) { month in
                        monthGrid(month).id(month)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .onAppear { proxy.scrollTo(startOfMonth(selected ?? .now), anchor: .top) }
        }
    }

    /// One month back, eleven ahead.
    private var months: [Date] {
        let first = startOfMonth(calendar.date(byAdding: .month, value: -1, to: .now)!)
        return (0..<13).compactMap { calendar.date(byAdding: .month, value: $0, to: first) }
    }

    private func startOfMonth(_ d: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: d))!
    }

    private func monthGrid(_ month: Date) -> some View {
        let days = calendar.range(of: .day, in: .month, for: month)!.count
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

        return VStack(alignment: .leading, spacing: 12) {
            (Text(month.formatted(.dateTime.month(.wide))).foregroundStyle(.primary)
             + Text(" " + month.formatted(.dateTime.year())).foregroundStyle(.secondary))
                .font(.title3.weight(.bold))
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                    Text(s.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach(1...days, id: \.self) { day in
                    let date = calendar.date(byAdding: .day, value: day - 1, to: month)!
                    dayCell(date)
                }
            }
        }
    }

    private func dayCell(_ date: Date) -> some View {
        let isToday = calendar.isDateInToday(date)
        let isSelected = selected.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let isMarked = marked.contains(calendar.dateComponents([.year, .month, .day], from: date))
        return Button { onPick(date) } label: {
            Text("\(calendar.component(.day, from: date))")
                .font(.body.weight(isToday || isSelected ? .bold : .regular))
                .monospacedDigit()
                .frame(width: 40, height: 40)
                .foregroundStyle(isSelected ? Color.white : .primary)
                .background {
                    if isSelected { Circle().fill(Color.accentColor) }
                    else if isToday { Circle().fill(Color(.tertiarySystemFill)) }
                }
                .overlay { if isMarked && !isSelected { Circle().strokeBorder(Color.accentColor, lineWidth: 2) } }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
    }
}

/// Understands quick ways of typing a day.
enum DayParser {
    static func parse(_ raw: String, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
        guard !text.isEmpty else { return nil }
        let today = calendar.startOfDay(for: now)
        func add(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }

        switch text {
        case "today", "hoje", "hoy": return today
        case "tomorrow", "amanha", "manana": return add(1)
        case "yesterday", "ontem", "ayer": return add(-1)
        default: break
        }

        // Weekday names, English / Portuguese / Spanish, full or 3 letters.
        let names: [[String]] = [
            ["sunday", "domingo"], ["monday", "segunda", "lunes"], ["tuesday", "terca", "martes"],
            ["wednesday", "quarta", "miercoles"], ["thursday", "quinta", "jueves"],
            ["friday", "sexta", "viernes"], ["saturday", "sabado"],
        ]
        for (i, group) in names.enumerated() where group.contains(where: { $0.hasPrefix(text) && text.count >= 3 }) {
            let wd = calendar.component(.weekday, from: today)
            var delta = (i + 1 - wd + 7) % 7
            if delta == 0 { delta = 7 }
            return add(delta)
        }

        // Numeric: d/m or m/d (by locale), optional year.
        let parts = text.split(whereSeparator: { "/.-".contains($0) }).compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        let dayFirst = !(locale.region?.identifier == "US")
        var day = dayFirst ? parts[0] : parts[1]
        var month = dayFirst ? parts[1] : parts[0]
        if month > 12, day <= 12 { swap(&day, &month) }
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        var year = parts.count > 2 ? parts[2] : calendar.component(.year, from: today)
        if year < 100 { year += 2000 }
        guard var date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        // Without a year, a day more than a month ago means next year.
        if parts.count == 2, date < add(-31) { date = calendar.date(byAdding: .year, value: 1, to: date)! }
        return date
    }
}
