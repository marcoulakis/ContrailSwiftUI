//
//  Holographic.swift
//  Contrail
//
//  Holographic foil, like a banknote or a scratch ticket: rainbow bands
//  over a guilloché pattern that sweep across as the phone tilts, and a
//  highlight that moves like light reflecting off the page.
//

import SwiftUI
import CoreMotion

/// How far the phone has tilted from the way it's being held, shared by
/// every foil on screen. The neutral pose follows the hand slowly, so
/// any grip is "flat" and only the movement changes the foil.
@MainActor @Observable
final class TiltMotion {
    static let shared = TiltMotion()
    private let manager = CMMotionManager()
    /// Left/right and toward/away, roughly -1...1, smoothed.
    private(set) var x: Double = 0
    private(set) var y: Double = 0
    /// False on the simulator or without a gyro: the foil drifts on its own.
    private(set) var available = false
    private var users = 0
    private var rest: (x: Double, y: Double)?
    private var raw: (x: Double, y: Double) = (0, 0)

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        available = true
        rest = nil
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let g = motion?.gravity else { return }
            MainActor.assumeIsolated { self?.update(gx: g.x, gy: g.y) }
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }

    private func update(gx: Double, gy: Double) {
        guard var r = rest else { rest = (gx, gy); return }
        // The neutral pose catches up over ~4 s, so holding still recenters.
        r.x += (gx - r.x) * 0.004
        r.y += (gy - r.y) * 0.004
        rest = r
        // Light smoothing takes the jitter out without feeling laggy.
        raw.x += ((gx - r.x) - raw.x) * 0.25
        raw.y += ((gy - r.y) - raw.y) * 0.25
        // ~20° of tilt is a full sweep; tanh eases into the ends.
        x = tanh(raw.x / 0.35)
        y = tanh(raw.y / 0.35)
    }
}

struct Holographic: ViewModifier {
    var intensity: Double = 1
    var cornerRadius: CGFloat = 0
    /// Round only the top corners (a page that continues below).
    var topOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let motion = TiltMotion.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                Group {
                    if reduceMotion {
                        HoloFoil(x: 0.2, y: -0.1)
                    } else if motion.available {
                        HoloFoil(x: motion.x, y: motion.y)
                    } else {
                        TimelineView(.animation) { ctx in
                            let t = ctx.date.timeIntervalSinceReferenceDate
                            HoloFoil(x: 0.6 * sin(t * 0.45), y: 0.4 * sin(t * 0.31))
                        }
                    }
                }
                .opacity(intensity)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: cornerRadius, bottomLeadingRadius: topOnly ? 0 : cornerRadius,
                                                  bottomTrailingRadius: topOnly ? 0 : cornerRadius, topTrailingRadius: cornerRadius,
                                                  style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onAppear { motion.start() }
            .onDisappear { motion.stop() }
    }
}

extension View {
    func holographic(intensity: Double = 1, cornerRadius: CGFloat = 0, topOnly: Bool = false) -> some View {
        modifier(Holographic(intensity: intensity, cornerRadius: cornerRadius, topOnly: topOnly))
    }
}

/// The foil itself for a tilt (x, y).
struct HoloFoil: View {
    let x: Double
    let y: Double

    private static let band: [Color] = [
        Color(red: 1, green: 0.45, blue: 0.75), Color(red: 1, green: 0.85, blue: 0.45), Color(red: 0.5, green: 1, blue: 0.7),
        Color(red: 0.4, green: 0.85, blue: 1), Color(red: 0.6, green: 0.5, blue: 1),
    ]
    /// Three repeats, so tilting sweeps several bands across the page.
    private static let rainbow = band + band + band + [band[0]]

    var body: some View {
        let m = min(1, hypot(x, y))
        // Bands slide diagonally, faster than the highlight: that
        // difference is what makes it read as foil, not a gradient.
        let rainbow = LinearGradient(colors: Self.rainbow,
                                     startPoint: UnitPoint(x: -1 + x * 0.9, y: -1 + y * 0.9),
                                     endPoint: UnitPoint(x: 2 + x * 0.9, y: 2 + y * 0.9))
        ZStack {
            rainbow.opacity(0.08 + 0.1 * m)
            rainbow.mask(Guilloche()).opacity(0.3 + 0.4 * m)
            // Light reflecting off the page moves against the tilt.
            RadialGradient(colors: [.white.opacity(0.18 + 0.22 * m), .clear],
                           center: UnitPoint(x: 0.5 - x * 0.7, y: 0.35 - y * 0.7),
                           startRadius: 0, endRadius: 280)
        }
        .hueRotation(.degrees((x - y) * 40))
        .blendMode(.screen)
    }
}

/// Banknote-style engraving: interlaced waves and a rosette.
struct Guilloche: View {
    var body: some View {
        Canvas { ctx, size in
            var waves = Path()
            let rows = Int(size.height / 9)
            for i in 0...rows {
                let base = CGFloat(i) * 9
                var x: CGFloat = 0
                waves.move(to: CGPoint(x: 0, y: base))
                while x <= size.width {
                    let y = base + 6 * sin(x / 26 + CGFloat(i) * 0.55) + 3 * sin(x / 9 + CGFloat(i))
                    waves.addLine(to: CGPoint(x: x, y: y))
                    x += 3
                }
            }
            ctx.stroke(waves, with: .color(.white.opacity(0.7)), lineWidth: 0.6)

            // Rosette in the top right, like the seal on a note.
            let center = CGPoint(x: size.width * 0.82, y: min(size.height * 0.3, 140))
            var rosette = Path()
            for ring in 0..<7 {
                let r0 = 34 + CGFloat(ring) * 9
                for step in 0...360 {
                    let a = CGFloat(step) * .pi / 180
                    let r = r0 + 7 * sin(a * 12 + CGFloat(ring) * 0.7)
                    let p = CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
                    step == 0 ? rosette.move(to: p) : rosette.addLine(to: p)
                }
            }
            ctx.stroke(rosette, with: .color(.white), lineWidth: 0.8)
        }
        .drawingGroup()
    }
}
