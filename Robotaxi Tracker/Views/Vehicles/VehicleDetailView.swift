//
//  VehicleDetailView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct VehicleDetailView: View {
    let vehicle: Vehicle

    @State private var appeared = false
    @State private var timelineTrips: [Trip] = []
    @State private var timelineTransfers: [VehicleTimelineTransfer] = []
    @State private var timelineServiceAreaNames: [String: String] = [:]
    @State private var timelineVehicleServiceAreaId: String?
    @State private var timelineVehicleFirstSpotted: Date?
    @State private var isTimelineLoading = false
    @State private var timelineLoadError: Error?
    @Environment(\.appLayoutContext) private var layout
    private let convex = ConvexService.shared

    private static let mileageMilestones: [Double] = [100, 500, 1000, 2500, 5000, 10000]

    private var imageUrl: URL? {
        URL(string: VehicleImageService.getImageUrl(for: vehicle, size: 1280))
    }

    private var isCybercab: Bool {
        vehicle.isCybercab
    }

    private var isTestVehicle: Bool {
        vehicle.isTestOrCybercab
    }

    private var shouldShowColors: Bool {
        vehicle.provider == .tesla && !isCybercab
    }

    // Show details card if there are colors to show or unsupervised status
    private var shouldShowDetails: Bool {
        let hasColors = shouldShowColors && (vehicle.color != nil || vehicle.interiorColor != nil)
        let hasUnsupervised = vehicle.provider == .tesla && vehicle.isUnsupervisedPassengerResolved
        return hasColors || hasUnsupervised
    }

    private var vehicleSubtitle: String {
        let provider = vehicle.provider.displayName
        let model = vehicle.modelDisplayName
        if vehicle.provider == .tesla {
            return "\(provider) · \(model)"
        }
        return provider
    }

    private var imageScale: CGFloat {
        if vehicle.provider == .waymo || isCybercab {
            return 1.2
        }
        return 1.5
    }

    /// Dynamic image height based on available width
    private var heroImageHeight: CGFloat {
        if layout.isExpanded {
            return 180
        } else if layout.isMedium {
            return 170
        }
        return 140
    }

    // Ambient glow tint based on vehicle
    private var ambientColor: Color {
        if isCybercab {
            return Theme.Colors.teslaAmber
        } else if vehicle.provider == .waymo {
            return vehicle.provider.primaryColor
        } else if let colorName = vehicle.color?.lowercased() {
            switch colorName {
            case "pearl white", "white":
                return Color(red: 0.85, green: 0.88, blue: 0.95)
            case "solid black", "black", "diamond black":
                return Color(red: 0.35, green: 0.38, blue: 0.45)
            case "midnight silver", "silver":
                return Color(red: 0.55, green: 0.58, blue: 0.65)
            case "stealth grey", "grey", "gray":
                return Color(red: 0.48, green: 0.50, blue: 0.56)
            case "deep blue", "blue":
                return Color(red: 0.25, green: 0.4, blue: 0.7)
            case "ultra red", "red":
                return Color(red: 0.7, green: 0.2, blue: 0.25)
            case "quicksilver":
                return Color(red: 0.65, green: 0.68, blue: 0.75)
            default:
                return Color(red: 0.5, green: 0.55, blue: 0.65)
            }
        } else {
            return Color(red: 0.5, green: 0.55, blue: 0.65)
        }
    }

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: layout.isExpanded ? AppLayoutContext.ContentWidth.form : AppLayoutContext.ContentWidth.readable) {
                if layout.isExpanded {
                    // Wide layout: hero + stats on left, timeline + details on right
                    HStack(alignment: .top, spacing: Theme.Spacing.xl) {
                        VStack(spacing: Theme.Spacing.lg) {
                            heroSection
                            statsRow
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 12)

                            if shouldShowDetails {
                                detailsCard
                                    .opacity(appeared ? 1 : 0)
                                    .offset(y: appeared ? 0 : 20)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                        VStack(spacing: Theme.Spacing.lg) {
                            timelineCard
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 16)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .padding(.top, Theme.Spacing.md)
                } else {
                    // Compact & medium: single-column centered layout
                    VStack(spacing: 0) {
                        heroSection
                            .padding(.bottom, Theme.Spacing.lg)

                        VStack(spacing: Theme.Spacing.lg) {
                            statsRow
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 12)

                            timelineCard
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 16)

                            if shouldShowDetails {
                                detailsCard
                                    .opacity(appeared ? 1 : 0)
                                    .offset(y: appeared ? 0 : 20)
                            }
                        }
                    }
                }

                Spacer(minLength: 60)
            }
        }
        .background {
            // Single fixed gradient covering safe area — no stacking
            LinearGradient(
                stops: [
                    .init(color: ambientColor.opacity(0.22), location: 0),
                    .init(color: ambientColor.opacity(0.14), location: 0.15),
                    .init(color: ambientColor.opacity(0.07), location: 0.45),
                    .init(color: ambientColor.opacity(0.02), location: 0.65),
                    .init(color: Color.black, location: 0.85)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .navigationTitle(vehicle.plateNumber)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6).delay(0.15)) {
                appeared = true
            }
        }
        .task(id: vehicle.id) {
            await loadTimelineData()
        }
    }

    // MARK: - Hero Section

    private var heroSection: some View {
        VStack(spacing: Theme.Spacing.md) {
            // Vehicle Image
            CachedAsyncImage(url: imageUrl) { phase in
                switch phase {
                case .empty:
                    Rectangle()
                        .fill(Color.clear)
                        .overlay {
                            ProgressView()
                                .tint(Theme.Colors.textSecondary)
                                .scaleEffect(1.2)
                        }
                        .frame(height: heroImageHeight)
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: heroImageHeight)
                        .scaleEffect(imageScale)
                        .shadow(color: ambientColor.opacity(0.3), radius: 24, x: 0, y: 8)
                case .failure:
                    Rectangle()
                        .fill(Theme.Colors.mutedBackground)
                        .overlay {
                            Group {
                                if vehicle.provider == .tesla {
                                    TeslaLogo(size: 50, color: vehicle.provider.primaryColor)
                                } else {
                                    WaymoLogo(size: 60, isSelected: true)
                                }
                            }
                        }
                        .frame(height: heroImageHeight)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
                @unknown default:
                    EmptyView()
                }
            }
            .frame(height: heroImageHeight)

            // Plate number + identity
            VStack(spacing: 6) {
                HStack(spacing: Theme.Spacing.sm) {
                    Text(vehicle.plateNumber)
                        .font(.system(size: layout.isCompact ? 28 : 32, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .tracking(2)

                    if isTestVehicle {
                        Text("TEST")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Theme.Colors.teslaAmber.opacity(0.15))
                            .foregroundStyle(Theme.Colors.teslaAmber)
                            .clipShape(Capsule())
                    }
                }

                // Provider · Model subtitle
                HStack(spacing: 6) {
                    if vehicle.provider == .tesla {
                        TeslaLogo(size: 10, color: Theme.Colors.textMuted)
                    } else {
                        WaymoLogo(size: 12, isSelected: false)
                    }

                    Text(vehicleSubtitle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
        }
        .padding(.top, Theme.Spacing.sm)
    }

    // MARK: - Stats Row

    private var statsRow: some View {
        HStack(spacing: layout.isCompact ? Theme.Spacing.sm : Theme.Spacing.md) {
            // Days Active
            if let firstSpotted = vehicle.firstSpotted {
                StatPill(
                    icon: "calendar",
                    value: daysActive(from: firstSpotted),
                    label: "Days Active"
                )
            }

            // Total Trips
            if vehicle.totalTrips > 0 {
                StatPill(
                    icon: "point.topleft.down.to.point.bottomright.curvepath",
                    value: "\(vehicle.totalTrips)",
                    label: "Trips"
                )
            }

            // Last Seen
            StatPill(
                icon: "eye.fill",
                value: lastSeenStatus.text,
                label: "Last Seen",
                valueColor: lastSeenStatus.color
            )
        }
    }

    private struct TimelineHistoryItem: Identifiable {
        let id: String
        let date: Date
        let order: Int
        let sequence: Int
        let icon: String
        let iconColor: Color
        let title: String
        let detail: String
    }

    private var timelineItems: [TimelineHistoryItem] {
        var items: [TimelineHistoryItem] = []

        let sortedTransfers = timelineTransfers.sorted { $0.transferredAt < $1.transferredAt }
        let firstTransfer = sortedTransfers.first
        let originalServiceAreaId = firstTransfer?.fromServiceAreaId ?? timelineVehicleServiceAreaId ?? vehicle.serviceAreaId

        let discoveryDate = timelineVehicleFirstSpotted ?? vehicle.firstSpotted

        if let firstSpotted = discoveryDate {
            let discoveryAreaText: String
            if let originalServiceAreaId,
               let areaName = timelineServiceAreaNames[originalServiceAreaId] {
                discoveryAreaText = "First spotted in \(areaName)"
            } else {
                discoveryAreaText = "First spotted in the fleet"
            }

            items.append(
                TimelineHistoryItem(
                    id: "discovery-\(vehicle.id)",
                    date: firstSpotted,
                    order: 0,
                    sequence: items.count,
                    icon: "plus.circle.fill",
                    iconColor: Theme.Colors.goldPrimary,
                    title: "Vehicle Discovered",
                    detail: "\(discoveryAreaText) • \(formatFullDate(firstSpotted))"
                )
            )
        }

        for transfer in sortedTransfers {
            let fromArea = transfer.fromServiceAreaId.flatMap { timelineServiceAreaNames[$0] }
            let toArea = timelineServiceAreaNames[transfer.toServiceAreaId] ?? "new service area"

            var detail: String
            if let fromArea {
                detail = "Moved from \(fromArea) to \(toArea)"
            } else {
                detail = "Assigned to \(toArea)"
            }
            detail += " • \(formatFullDate(transfer.transferredAt))"

            let note = transfer.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let note, !note.isEmpty {
                detail += " • \(note)"
            }

            items.append(
                TimelineHistoryItem(
                    id: "transfer-\(transfer.id)",
                    date: transfer.transferredAt,
                    order: 1,
                    sequence: items.count,
                    icon: "arrow.triangle.swap.circle.fill",
                    iconColor: Theme.Colors.textSecondary,
                    title: "Transferred to New Service Area",
                    detail: detail
                )
            )
        }

        let sortedTrips = timelineTrips.sorted {
            let lhsDate = timelineDate(for: $0, discoveredAt: discoveryDate)
            let rhsDate = timelineDate(for: $1, discoveredAt: discoveryDate)
            if lhsDate == rhsDate {
                if $0.createdAt == $1.createdAt {
                    return $0.id < $1.id
                }
                return $0.createdAt < $1.createdAt
            }
            return lhsDate < rhsDate
        }
        var runningMiles = 0.0
        var reachedMilestones = Set<Int>()

        for (index, trip) in sortedTrips.enumerated() {
            let tripDate = timelineDate(for: trip, discoveredAt: discoveryDate)
            let previousMiles = runningMiles
            runningMiles += max(0, trip.miles)

            var detailParts: [String] = [formatMiles(trip.miles), formatDateOnly(tripDate)]
            if let areaId = trip.serviceAreaId, let areaName = timelineServiceAreaNames[areaId] {
                detailParts.insert(areaName, at: 1)
            }

            items.append(
                TimelineHistoryItem(
                    id: "trip-\(trip.id)",
                    date: tripDate,
                    order: 2,
                    sequence: items.count,
                    icon: "point.topleft.down.to.point.bottomright.curvepath",
                    iconColor: Theme.Colors.waymoBlue,
                    title: "Trip #\(index + 1)",
                    detail: detailParts.joined(separator: " • ")
                )
            )

            for milestone in Self.mileageMilestones {
                let milestoneInt = Int(milestone)
                if previousMiles < milestone &&
                    runningMiles >= milestone &&
                    !reachedMilestones.contains(milestoneInt) {
                    reachedMilestones.insert(milestoneInt)
                    items.append(
                        TimelineHistoryItem(
                            id: "milestone-\(milestoneInt)-\(trip.id)",
                            date: tripDate,
                            order: 3,
                            sequence: items.count,
                            icon: "flag.circle.fill",
                            iconColor: Theme.Colors.teslaAmber,
                            title: "Milestone Reached",
                            detail: "\(formatMiles(milestone)) total"
                        )
                    )
                }
            }
        }

        return items.sorted {
            if $0.date == $1.date {
                if $0.order == $1.order {
                    return $0.sequence < $1.sequence
                }
                return $0.order < $1.order
            }
            return $0.date < $1.date
        }
    }

    // MARK: - Timeline Card

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            Label {
                Text("Timeline")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            if isTimelineLoading {
                HStack(spacing: Theme.Spacing.sm) {
                    ProgressView()
                        .tint(Theme.Colors.textSecondary)
                    Text("Loading ride history...")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.vertical, Theme.Spacing.sm)
            } else if timelineItems.isEmpty {
                Text("No timeline events yet")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .padding(.vertical, Theme.Spacing.sm)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(timelineItems.enumerated()), id: \.element.id) { index, item in
                        TimelineEntry(
                            icon: item.icon,
                            iconColor: item.iconColor,
                            title: item.title,
                            detail: item.detail,
                            showConnector: index < timelineItems.count - 1
                        )
                    }
                }
            }

            if timelineLoadError != nil {
                Text("Showing cached timeline data. Could not refresh right now.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
        .padding(layout.isCompact ? Theme.Spacing.lg : Theme.Spacing.xl)
        .liquidGlass(tint: ambientColor)
    }

    // MARK: - Details Card (Specs + Attributes)

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Label {
                Text("Details")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
            } icon: {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            VStack(spacing: 2) {
                // Color specs
                if shouldShowColors {
                    if let color = vehicle.color {
                        SpecRow(
                            icon: "paintbrush.fill",
                            label: "Exterior",
                            value: color.capitalized,
                            swatchColor: colorSwatch(for: color)
                        )
                    }

                    if let interiorColor = vehicle.interiorColor {
                        SpecRow(
                            icon: "carseat.left.fill",
                            label: "Interior",
                            value: interiorColor.capitalized,
                            swatchColor: interiorColor.lowercased() == "black"
                                ? Color(red: 0.15, green: 0.15, blue: 0.18)
                                : Color(red: 0.88, green: 0.88, blue: 0.9)
                        )
                    }
                }

                // Unsupervised status as a detail row
                if vehicle.provider == .tesla && vehicle.isUnsupervisedPassengerResolved {
                    SpecRow(
                        icon: "person.fill.checkmark",
                        label: "Autonomy",
                        value: "Unsupervised"
                    )
                }
            }
        }
        .padding(layout.isCompact ? Theme.Spacing.lg : Theme.Spacing.xl)
        .liquidGlass(tint: ambientColor)
    }

    // MARK: - Helpers

    private func colorSwatch(for colorName: String) -> Color {
        switch colorName.lowercased() {
        case "pearl white", "white":
            return Color(red: 0.92, green: 0.93, blue: 0.95)
        case "solid black", "black", "diamond black":
            return Color(red: 0.12, green: 0.12, blue: 0.15)
        case "midnight silver", "silver":
            return Color(red: 0.55, green: 0.58, blue: 0.62)
        case "stealth grey", "grey", "gray":
            return Color(red: 0.42, green: 0.44, blue: 0.48)
        case "deep blue", "blue":
            return Color(red: 0.15, green: 0.3, blue: 0.6)
        case "ultra red", "red":
            return Color(red: 0.75, green: 0.12, blue: 0.18)
        case "quicksilver":
            return Color(red: 0.72, green: 0.74, blue: 0.78)
        default:
            return Color(red: 0.5, green: 0.52, blue: 0.58)
        }
    }

    @MainActor
    private func loadTimelineData() async {
        isTimelineLoading = true
        timelineLoadError = nil
        defer { isTimelineLoading = false }

        do {
            let response = try await convex.fetchVehicleTimeline(plateNumber: vehicle.plateNumber)
            timelineTrips = response?.trips ?? []
            timelineTransfers = response?.transfers ?? []
            timelineServiceAreaNames = Dictionary(
                uniqueKeysWithValues: (response?.serviceAreas ?? []).map { ($0.id, $0.name) }
            )
            timelineVehicleServiceAreaId = response?.vehicle.serviceAreaId
            timelineVehicleFirstSpotted = response?.vehicle.firstSpotted
        } catch {
            timelineLoadError = error
        }
    }

    private func timelineDate(for trip: Trip, discoveredAt: Date?) -> Date {
        let candidateDate = trip.tripDate ?? trip.createdAt

        guard let discoveredAt,
              let tripDate = trip.tripDate,
              isDateOnly(tripDate),
              Calendar.current.isDate(tripDate, inSameDayAs: discoveredAt),
              candidateDate < discoveredAt else {
            return candidateDate
        }

        if Calendar.current.isDate(trip.createdAt, inSameDayAs: tripDate),
           trip.createdAt > discoveredAt {
            return trip.createdAt
        }

        // Keep date-only same-day trips from rendering before discovery timestamps.
        return discoveredAt.addingTimeInterval(1)
    }

    private func isDateOnly(_ date: Date) -> Bool {
        let components = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        return (components.hour ?? 0) == 0 &&
            (components.minute ?? 0) == 0 &&
            (components.second ?? 0) == 0 &&
            (components.nanosecond ?? 0) == 0
    }

    private func formatMiles(_ miles: Double) -> String {
        let rounded = (miles * 10).rounded() / 10
        if abs(rounded.rounded() - rounded) < 0.05 {
            return "\(Int(rounded.rounded())) mi"
        }
        return String(format: "%.1f mi", rounded)
    }

    private func daysActive(from date: Date) -> String {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.day], from: date, to: Date())
        let days = components.day ?? 0
        return "\(days)"
    }

    private var lastSeenStatus: (text: String, color: Color) {
        guard let lastSpotted = vehicle.lastSpotted else {
            return ("Unknown", Theme.Colors.textMuted)
        }

        let calendar = Calendar.current
        let components = calendar.dateComponents([.day], from: lastSpotted, to: Date())
        let days = max(0, components.day ?? 0)

        if days == 0 {
            return ("Today", Theme.Colors.textPrimary)
        } else if days == 1 {
            return ("Yesterday", Theme.Colors.textPrimary)
        } else if days < 7 {
            return ("\(days)d ago", Theme.Colors.textSecondary)
        } else if days < 30 {
            let weeks = days / 7
            return ("\(weeks)w ago", Theme.Colors.textMuted)
        } else {
            let months = days / 30
            return ("\(months)mo ago", Theme.Colors.textMuted)
        }
    }

    private func formatFullDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
        return formatter.string(from: date)
    }

    private func formatDateOnly(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }
}

