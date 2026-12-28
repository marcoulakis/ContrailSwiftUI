//
//  Holographic.swift
//  Contrail
//
//  Holographic foil, like a banknote or a scratch ticket: an iridescent
//  rainbow over a guilloché pattern that shifts as the phone tilts (and
//  drifts slowly on its own), with a soft shine and a slight 3D lean.
//

import SwiftUI
import CoreMotion

/// Device tilt, shared by every foil on screen.
@MainActor @Observable
final class TiltMotion {
    static let shared = TiltMotion()
    private let manager = CMMotionManager()
    /// Left/right and toward/away, each -1...1.
    private(set) var roll: Double = 0
    private(set) var pitch: Double = 0
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let a = motion?.attitude else { return }
            MainActor.assumeIsolated {
                // Phones are usually held ~40° from flat: that's the rest pose.
                self?.roll = max(-1, min(1, a.roll / 0.7))
                self?.pitch = max(-1, min(1, (a.pitch - 0.7) / 0.7))
            }
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates() }
    }
}

struct Holographic: ViewModifier {
    var intensity: Double = 1
    /// Degrees the view leans at full tilt.
    var lean: Double = 3
    var cornerRadius: CGFloat = 0
    /// Round only the top corners (a page that continues below).
    var topOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let motion = TiltMotion.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                TimelineView(.animation(paused: reduceMotion)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    HoloFoil(x: motion.roll + 0.45 * sin(t * 0.5), y: motion.pitch + 0.45 * cos(t * 0.37))
                }
                .opacity(intensity)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: cornerRadius, bottomLeadingRadius: topOnly ? 0 : cornerRadius,
                                                  bottomTrailingRadius: topOnly ? 0 : cornerRadius, topTrailingRadius: cornerRadius,
                                                  style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .rotation3DEffect(.degrees(reduceMotion ? 0 : motion.roll * lean), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .rotation3DEffect(.degrees(reduceMotion ? 0 : -motion.pitch * lean), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .onAppear { motion.start() }
            .onDisappear { motion.stop() }
    }
}

extension View {
    func holographic(intensity: Double = 1, lean: Double = 3, cornerRadius: CGFloat = 0, topOnly: Bool = false) -> some View {
        modifier(Holographic(intensity: intensity, lean: lean, cornerRadius: cornerRadius, topOnly: topOnly))
    }
}

/// The foil itself for a tilt (x, y).
struct HoloFoil: View {
    let x: Double
    let y: Double

    private static let rainbow: [Color] = [
        Color(red: 1, green: 0.45, blue: 0.75), Color(red: 1, green: 0.85, blue: 0.45), Color(red: 0.5, green: 1, blue: 0.7),
        Color(red: 0.4, green: 0.85, blue: 1), Color(red: 0.6, green: 0.5, blue: 1), Color(red: 1, green: 0.45, blue: 0.75),
        Color(red: 1, green: 0.85, blue: 0.45), Color(red: 0.4, green: 0.85, blue: 1),
    ]

    var body: some View {
        let rainbow = LinearGradient(colors: Self.rainbow,
                                     startPoint: UnitPoint(x: -0.6 + x * 0.6, y: -0.4 + y * 0.5),
                                     endPoint: UnitPoint(x: 1.6 + x * 0.6, y: 1.4 + y * 0.5))
        ZStack {
            // A light iridescent wash over everything…
            rainbow.opacity(0.16)
            // …brighter where the engraved lines are.
            rainbow.mask(Guilloche()).opacity(0.55)
            // A shine band sliding across with the tilt.
            LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .white.opacity(0.35), location: 0.5),
                                   .init(color: .clear, location: 0.65)],
                           startPoint: UnitPoint(x: -0.5 + x * 0.9, y: 0), endPoint: UnitPoint(x: 1.5 + x * 0.9, y: 1))
        }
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
