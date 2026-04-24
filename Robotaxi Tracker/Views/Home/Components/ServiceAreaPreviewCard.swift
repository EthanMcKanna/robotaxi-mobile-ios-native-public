//
//  ServiceAreaPreviewCard.swift
//  Robotaxi Tracker
//

import SwiftUI

struct ServiceAreaPreviewCard: View {
    let area: ServiceAreaStats

    var body: some View {
        HStack(spacing: Theme.Spacing.lg) {
            // Area Info
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(area.serviceAreaName)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(areaDescription)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer()

            // Stats
            HStack(spacing: Theme.Spacing.lg) {
                StatColumn(value: area.totalVehicles, label: "Vehicles")
                StatColumn(value: area.totalTrips, label: "Trips")
            }

            // Chevron
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .padding()
        .glassCard()
    }

    private var areaDescription: String {
        let miles = Int(area.totalMiles)
        return "\(formatNumber(miles)) miles tracked"
    }

    private func formatNumber(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }
}

// MARK: - Stat Column
private struct StatColumn: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            Text("\(value)")
                .font(Theme.Typography.statSmall)
                .foregroundStyle(Theme.Colors.textPrimary)

            Text(label)
                .font(Theme.Typography.caption2)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }
}

#Preview {
    VStack(spacing: 16) {
        ServiceAreaPreviewCard(
            area: ServiceAreaStats(
                serviceAreaId: "1",
                serviceAreaName: "Austin",
                serviceAreaSlug: "austin",
                totalTrips: 1234,
                totalMiles: 5678.9,
                totalVehicles: 45
            )
        )

        ServiceAreaPreviewCard(
            area: ServiceAreaStats(
                serviceAreaId: "2",
                serviceAreaName: "Bay Area",
                serviceAreaSlug: "bay-area",
                totalTrips: 890,
                totalMiles: 3456.7,
                totalVehicles: 32
            )
        )
    }
    .padding()
    .background(Color.black)
}