// MARK: - Stat Pill

private struct StatPill: View {
    let icon: String
    let value: String
    let label: String
    var valueColor: Color = Theme.Colors.textPrimary

    @Environment(\.appLayoutContext) private var layout

    var body: some View {
        VStack(spacing: layout.isCompact ? 6 : 8) {
            Image(systemName: icon)
                .font(.system(size: layout.isCompact ? 14 : 15, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)

            Text(value)
                .font(.system(size: layout.isCompact ? 20 : 22, weight: .bold, design: .rounded))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(label)
                .font(.system(size: layout.isCompact ? 10 : 11, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted)
                .textCase(.uppercase)
                .tracking(0.5)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, layout.isCompact ? Theme.Spacing.lg : Theme.Spacing.xl)
        .liquidGlass()
    }
}

// MARK: - Timeline Entry

private struct TimelineEntry: View {
    let icon: String
    let iconColor: Color
    let title: String
    let detail: String
    let showConnector: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.md) {
            // Dot + connector
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(iconColor)

                if showConnector {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [iconColor.opacity(0.4), Color.clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 1.5, height: 20)
                }
            }
            .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(detail)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .padding(.bottom, showConnector ? Theme.Spacing.sm : 0)

            Spacer()
        }
    }
}

// MARK: - Spec Row

