//
//  VehicleRankingsSectionView.swift
//  Robotaxi Tracker
//

import SwiftUI
import UIKit

// MARK: - Vehicle Rankings Sort Option
enum VehicleRankingSortOption: String, CaseIterable {
    case recentlyDiscovered = "Recently Discovered"
    case recentlySpotted = "Recently Spotted"

    var description: String {
        switch self {
        case .recentlyDiscovered:
            return "Newest vehicles added to the fleet"
        case .recentlySpotted:
            return "Most recently seen on the road"
        }
    }
}

// MARK: - Vehicle Rankings Section View
struct VehicleRankingsSectionView: View {
    let vehicles: [Vehicle]
    let isLoading: Bool
    var maxColumns: Int = 4
    @Binding var sortOption: VehicleRankingSortOption
    @Binding var selectedTab: Tab
    @Environment(\.appLayoutContext) private var layout

    private var gridColumns: [GridItem] {
        layout.adaptiveGridColumns(
            minCardWidth: 180,
            spacing: Theme.Spacing.md,
            minColumns: 2,
            maxColumns: maxColumns
        )
    }

    @Namespace private var sortAnimation

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            // Header
            HStack(alignment: .center) {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.goldPrimary)
                        .frame(width: 24, height: 24)
                        .background(Theme.Colors.goldPrimary.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Vehicle Rankings")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.Colors.textPrimary)

                        Text(sortOption.description)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }

                Spacer()

                Button {
                    selectedTab = .vehicles
                } label: {
                    HStack(spacing: 4) {
                        Text("View All")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
            }

            // Sort Pills
            HStack(spacing: 0) {
                ForEach(VehicleRankingSortOption.allCases, id: \.self) { option in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            sortOption = option
                        }
                    } label: {
                        Text(option.rawValue)
                            .font(.system(size: 12, weight: sortOption == option ? .bold : .medium))
                            .padding(.horizontal, Theme.Spacing.md)
                            .padding(.vertical, 7)
                            .background {
                                if sortOption == option {
                                    Capsule()
                                        .fill(Color.white.opacity(0.12))
                                        .overlay {
                                            Capsule()
                                                .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                                        }
                                        .matchedGeometryEffect(id: "sortPill", in: sortAnimation)
                                }
                            }
                            .foregroundStyle(
                                sortOption == option
                                    ? Theme.Colors.textPrimary
                                    : Theme.Colors.textMuted
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.white.opacity(0.04))
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
            }

            // Vehicle count subtitle
            if !vehicles.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 4))
                        .foregroundStyle(Theme.Colors.textMuted.opacity(0.5))
                    Text("Showing top \(min(vehicles.count, 6)) of \(vehicles.count) vehicles")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted.opacity(0.7))
                }
            }

            // Vehicle Grid
            if isLoading && vehicles.isEmpty {
                // Loading skeleton
                LazyVGrid(columns: gridColumns, spacing: Theme.Spacing.md) {
                    ForEach(0..<6, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                            .fill(Color.white.opacity(0.03))
                            .frame(height: 200)
                            .overlay {
                                RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                            }
                            .skeleton()
                    }
                }
            } else if vehicles.isEmpty {
                // Empty state
                VStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "car.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Theme.Colors.textMuted.opacity(0.3))

                    Text("No vehicles found")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted.opacity(0.7))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Spacing.xxxl)
                .background {
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.large)
                        .fill(Color.white.opacity(0.02))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.CornerRadius.large)
                                .strokeBorder(Color.white.opacity(0.06), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                        }
                }
            } else {
                LazyVGrid(columns: gridColumns, spacing: Theme.Spacing.md) {
                    ForEach(vehicles.prefix(6)) { vehicle in
                        NavigationLink {
                            VehicleDetailView(vehicle: vehicle)
                        } label: {
                            VehicleRankingCardView(vehicle: vehicle)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { Haptics.impact(.light) })
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .liquidGlass()
    }
}

#Preview {
    ScrollView {
        VehicleRankingsSectionView(
            vehicles: [
                Vehicle(
                    id: "1",
                    plateNumber: "ABC1234",
                    color: "Pearl White",
                    interiorColor: "Black",
                    vehicleModel: "model_y",
                    provider: .tesla,
                    firstSpotted: Date().addingTimeInterval(-86400 * 30),
                    lastSpotted: Date().addingTimeInterval(-86400),
                    totalTrips: 5,
                    serviceAreaId: nil,
                    isTestVehicle: false,
                    isUnsupervisedPassenger: nil,
                    spottedBy: nil
                ),
                Vehicle(
                    id: "2",
                    plateNumber: "XYZ9876",
                    color: "Diamond Black",
                    interiorColor: "White",
                    vehicleModel: "model_y",
                    provider: .tesla,
                    firstSpotted: Date().addingTimeInterval(-86400 * 7),
                    lastSpotted: Date(),
                    totalTrips: 10,
                    serviceAreaId: nil,
                    isTestVehicle: false,
                    isUnsupervisedPassenger: nil,
                    spottedBy: nil
                ),
                Vehicle(
                    id: "3",
                    plateNumber: "DEF5678",
                    color: "Ultra Red",
                    interiorColor: "Black",
                    vehicleModel: "cybercab",
                    provider: .tesla,
                    firstSpotted: Date().addingTimeInterval(-86400 * 3),
                    lastSpotted: Date().addingTimeInterval(-3600),
                    totalTrips: 0,
                    serviceAreaId: nil,
                    isTestVehicle: true,
                    isUnsupervisedPassenger: nil,
                    spottedBy: nil
                ),
                Vehicle(
                    id: "4",
                    plateNumber: "GHI9012",
                    color: "Quicksilver",
                    interiorColor: "White",
                    vehicleModel: "model_y",
                    provider: .tesla,
                    firstSpotted: Date().addingTimeInterval(-86400 * 14),
                    lastSpotted: nil,
                    totalTrips: 2,
                    serviceAreaId: nil,
                    isTestVehicle: false,
                    isUnsupervisedPassenger: nil,
                    spottedBy: nil
                )
            ],
            isLoading: false,
            sortOption: .constant(.recentlyDiscovered),
            selectedTab: .constant(.home)
        )
        .padding()
    }
    .background(Color.black)
}
