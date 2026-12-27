//
//  Tokens.swift
//  Contrail Design System
//
//  Every color, type style, spacing step and radius in the app comes from here.
//  Colors adapt to light and dark mode.
//

import SwiftUI
import UIKit

enum CT {
    // MARK: Color

    enum Palette {
        // Surfaces
        static let background = Color(light: 0xF4F3F8, dark: 0x0E0F16)
        static let surface = Color(light: 0xFFFFFF, dark: 0x181A24)
        static let surfaceRaised = Color(light: 0xEEECF5, dark: 0x232635)
        static let stroke = Color(light: 0xE2DFEB, dark: 0x2D3042)

        // Text
        static let textPrimary = Color(light: 0x16151F, dark: 0xF4F3FA)
        static let textSecondary = Color(light: 0x6B6880, dark: 0x9C99B3)
        static let textTertiary = Color(light: 0xA3A0B5, dark: 0x5F5C75)

        // Brand: "dusk violet"
        static let brand = Color(light: 0x5B4BDB, dark: 0x8C7CFF)
        static let brandDeep = Color(light: 0x2E2580, dark: 0x3A2F9E)
        static let brandSoft = Color(light: 0xE9E6FB, dark: 0x262147)
        static let onBrand = Color.white

        // Semantic: punctuality and state
        static let onTime = Color(light: 0x168F5E, dark: 0x3DDC97)
        static let minorDelay = Color(light: 0xC77700, dark: 0xFFB547)
        static let majorDelay = Color(light: 0xD23F35, dark: 0xFF6B5E)
        static let canceled = Color(light: 0xA8203A, dark: 0xFF4D6A)
        static let neutral = Color(light: 0x6B6880, dark: 0x9C99B3)

        // Map
        static let route = brand
        static let routeHalo = Color(light: 0x5B4BDB, dark: 0x8C7CFF).opacity(0.28)
    }

    // MARK: Type

    enum Typography {
        /// Hero numbers (Logbook total distance).
        static let display = Font.system(size: 40, weight: .bold, design: .rounded)
        /// Airport codes on detail and cards.
        static let code = Font.system(size: 30, weight: .heavy, design: .rounded)
        static let codeSmall = Font.system(size: 22, weight: .heavy, design: .rounded)
        /// Clock times.
        static let time = Font.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit()
        static let timeSmall = Font.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit()
        static let title = Font.system(size: 22, weight: .bold, design: .rounded)
        static let headline = Font.system(size: 17, weight: .semibold, design: .rounded)
        static let body = Font.system(size: 15, weight: .regular)
        static let bodyStrong = Font.system(size: 15, weight: .semibold)
        static let caption = Font.system(size: 12, weight: .regular)
        static let captionStrong = Font.system(size: 12, weight: .semibold)
        /// Small uppercase labels above content.
        static let overline = Font.system(size: 11, weight: .bold, design: .rounded)
        static let metric = Font.system(size: 17, weight: .bold, design: .rounded).monospacedDigit()
    }

    // MARK: Layout

    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let chip: CGFloat = 8
        static let control: CGFloat = 14
        static let card: CGFloat = 22
        static let sheet: CGFloat = 28
    }

    enum Motion {
        static let standard = Animation.spring(response: 0.42, dampingFraction: 0.86)
        static let quick = Animation.easeOut(duration: 0.18)
    }
}

extension Color {
    /// A color that switches between two hex values with the interface style.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
