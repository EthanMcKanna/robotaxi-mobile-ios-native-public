//
//  WaitTimePointDetailSheet.swift
//  Robotaxi Tracker
//

import SwiftUI

struct WaitTimePointDetailSheet: View {
    let point: UnifiedWaitTime
    let locationTitle: String
    let history: [PointWaitTimeHistoryPoint]
    let isLoading: Bool
    let averageWaitTime: Double?
    let availabilityPercentage: Double
    let onDismiss: () -> Void

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                VStack(spacing: Theme.Spacing.lg) {
                    // Drag indicator
                    Capsule()
                        .fill(Theme.Colors.textMuted.opacity(0.5))
                        .frame(width: 36, height: 5)
                        .padding(.top, Theme.Spacing.md)

                    // Header Section
                    headerSection

                    // Current Status
                    currentStatusSection

                    // Statistics Row
                    statisticsSection

                    // Wait Time Chart
                    chartSection

                    Spacer(minLength: Theme.Spacing.xxl)
                }
            }
        }
        .background(Theme.Colors.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(Theme.CornerRadius.xxl)
        .presentationSizing(.form)
    }

    // MARK: - Header Section

    private var headerSection: some View {
        VStack(spacing: Theme.Spacing.sm) {
            // Status indicator circle
            ZStack {
                Circle()
                    .fill(point.status.color.opacity(0.15))
                    .frame(width: 70, height: 70)

                Circle()
                    .fill(point.status.color.opacity(0.25))
                    .frame(width: 50, height: 50)

                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(point.status.color)
            }

            // Generated region title
            Text(locationTitle)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.Colors.textPrimary)
                .multilineTextAlignment(.center)

            // Service Area badge
            HStack(spacing: 6) {
                Image(systemName: "location.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.Colors.goldPrimary)

                Text(serviceAreaDisplayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.Colors.glass)
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.md)
    }

    // MARK: - Current Status Section

    private var currentStatusSection: some View {
        HStack(spacing: Theme.Spacing.lg) {
            // Current ETA
            VStack(alignment: .leading, spacing: 4) {
                Text("CURRENT WAIT")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)

                Text(point.formattedEta)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(point.status.color)
            }

            Spacer()

            // Status Badge
            HStack(spacing: 6) {
                Circle()
                    .fill(point.status.color)
                    .frame(width: 8, height: 8)

                Text(point.status.label)
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(point.status.color.opacity(0.15))
            .foregroundStyle(point.status.color)
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(point.status.color.opacity(0.3), lineWidth: 1)
            }
        }
        .padding(Theme.Spacing.lg)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
        .contextMenu {
            Button {
                UIPasteboard.general.string = point.formattedEta
            } label: {
                Label("Copy Wait Time", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = locationTitle
            } label: {
                Label("Copy Location Name", systemImage: "mappin")
            }

            Button {
                UIPasteboard.general.string = "\(point.lat), \(point.lng)"
            } label: {
                Label("Copy Coordinates", systemImage: "location")
            }

            Divider()

            ShareLink(item: "\(locationTitle) in \(serviceAreaDisplayName): \(point.formattedEta) wait (\(point.status.label)) - Robotaxi Tracker") {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }

    // MARK: - Statistics Section

    private var statisticsSection: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Average Wait Time
            StatisticCard(
                label: "AVG WAIT (24H)",
                value: formatAverageWait(averageWaitTime),
                valueColor: Theme.Colors.goldPrimary,
                icon: "clock.fill",
                iconColor: Theme.Colors.goldPrimary
            )

            // Availability Percentage
            StatisticCard(
                label: "AVAILABILITY",
                value: String(format: "%.0f%%", availabilityPercentage),
                valueColor: availabilityColor,
                icon: "checkmark.circle.fill",
                iconColor: availabilityColor
            )
        }
    }

    // MARK: - Chart Section

    private var chartSection: some View {
        PointWaitTimeChartView(
            data: history,
            isLoading: isLoading
        )
    }

    // MARK: - Helpers

    private func formatAverageWait(_ value: Double?) -> String {
        guard let value = value else { return "N/A" }
        if value < 1 { return "<1m" }
        return String(format: "%.0fm", value)
    }

    private var availabilityColor: Color {
        if availabilityPercentage >= 40 { return Theme.Colors.available }
        if availabilityPercentage >= 10 { return Theme.Colors.busy }
        return Theme.Colors.highDemand
    }

    private var serviceAreaDisplayName: String {
        let normalized = point.serviceArea
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if normalized.isEmpty {
            return "Service Area"
        }

        return normalized.capitalized
    }
}

// MARK: - Statistic Card

private struct StatisticCard: View {
    let label: String
    let value: String
    let valueColor: Color
    let icon: String
    let iconColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Header
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(iconColor)

                Text(label)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer(minLength: 0)

            // Value
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .monospaced))
                .foregroundStyle(valueColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 80)
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
        .contextMenu {
            Button {
                UIPasteboard.general.string = value
            } label: {
                Label("Copy Value", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = "\(label): \(value)"
            } label: {
                Label("Copy with Label", systemImage: "text.quote")
            }
        }
    }
}

#Preview {
    Color.black
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            WaitTimePointDetailSheet(
                point: UnifiedWaitTime(
                    id: "preview",
                    collectedAt: Date(),
                    runId: nil,
                    serviceArea: "Austin",
                    pointLabel: "Hancock Center",
                    lat: 30.3,
                    lng: -97.7,
                    etaMinutes: 5.2,
                    etaSeconds: nil,
                    source: "tesla_api",
                    unavailableReason: nil,
                    maxWaitMinutes: nil
                ),
                locationTitle: "Central Austin",
                history: [],
                isLoading: false,
                averageWaitTime: 6.5,
                availabilityPercentage: 78.5,
                onDismiss: {}
            )
        }
}
