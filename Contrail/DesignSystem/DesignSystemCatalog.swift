//
//  DesignSystemCatalog.swift
//  Contrail Design System
//
//  A living reference of every token and component, reachable from
//  Settings → Design system. Handy for reviews and presentations.
//

import SwiftUI

struct DesignSystemCatalog: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ModalHeader(title: "Design system", subtitle: "Contrail tokens & components") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: CT.Space.xl) {
                    section("Color · surfaces & text") {
                        swatchGrid([
                            ("background", CT.Palette.background), ("surface", CT.Palette.surface),
                            ("surfaceRaised", CT.Palette.surfaceRaised), ("stroke", CT.Palette.stroke),
                            ("textPrimary", CT.Palette.textPrimary), ("textSecondary", CT.Palette.textSecondary),
                        ])
                    }
                    section("Color · brand") {
                        swatchGrid([("brand", CT.Palette.brand), ("brandDeep", CT.Palette.brandDeep), ("brandSoft", CT.Palette.brandSoft)])
                    }
                    section("Color · semantic tones") {
                        swatchGrid(Tone.allCases.map { ($0.name, $0.color) })
                        Text("Punctuality: under 15 min late is on time, under 45 min is a minor delay, above that a major delay.")
                            .font(CT.Typography.caption)
                            .foregroundStyle(CT.Palette.textSecondary)
                    }
                    section("Typography") {
                        VStack(alignment: .leading, spacing: CT.Space.m) {
                            typeRow("display", CT.Typography.display, "8,420 mi")
                            typeRow("code", CT.Typography.code, "GRU")
                            typeRow("time", CT.Typography.time, "2:32 PM")
                            typeRow("title", CT.Typography.title, "São Paulo → Madrid")
                            typeRow("headline", CT.Typography.headline, "Timeline")
                            typeRow("body", CT.Typography.body, "Gate pending")
                            typeRow("caption", CT.Typography.caption, "Updated 2m ago")
                            VStack(alignment: .leading, spacing: 2) {
                                Text("overline").font(CT.Typography.caption).foregroundStyle(CT.Palette.textTertiary)
                                Overline(text: "Upcoming · 3")
                            }
                        }
                        .ctCard()
                    }
                    section("Spacing & radius") {
                        HStack(alignment: .bottom, spacing: CT.Space.m) {
                            ForEach([("xs", CT.Space.xs), ("s", CT.Space.s), ("m", CT.Space.m), ("l", CT.Space.l), ("xl", CT.Space.xl), ("xxl", CT.Space.xxl)], id: \.0) { name, value in
                                VStack {
                                    RoundedRectangle(cornerRadius: 3).fill(CT.Palette.brand).frame(width: value, height: value)
                                    Text("\(name)\n\(Int(value))").font(CT.Typography.caption).multilineTextAlignment(.center)
                                }
                            }
                        }
                        HStack(spacing: CT.Space.m) {
                            ForEach([("chip", CT.Radius.chip), ("control", CT.Radius.control), ("card", CT.Radius.card)], id: \.0) { name, r in
                                RoundedRectangle(cornerRadius: r, style: .continuous)
                                    .stroke(CT.Palette.brand, lineWidth: 2)
                                    .frame(width: 70, height: 56)
                                    .overlay(Text("\(name) \(Int(r))").font(CT.Typography.caption))
                            }
                        }
                    }
                    section("Chips & tags") {
                        FlowRow {
                            StatusChip(text: "On time", tone: .onTime)
                            StatusChip(text: "Delayed 25m", tone: .minorDelay)
                            StatusChip(text: "Delayed 1h 40m", tone: .majorDelay)
                            StatusChip(text: "Canceled", tone: .canceled)
                            StatusChip(text: "En route", tone: .brand, filled: true)
                        }
                        HStack {
                            InfoTag(label: "Gate", value: "B12")
                            InfoTag(label: "Belt", value: "8", emphasized: true)
                            InfoTag(label: "Seat", value: "14C", icon: "chair.fill")
                            AirlineMark(code: "CT", size: 36)
                        }
                    }
                    section("Status bar") {
                        StatusBar(message: "On schedule · leaves in 1h 16m", tone: .onTime, tag: ("Gate", "B12"))
                        StatusBar(message: "Running 25m late", tone: .minorDelay)
                        StatusBar(message: "This flight was canceled", tone: .canceled)
                    }
                    section("Data") {
                        VStack(spacing: CT.Space.m) {
                            RouteProgress(fraction: 0.62)
                            HStack {
                                Metric(label: "Altitude", value: "36,000 ft")
                                Metric(label: "Speed", value: "455 kt")
                                Metric(label: "To go", value: "430 mi", tone: .onTime)
                            }
                        }
                        .ctCard()
                        HStack(spacing: CT.Space.m) {
                            StatTile(title: "Hours up", value: "126", icon: "clock.fill")
                            StatTile(title: "Airports", value: "18", icon: "mappin.circle.fill")
                        }
                    }
                    section("Controls") {
                        Button("Primary action") {}.buttonStyle(PrimaryButtonStyle())
                        HStack {
                            Button("Secondary") {}.buttonStyle(SecondaryButtonStyle())
                            IconButton(systemName: "gearshape.fill", label: "Icon") {}
                            IconButton(systemName: "plus", label: "Icon", prominent: true) {}
                        }
                        HStack {
                            ChoiceChip(title: "Today", selected: true) {}
                            ChoiceChip(title: "Tomorrow", selected: false) {}
                        }
                        TextField("Input field", text: .constant("")).ctInputField()
                    }
                    section("Tab bar") {
                        CTTabBar(selection: .constant(.flights)) {}.padding(.horizontal, -CT.Space.l)
                    }
                    section("Card") {
                        VStack(alignment: .leading, spacing: CT.Space.m) {
                            CardHeader(title: "Card header", icon: "square.stack.fill") {
                                Text("Accessory").font(CT.Typography.captionStrong).foregroundStyle(CT.Palette.brand)
                            }
                            Text("Cards use the surface color, a hairline stroke and the 22pt continuous radius.")
                                .font(CT.Typography.body)
                                .foregroundStyle(CT.Palette.textSecondary)
                        }
                        .ctCard()
                    }
                    section("Empty state") {
                        EmptyStateView(icon: "airplane.departure", title: "Nothing on the radar", message: "Explains what's missing and offers the next step.", actionTitle: "Add a flight") {}
                            .ctCard()
                    }
                }
                .padding(.horizontal, CT.Space.l + 4)
                .padding(.vertical, CT.Space.m)
            }
        }
        .ctModal()
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CT.Space.m) {
            Overline(text: title)
            content()
        }
    }

    private func swatchGrid(_ items: [(String, Color)]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: CT.Space.m)], spacing: CT.Space.m) {
            ForEach(items, id: \.0) { name, color in
                VStack(alignment: .leading, spacing: CT.Space.xs) {
                    RoundedRectangle(cornerRadius: CT.Radius.control, style: .continuous)
                        .fill(color)
                        .frame(height: 56)
                        .overlay(RoundedRectangle(cornerRadius: CT.Radius.control, style: .continuous).stroke(CT.Palette.stroke, lineWidth: 0.5))
                    Text(name).font(CT.Typography.captionStrong).foregroundStyle(CT.Palette.textPrimary)
                }
            }
        }
    }

    private func typeRow(_ name: String, _ font: Font, _ sample: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(CT.Typography.caption).foregroundStyle(CT.Palette.textTertiary)
            Text(sample).font(font).foregroundStyle(CT.Palette.textPrimary)
        }
    }
}

/// Simple wrapping row for chips.
struct FlowRow: Layout {
    var spacing: CGFloat = CT.Space.s

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

#Preview { DesignSystemCatalog() }
