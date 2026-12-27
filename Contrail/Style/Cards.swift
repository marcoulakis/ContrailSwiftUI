//
//  Cards.swift
//  Contrail
//
//  Building blocks for the flight page: outlined rounded cards, gate and
//  baggage chips, and stat columns.
//

import SwiftUI

/// An outlined, rounded card with an optional title, subtitle and accessory.
struct Card<Content: View, Accessory: View>: View {
    var title: String?
    var subtitle: String?
    var padding: CGFloat = 20
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if title != nil || subtitle != nil {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let title { Text(title).font(.title2.weight(.bold)) }
                        if let subtitle { Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 8)
                    accessory()
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(padding)
        .background(Color(.secondarySystemBackground).opacity(0.35), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color(.separator), lineWidth: 1))
    }
}

extension Card where Accessory == EmptyView {
    init(title: String? = nil, subtitle: String? = nil, padding: CGFloat = 20, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, subtitle: subtitle, padding: padding, accessory: { EmptyView() }, content: content)
    }
}

/// Yellow chip for gate or baggage belt, "--" when not known yet.
struct InfoChip: View {
    var symbol: String?
    var value: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: 20, weight: .heavy)) }
            Text(value ?? "--").font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.yellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// "Label / ⓘ value" column used in stat rows.
struct StatColumn: View {
    let title: String
    let symbol: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Label(value, systemImage: symbol).font(.title3.weight(.medium)).labelStyle(.titleAndIcon)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small round arrow badge for departure (↗) and arrival (↘).
struct DirectionBadge: View {
    let isDeparture: Bool
    var tint: Color = .secondary

    var body: some View {
        Image(systemName: isDeparture ? "arrow.up.right" : "arrow.down.right")
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(Color(.systemBackground))
            .frame(width: 20, height: 20)
            .background(tint, in: Circle())
    }
}
