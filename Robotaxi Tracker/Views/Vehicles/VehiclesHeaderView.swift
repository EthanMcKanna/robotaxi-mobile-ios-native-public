//
//  VehiclesHeaderView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct VehiclesHeaderView: View {
    let selectedProvider: VehicleProvider
    let selectedArea: ServiceArea?
    let serviceAreas: [ServiceArea]
    let onProviderSelect: (VehicleProvider) -> Void
    let onAreaSelect: (ServiceArea) -> Void
    var showCybercabLink: Bool = false
    @State private var titleVisible = false
    @State private var controlsVisible = false
    @Namespace private var providerAnimation

    // Grey gradient for the title - matches HomeHeaderView
    private let greyGradient = LinearGradient(
        colors: [
            Color.white,
            Color(hex: "a1a1aa")
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        VStack(spacing: Theme.Spacing.sm) {
            HStack(alignment: .center, spacing: Theme.Spacing.md) {
                Text("Vehicles")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(greyGradient)
                    .opacity(titleVisible ? 1 : 0)
                    .offset(x: titleVisible ? 0 : -10)

                Spacer()

                if showCybercabLink {
                    NavigationLink {
                        CybercabView()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("Cybercab")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(Theme.Colors.teslaAmber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .modifier(VehiclesFloatingCapsuleStyle(tint: Theme.Colors.teslaAmber))
                    }
                    .buttonStyle(.plain)
                    .opacity(titleVisible ? 1 : 0)
                    .scaleEffect(titleVisible ? 1 : 0.95)
                }
            }

            HStack(spacing: Theme.Spacing.sm) {
                HStack(spacing: 0) {
                    ForEach(VehicleProvider.allCases) { provider in
                        Button {
                            Haptics.impact(.light)
                            onProviderSelect(provider)
                        } label: {
                            HStack(spacing: 5) {
                                Group {
                                    if provider == .tesla {
                                        TeslaLogo(
                                            size: 11,
                                            color: provider == selectedProvider
                                                ? .white
                                                : Theme.Colors.textMuted.opacity(0.6)
                                        )
                                    } else {
                                        WaymoLogo(size: 13, isSelected: provider == selectedProvider)
                                    }
                                }
                                .frame(width: 13, height: 13)

                                Text(provider.displayName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(
                                        provider == selectedProvider
                                            ? .white
                                            : Theme.Colors.textMuted
                                    )
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background {
                                if provider == selectedProvider {
                                    Capsule()
                                        .fill(provider.primaryColor.opacity(0.85))
                                        .matchedGeometryEffect(id: "providerPill", in: providerAnimation)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .modifier(VehiclesFloatingCapsuleStyle())
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selectedProvider)

                Spacer()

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
                            Circle()
                                .fill(area.indicatorColor)
                                .frame(width: 6, height: 6)

                            Text(area.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textPrimary)
                        } else {
                            Text("Select City")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .padding(3)
                    .modifier(VehiclesFloatingCapsuleStyle())
                }
                .animation(Theme.Animation.fast, value: selectedArea?.id)
            }
            .opacity(controlsVisible ? 1 : 0)
            .offset(y: controlsVisible ? 0 : 6)
        }
        .padding(.vertical, Theme.Spacing.md)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.05)) {
                titleVisible = true
            }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.85).delay(0.12)) {
                controlsVisible = true
            }
        }
    }
}

private struct VehiclesFloatingCapsuleStyle: ViewModifier {
    var tint: Color? = nil

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if let tint {
                content
                    .glassEffect(.regular.tint(tint.opacity(0.16)).interactive(), in: .capsule)
            } else {
                content
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
        } else {
            content
                .background(.regularMaterial, in: Capsule())
                .background {
                    if let tint {
                        Capsule().fill(tint.opacity(0.12))
                    }
                }
                .overlay {
                    Capsule()
                        .strokeBorder(
                            tint.map { $0.opacity(0.32) } ?? Theme.Colors.glassBorder,
                            lineWidth: 1
                        )
                }
        }
    }
}

#Preview {
    VStack {
        VehiclesHeaderView(
            selectedProvider: .tesla,
            selectedArea: .austin,
            serviceAreas: [.austin, .bayArea],
            onProviderSelect: { _ in },
            onAreaSelect: { _ in }
        )
        Spacer()
    }
    .background(Color.black)
}
