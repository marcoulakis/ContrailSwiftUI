//
//  BookingDetailsView.swift
//  Contrail
//
//  Booking code, seat, seat type, class and reason for one flight.
//

import SwiftUI
import UIKit

enum BookingOptions {
    static let seatTypes: [(String, String)] = [
        ("Aisle", "figure.walk"), ("Middle", "person.3.fill"), ("Window", "window.vertical.closed"),
        ("Pilot", "airplane.circle.fill"), ("Captain", "star.circle.fill"), ("Jumpseat", "chair.fill"),
    ]
    /// Stored value, label, symbol.
    static let cabins: [(String, String, String)] = [
        ("Economy", "Economy", "e.circle.fill"), ("Premium Economy", "Premium Economy", "plus.circle.fill"),
        ("Business", "Business", "b.circle.fill"), ("First", "First Class", "f.circle.fill"),
        ("Private", "Private", "crown.fill"),
    ]
    static func seatSymbol(_ type: String) -> String {
        seatTypes.first { $0.0 == type }?.1 ?? "carseat.right.fill"
    }
    static let reasons: [(String, String)] = [
        ("Personal", "beach.umbrella.fill"), ("Business", "briefcase.fill"), ("Crew", "c.circle.fill"),
    ]
}

struct BookingDetailsView: View {
    @Bindable var flight: TrackedFlight
    var focusSeat = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?

    private enum Field { case code, seat }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section("Booking Code") {
                        InputRow(symbol: "ticket.fill") {
                            TextField("ABC123", text: upper($flight.confirmationCode))
                                .focused($focus, equals: .code)
                                .submitLabel(.next)
                                .onSubmit { focus = .seat }
                            Button("PASTE") { paste() }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color(.systemBackground))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color(.systemGray), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    section("Seat") {
                        InputRow(symbol: "carseat.right.fill") {
                            TextField("Seat", text: upper($flight.seat))
                                .focused($focus, equals: .seat)
                                .submitLabel(.done)
                        }
                        ChipFlow {
                            ForEach(BookingOptions.seatTypes, id: \.0) { value, symbol in
                                Chip(title: value, symbol: symbol, selected: flight.seatType == value) {
                                    flight.seatType = flight.seatType == value ? "" : value
                                }
                            }
                        }
                    }

                    section("Class") {
                        ChipFlow {
                            ForEach(BookingOptions.cabins, id: \.0) { value, label, symbol in
                                Chip(title: label, symbol: symbol, selected: flight.cabin == value) {
                                    flight.cabin = flight.cabin == value ? "" : value
                                }
                            }
                        }
                    }

                    section("Reason") {
                        ChipFlow {
                            ForEach(BookingOptions.reasons, id: \.0) { value, symbol in
                                Chip(title: value, symbol: symbol, selected: flight.flightReason == value) {
                                    flight.flightReason = flight.flightReason == value ? "" : value
                                }
                            }
                        }
                    }

                    section("Did You Fly?") {
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle("I didn't board this flight", isOn: Bindable(flight).notBoarded)
                            Text("For a trip you cancelled or missed while the flight still went. It stays in your list but doesn't count in your Passport.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Booking Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
            .onAppear { focus = focusSeat ? .seat : (flight.confirmationCode.isEmpty ? .code : nil) }
            .onDisappear { Task { await LiveActivities.update(flight) } }
        }
        // Keep the layout compact even with larger system text sizes.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
    }

    private func paste() {
        guard let p = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !p.isEmpty, p.count <= 12 else { return }
        flight.confirmationCode = p.uppercased()
        focus = .seat
    }

    private func upper(_ binding: Binding<String>) -> Binding<String> {
        Binding(get: { binding.wrappedValue },
                set: { binding.wrappedValue = $0.uppercased().replacingOccurrences(of: " ", with: "") })
    }
}

private struct InputRow<Content: View>: View {
    let symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.subheadline).foregroundStyle(.secondary).frame(width: 20)
            content
        }
        .font(.body)
        .textInputAutocapitalization(.characters)
        .autocorrectionDisabled()
        .padding(.horizontal, 14)
        .frame(minHeight: 42)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct Chip: View {
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline)
                .padding(.horizontal, 11).padding(.vertical, 6)
                .foregroundStyle(selected ? Color.accentColor : .primary)
                .background(selected ? Color.accentColor.opacity(0.18) : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? Color.accentColor : Color(.separator), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Wraps chips onto as many lines as needed.
struct ChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            let r = rows.count - 1
            rows[r].width += rows[r].items.isEmpty ? size.width : size.width + spacing
            rows[r].height = max(rows[r].height, size.height)
            rows[r].items.append(i)
        }
        return rows
    }
}
