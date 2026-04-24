//
//  ProviderSelectorView.swift
//  Robotaxi Tracker
//

import SwiftUI

// MARK: - Tesla Logo Shape
struct TeslaLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        // Tesla T logo - scaled to fit rect
        // Original viewBox is 24x24
        let scale = min(w, h) / 24.0

        path.move(to: CGPoint(x: 12 * scale, y: 0))
        path.addLine(to: CGPoint(x: 12 * scale, y: 17.5 * scale))
        path.addLine(to: CGPoint(x: 7 * scale, y: 5.5 * scale))
        path.addLine(to: CGPoint(x: 0, y: 5.5 * scale))
        path.addLine(to: CGPoint(x: 12 * scale, y: 24 * scale))
        path.addLine(to: CGPoint(x: 24 * scale, y: 5.5 * scale))
        path.addLine(to: CGPoint(x: 17 * scale, y: 5.5 * scale))
        path.addLine(to: CGPoint(x: 12 * scale, y: 17.5 * scale))
        path.addLine(to: CGPoint(x: 12 * scale, y: 0))
        path.closeSubpath()

        // Top arc
        path.move(to: CGPoint(x: 0, y: 4 * scale))
        path.addQuadCurve(to: CGPoint(x: 24 * scale, y: 4 * scale),
                          control: CGPoint(x: 12 * scale, y: -2 * scale))
        path.addLine(to: CGPoint(x: 24 * scale, y: 5 * scale))
        path.addQuadCurve(to: CGPoint(x: 0, y: 5 * scale),
                          control: CGPoint(x: 12 * scale, y: -1 * scale))
        path.closeSubpath()

        return path
    }
}

// MARK: - Tesla Logo View
struct TeslaLogo: View {
    var size: CGFloat = 16
    var color: Color = .white

    var body: some View {
        Image("tesla-logo")
            .resizable()
            .renderingMode(.template)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .foregroundStyle(color)
    }
}

// MARK: - Waymo Logo View
struct WaymoLogo: View {
    var size: CGFloat = 16
    var isSelected: Bool = false

    // Waymo brand colors
    private let waymoBlue = Color(hex: "0078ff")
    private let waymoTeal = Color(hex: "00e89d")

    var body: some View {
        Image("waymo-logo")
            .resizable()
            .renderingMode(isSelected ? .original : .template)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .foregroundStyle(isSelected ? .clear : Theme.Colors.textSecondary.opacity(0.7))
    }
}

// MARK: - Service Area Color
extension ServiceArea {
    var indicatorColor: Color {
        switch slug.lowercased() {
        case "austin":
            return Color(hex: "f59e0b") // Amber
        case "bay-area", "bayarea":
            return Color(hex: "3b82f6") // Blue
        case "phoenix":
            return Color(hex: "ef4444") // Red
        case "los-angeles", "losangeles":
            return Color(hex: "a855f7") // Purple
        case "atlanta":
            return Color(hex: "10b981") // Emerald
        case "san-francisco", "sanfrancisco":
            return Color(hex: "3b82f6") // Blue
        default:
            return Theme.Colors.goldPrimary
        }
    }
}

// MARK: - Provider City Selector
struct ProviderCitySelectorView: View {
    let selectedProvider: VehicleProvider
    let selectedArea: ServiceArea?
    let serviceAreas: [ServiceArea]
    let onProviderSelect: (VehicleProvider) -> Void
    let onAreaSelect: (ServiceArea) -> Void

    @Namespace private var animation
    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Provider Toggle Pills
            HStack(spacing: 0) {
                ForEach(VehicleProvider.allCases) { provider in
                    ProviderPill(
                        provider: provider,
                        isSelected: provider == selectedProvider,
                        namespace: animation,
                        onTap: { onProviderSelect(provider) }
                    )
                }
            }
            .padding(3)
            .background(Theme.Colors.mutedBackground)
            .clipShape(Capsule())

            // City Selector Button
            Menu {
                ForEach(serviceAreas.sorted { $0.name < $1.name }) { area in
                    Button {
                        Haptics.impact(.light)
                        onAreaSelect(area)
                    } label: {
                        HStack {
                            Circle()
                                .fill(area.indicatorColor)
                                .frame(width: 8, height: 8)
                            Text(area.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    if let area = selectedArea {
                        // City indicator dot
                        Circle()
                            .fill(area.indicatorColor)
                            .frame(width: 6, height: 6)

                        Text(area.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.Colors.textPrimary)
                    } else {
                        Text("Select City")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.vertical, 10)
                .background(Theme.Colors.mutedBackground)
                .clipShape(Capsule())
            }
            .animation(Theme.Animation.fast, value: selectedArea?.id)

            Spacer()
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
    }
}

// MARK: - Provider Pill
struct ProviderPill: View {
    let provider: VehicleProvider
    let isSelected: Bool
    var namespace: Namespace.ID
    let onTap: () -> Void

    var body: some View {
        Button {
            Haptics.impact(.light)
            onTap()
        } label: {
            HStack(spacing: 6) {
                Group {
                    if provider == .tesla {
                        TeslaLogo(
                            size: 12,
                            color: isSelected ? .white : Theme.Colors.textMuted
                        )
                    } else {
                        WaymoLogo(
                            size: 14,
                            isSelected: isSelected
                        )
                    }
                }
                .frame(width: 14, height: 14)

                Text(provider.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : Theme.Colors.textMuted)
            }
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule()
                        .fill(provider.primaryColor)
                        .matchedGeometryEffect(id: "providerPill", in: namespace)
                }
            }
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
    }
}


// MARK: - Legacy Provider Selector (for backwards compatibility)
struct ProviderSelectorView: View {
    let selectedProvider: VehicleProvider
    let onSelect: (VehicleProvider) -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            ForEach(VehicleProvider.allCases) { provider in
                ProviderButton(
                    provider: provider,
                    isSelected: provider == selectedProvider,
                    onTap: { onSelect(provider) }
                )
            }
        }
    }
}

// MARK: - Provider Button (Legacy)
struct ProviderButton: View {
    let provider: VehicleProvider
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Theme.Spacing.sm) {
                Group {
                    if provider == .tesla {
                        TeslaLogo(
                            size: 18,
                            color: isSelected ? provider.primaryColor : Theme.Colors.textSecondary
                        )
                    } else {
                        WaymoLogo(
                            size: 20,
                            isSelected: isSelected
                        )
                    }
                }

                Text(provider.displayName)
                    .font(Theme.Typography.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.md)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                        .fill(provider.primaryColor.opacity(0.2))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                .strokeBorder(provider.primaryColor, lineWidth: 2)
                        }
                } else {
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                        .fill(Theme.Colors.glass)
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
                        }
                }
            }
            .foregroundStyle(isSelected ? provider.primaryColor : Theme.Colors.textSecondary)
        }
        .buttonStyle(.plain)
        .animation(Theme.Animation.fast, value: isSelected)
    }
}

#Preview {
    VStack(spacing: 40) {
        ProviderCitySelectorView(
            selectedProvider: .tesla,
            selectedArea: .austin,
            serviceAreas: [.austin, .bayArea],
            onProviderSelect: { _ in },
            onAreaSelect: { _ in }
        )

        ProviderCitySelectorView(
            selectedProvider: .waymo,
            selectedArea: .phoenix,
            serviceAreas: [.phoenix, .losAngeles],
            onProviderSelect: { _ in },
            onAreaSelect: { _ in }
        )
    }
    .padding()
    .background(Color.black)
}
