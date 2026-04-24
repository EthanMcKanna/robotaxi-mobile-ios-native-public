//
//  Theme.swift
//  Robotaxi Tracker
//

import SwiftUI

enum Theme {
    // MARK: - Colors
    enum Colors {
        // Background colors
        static let background = Color.black
        static let cardBackground = Color(hex: "0a0a0a")
        static let secondaryBackground = Color(hex: "1a1a1a")
        static let mutedBackground = Color(hex: "262626")

        // Primary accent - Cool Silver
        static let goldPrimary = Color(hex: "A8B8D0")
        static let goldSecondary = Color(hex: "D0DCF0")

        // Provider colors
        static let teslaRed = Color(hex: "cc0000")
        static let teslaAmber = Color(hex: "f59e0b")
        static let waymoTeal = Color(hex: "00a896")
        static let waymoBlue = Color(hex: "3b82f6")

        // Glass effect colors
        static let glass = Color.white.opacity(0.05)
        static let glassBorder = Color.white.opacity(0.1)
        static let glassHighlight = Color.white.opacity(0.15)
        static let glassElevated = Color.white.opacity(0.07)
        static let glassBorderElevated = Color.white.opacity(0.12)
        static let innerHighlight = Color.white.opacity(0.03)

        // Text colors
        static let textPrimary = Color.white
        static let textSecondary = Color(hex: "a1a1aa") // zinc-400
        static let textMuted = Color(hex: "71717a") // zinc-500

        // Status colors
        static let available = Color(hex: "10b981") // green
        static let busy = Color(hex: "f59e0b") // amber
        static let highDemand = Color(hex: "ef4444") // red

        // Border colors
        static let border = Color(hex: "27272a") // zinc-800
        static let borderLight = Color(hex: "3f3f46") // zinc-700
    }

    // MARK: - Gradients
    enum Gradients {
        static let gold = LinearGradient(
            colors: [Colors.goldPrimary, Colors.goldSecondary],
            startPoint: .leading,
            endPoint: .trailing
        )

        static let goldVertical = LinearGradient(
            colors: [Colors.goldPrimary, Colors.goldSecondary],
            startPoint: .top,
            endPoint: .bottom
        )

        static let tesla = LinearGradient(
            colors: [Colors.teslaRed, Colors.teslaAmber],
            startPoint: .leading,
            endPoint: .trailing
        )

        static let waymo = LinearGradient(
            colors: [Colors.waymoTeal, Colors.waymoTeal.opacity(0.7)],
            startPoint: .leading,
            endPoint: .trailing
        )

        static let glass = LinearGradient(
            colors: [Colors.glassHighlight, Colors.glass],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - Typography
    enum Typography {
        static let largeTitle = Font.system(size: 34, weight: .bold, design: .rounded)
        static let title = Font.system(size: 28, weight: .bold, design: .rounded)
        static let title2 = Font.system(size: 22, weight: .semibold, design: .rounded)
        static let title3 = Font.system(size: 20, weight: .semibold, design: .rounded)
        static let headline = Font.system(size: 17, weight: .semibold)
        static let body = Font.system(size: 17, weight: .regular)
        static let callout = Font.system(size: 16, weight: .regular)
        static let subheadline = Font.system(size: 15, weight: .regular)
        static let footnote = Font.system(size: 13, weight: .regular)
        static let caption = Font.system(size: 12, weight: .regular)
        static let caption2 = Font.system(size: 11, weight: .regular)

        // Monospace for numbers/stats
        static let statLarge = Font.system(size: 36, weight: .bold, design: .monospaced)
        static let statMedium = Font.system(size: 24, weight: .bold, design: .monospaced)
        static let statSmall = Font.system(size: 18, weight: .semibold, design: .monospaced)
    }

    // MARK: - Spacing
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
    }

    // MARK: - Corner Radius
    enum CornerRadius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let full: CGFloat = 9999
        static let segment: CGFloat = 14
    }

    // MARK: - Shadows
    enum Shadows {
        static let small = ShadowStyle(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
        static let medium = ShadowStyle(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
        static let large = ShadowStyle(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
        static let glow = ShadowStyle(color: Colors.goldPrimary.opacity(0.3), radius: 8, x: 0, y: 0)
    }

    struct ShadowStyle {
        let color: Color
        let radius: CGFloat
        let x: CGFloat
        let y: CGFloat
    }

    // MARK: - Animation
    enum Animation {
        static let fast = SwiftUI.Animation.easeInOut(duration: 0.15)
        static let normal = SwiftUI.Animation.easeInOut(duration: 0.25)
        static let slow = SwiftUI.Animation.easeInOut(duration: 0.4)
        static let spring = SwiftUI.Animation.spring(response: 0.35, dampingFraction: 0.7)
        static let bounce = SwiftUI.Animation.spring(response: 0.4, dampingFraction: 0.6)
        static let stagger = SwiftUI.Animation.spring(response: 0.4, dampingFraction: 0.75)
    }
}