private struct SpecRow: View {
    let icon: String
    let label: String
    let value: String
    var swatchColor: Color? = nil

    @Environment(\.appLayoutContext) private var layout

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: layout.isCompact ? 14 : 15))
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 24)

            Text(label)
                .font(.system(size: layout.isCompact ? 13 : 14, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted)

            Spacer()

            HStack(spacing: 8) {
                if let swatch = swatchColor {
                    Circle()
                        .fill(swatch)
                        .frame(width: layout.isCompact ? 14 : 16, height: layout.isCompact ? 14 : 16)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                        }
                }

                Text(value)
                    .font(.system(size: layout.isCompact ? 13 : 14, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
        }
        .padding(.vertical, layout.isCompact ? 10 : 12)
    }
}

// MARK: - Previews

#Preview("Tesla Model Y") {
    NavigationStack {
        VehicleDetailView(
            vehicle: Vehicle(
                id: "1",
                plateNumber: "ABC1234",
                color: "pearl white",
                interiorColor: "black",
                vehicleModel: "model_y",
                provider: .tesla,
                firstSpotted: Date().addingTimeInterval(-86400 * 30),
                lastSpotted: Date().addingTimeInterval(-86400),
                totalTrips: 45,
                serviceAreaId: "austin",
                isTestVehicle: false,
                isUnsupervisedPassenger: nil,
                spottedBy: nil
            )
        )
    }
}

#Preview("Cybercab") {
    NavigationStack {
        VehicleDetailView(
            vehicle: Vehicle(
                id: "2",
                plateNumber: "CYBER01",
                color: nil,
                interiorColor: nil,
                vehicleModel: "cybercab",
                provider: .tesla,
                firstSpotted: Date().addingTimeInterval(-86400 * 7),
                lastSpotted: Date(),
                totalTrips: 0,
                serviceAreaId: "austin",
                isTestVehicle: true,
                isUnsupervisedPassenger: nil,
                spottedBy: nil
            )
        )
    }
}

#Preview("Waymo") {
    NavigationStack {
        VehicleDetailView(
            vehicle: Vehicle(
                id: "3",
                plateNumber: "WMO1234",
                color: "white",
                interiorColor: nil,
                vehicleModel: "jaguar_i_pace",
                provider: .waymo,
                firstSpotted: Date().addingTimeInterval(-86400 * 90),
                lastSpotted: Date().addingTimeInterval(-86400 * 14),
                totalTrips: 100,
                serviceAreaId: "phoenix",
                isTestVehicle: false,
                isUnsupervisedPassenger: nil,
                spottedBy: nil
            )
        )
    }
}
