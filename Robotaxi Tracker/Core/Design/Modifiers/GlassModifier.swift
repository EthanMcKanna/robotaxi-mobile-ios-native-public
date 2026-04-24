//
//  GlassModifier.swift
//  Robotaxi Tracker
//

import SwiftUI

// MARK: - Glass Card Modifier
struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = Theme.CornerRadius.large
    var borderWidth: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(Theme.Colors.glass)
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Theme.Colors.glassBorder, lineWidth: borderWidth)
            }
    }
}

// MARK: - Glow Modifier
struct GlowModifier: ViewModifier {
    var color: Color = Theme.Colors.goldPrimary
    var radius: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .shadow(color: color.opacity(0.5), radius: radius)
            .shadow(color: color.opacity(0.3), radius: radius * 2)
    }
}

// MARK: - Gold Gradient Text Modifier
struct GoldGradientTextModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(Theme.Gradients.gold)
    }
}

// MARK: - Card Modifier
struct CardModifier: ViewModifier {
    var padding: CGFloat = Theme.Spacing.lg
    var cornerRadius: CGFloat = Theme.CornerRadius.large

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Theme.Colors.cardBackground)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Theme.Colors.border, lineWidth: 1)
            }
    }
}

// MARK: - Skeleton Loading Modifier
struct SkeletonModifier: ViewModifier {
    @State private var isAnimating = false

    func body(content: Content) -> some View {
        content
            .overlay {
                LinearGradient(
                    colors: [
                        Theme.Colors.mutedBackground.opacity(0.3),
                        Theme.Colors.mutedBackground.opacity(0.5),
                        Theme.Colors.mutedBackground.opacity(0.3)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .offset(x: isAnimating ? 200 : -200)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.small))
            .onAppear {
                withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                    isAnimating = true
                }
            }
    }
}

// MARK: - Liquid Glass Card Modifier
struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = Theme.CornerRadius.xxl
    var tint: Color = .white

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.white.opacity(0.03))
                    .background {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(.ultraThinMaterial)
                            .opacity(0.35)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        tint.opacity(0.05),
                                        tint.opacity(0.015),
                                        Color.clear
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                    .overlay {
                        // Inner highlight edge
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.14),
                                        Color.white.opacity(0.05),
                                        Color.white.opacity(0.015)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 5)
    }
}

// MARK: - Elevated Glass Card Modifier
struct ElevatedGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = Theme.CornerRadius.xl
    var providerColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(Theme.Colors.glassElevated)
                    }
            }
            .overlay(alignment: .top) {
                // Provider-colored top edge glow
                if providerColor != .clear {
                    LinearGradient(
                        colors: [providerColor.opacity(0.25), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 4)
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: cornerRadius,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: cornerRadius
                        )
                    )
                }
            }
            .overlay {
                // Inner top highlight for depth
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [Theme.Colors.innerHighlight, .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                    .allowsHitTesting(false)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Theme.Colors.glassBorderElevated, lineWidth: 1)
            }
    }
}

// MARK: - View Extensions
extension View {
    func glassCard(cornerRadius: CGFloat = Theme.CornerRadius.large) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlass(cornerRadius: CGFloat = Theme.CornerRadius.xxl, tint: Color = .white) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    func elevatedGlassCard(
        cornerRadius: CGFloat = Theme.CornerRadius.xl,
        providerColor: Color = .clear
    ) -> some View {
        modifier(ElevatedGlassCardModifier(
            cornerRadius: cornerRadius,
            providerColor: providerColor
        ))
    }

    func glow(color: Color = Theme.Colors.goldPrimary, radius: CGFloat = 8) -> some View {
        modifier(GlowModifier(color: color, radius: radius))
    }

    func goldGradient() -> some View {
        modifier(GoldGradientTextModifier())
    }

    func card(padding: CGFloat = Theme.Spacing.lg, cornerRadius: CGFloat = Theme.CornerRadius.large) -> some View {
        modifier(CardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    func skeleton() -> some View {
        modifier(SkeletonModifier())
    }

    func applyShadow(_ style: Theme.ShadowStyle) -> some View {
        shadow(color: style.color, radius: style.radius, x: style.x, y: style.y)
    }
}
