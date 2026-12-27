//
//  PlaneIcon.swift
//  Contrail
//
//  Contrail's own little airplane, drawn top-down and pointing north, with
//  themeable liveries. Used on the map, in flight rows and the live accessory.
//

import SwiftUI

enum PlaneTheme: String, CaseIterable, Identifiable {
    case classic, sky, sunset, forest, midnight, candy, gold

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classic: "Classic"
        case .sky: "Sky"
        case .sunset: "Sunset"
        case .forest: "Forest"
        case .midnight: "Midnight"
        case .candy: "Candy"
        case .gold: "Gold"
        }
    }

    /// Fuselage, wings, tail and accent (cockpit + stripe) colors.
    var colors: (body: Color, wings: Color, tail: Color, accent: Color) {
        switch self {
        case .classic: (.white, Color(white: 0.86), .accentColor, .accentColor)
        case .sky: (Color(red: 0.55, green: 0.80, blue: 1.0), Color(red: 0.30, green: 0.62, blue: 0.95), .white, .white)
        case .sunset: (Color(red: 1.0, green: 0.62, blue: 0.30), Color(red: 0.95, green: 0.36, blue: 0.36), Color(red: 0.62, green: 0.25, blue: 0.62), .white)
        case .forest: (Color(red: 0.86, green: 0.93, blue: 0.84), Color(red: 0.25, green: 0.55, blue: 0.36), Color(red: 0.15, green: 0.40, blue: 0.25), Color(red: 0.95, green: 0.78, blue: 0.30))
        case .midnight: (Color(red: 0.16, green: 0.18, blue: 0.28), Color(red: 0.24, green: 0.27, blue: 0.40), Color(red: 0.55, green: 0.48, blue: 1.0), Color(red: 0.55, green: 0.85, blue: 1.0))
        case .candy: (Color(red: 1.0, green: 0.82, blue: 0.90), Color(red: 0.62, green: 0.85, blue: 1.0), Color(red: 1.0, green: 0.45, blue: 0.70), Color(red: 0.55, green: 0.40, blue: 0.95))
        case .gold: (Color(red: 0.98, green: 0.90, blue: 0.62), Color(red: 0.86, green: 0.68, blue: 0.25), Color(red: 0.20, green: 0.20, blue: 0.22), Color(red: 0.20, green: 0.20, blue: 0.22))
        }
    }

    static let storageKey = "planeTheme"
}

/// The airplane drawing. `heading` is in degrees, 0 = north (up), 90 = east.
struct PlaneIcon: View {
    var theme: PlaneTheme
    var size: CGFloat = 28
    var heading: Double = 0

    var body: some View {
        let c = theme.colors
        let outline = Color.black.opacity(0.28)
        ZStack {
            PlanePart.wings.fill(c.wings)
            PlanePart.tail.fill(c.tail)
            PlanePart.fuselage.fill(c.body)
            PlanePart.stripe.fill(c.accent)
            PlanePart.cockpit.fill(c.accent)
            PlanePart.outline.stroke(outline, lineWidth: max(0.6, size / 40))
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(heading))
        .accessibilityHidden(true)
    }
}

/// The plane as reads-from-the-theme user preference.
struct ThemedPlane: View {
    @AppStorage(PlaneTheme.storageKey) private var theme: PlaneTheme = .classic
    var size: CGFloat = 28
    var heading: Double = 0

    var body: some View { PlaneIcon(theme: theme, size: size, heading: heading) }
}

/// Plane geometry in a unit square, nose at the top.
private enum PlanePart: Shape {
    case fuselage, wings, tail, cockpit, stripe, outline

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }

        switch self {
        case .fuselage:
            return Path(roundedRect: CGRect(x: rect.minX + 0.425 * w, y: rect.minY + 0.03 * h, width: 0.15 * w, height: 0.93 * h),
                        cornerSize: CGSize(width: 0.075 * w, height: 0.11 * h))
        case .wings:
            var path = Path()
            path.addLines([p(0.44, 0.36), p(0.03, 0.55), p(0.03, 0.62), p(0.44, 0.52)])
            path.closeSubpath()
            path.addLines([p(0.56, 0.36), p(0.97, 0.55), p(0.97, 0.62), p(0.56, 0.52)])
            path.closeSubpath()
            // Engines under each wing.
            path.addRoundedRect(in: CGRect(x: rect.minX + 0.22 * w, y: rect.minY + 0.42 * h, width: 0.07 * w, height: 0.12 * h),
                                cornerSize: CGSize(width: 0.035 * w, height: 0.03 * h))
            path.addRoundedRect(in: CGRect(x: rect.minX + 0.71 * w, y: rect.minY + 0.42 * h, width: 0.07 * w, height: 0.12 * h),
                                cornerSize: CGSize(width: 0.035 * w, height: 0.03 * h))
            return path
        case .tail:
            var path = Path()
            path.addLines([p(0.45, 0.80), p(0.26, 0.91), p(0.26, 0.96), p(0.45, 0.91)])
            path.closeSubpath()
            path.addLines([p(0.55, 0.80), p(0.74, 0.91), p(0.74, 0.96), p(0.55, 0.91)])
            path.closeSubpath()
            return path
        case .cockpit:
            return Path(ellipseIn: CGRect(x: rect.minX + 0.455 * w, y: rect.minY + 0.08 * h, width: 0.09 * w, height: 0.07 * h))
        case .stripe:
            return Path(CGRect(x: rect.minX + 0.425 * w, y: rect.minY + 0.66 * h, width: 0.15 * w, height: 0.05 * h))
        case .outline:
            var path = PlanePart.fuselage.path(in: rect)
            path.addPath(PlanePart.wings.path(in: rect))
            path.addPath(PlanePart.tail.path(in: rect))
            return path
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        HStack(spacing: 16) {
            ForEach(PlaneTheme.allCases) { PlaneIcon(theme: $0, size: 44) }
        }
        PlaneIcon(theme: .sunset, size: 120, heading: 45)
    }
    .padding()
    .background(Color(.systemGroupedBackground))
}
