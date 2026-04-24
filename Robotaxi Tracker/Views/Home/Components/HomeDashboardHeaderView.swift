//
//  HomeDashboardHeaderView.swift
//  Robotaxi Tracker
//

import SwiftUI

// MARK: - Home Dashboard Header
struct HomeDashboardHeaderView: View {
    // Provider/city state
    let selectedProvider: VehicleProvider
    let selectedArea: ServiceArea?
    let serviceAreas: [ServiceArea]
    let onProviderSelect: (VehicleProvider) -> Void
    let onAreaSelect: (ServiceArea) -> Void

    // Vehicle stats
    let cityVehicles: Int
    let cityVehiclesNonTestTotal: Int
    let cityVehiclesIncludingTest: Int
    let use30DayFilter: Bool
    let deprecatedCount: Int

    // Wait time stats
    let showWaitTimeCard: Bool
    let formattedWaitTime: String
    let waitTimeStatus: WaitTimeStatus
    let availablePoints: Int
    let totalPoints: Int

    // Tesla insight chips
    let cybercabCount: Int
    let unsupervisedCount: Int

    // State
    let isLoading: Bool
    let serviceAreaSlug: String?
    let onShowUnsupervisedVehicles: () -> Void
    @Binding var selectedTab: Tab

    @State private var titleVisible = false
    @State private var controlsVisible = false
    @State private var statsVisible = false
    @State private var chipsVisible = false
    @Namespace private var providerAnimation

    private var isWaymo: Bool { selectedProvider == .waymo }

    private var officialFleetCount: Int? {
        guard isWaymo else { return nil }
        guard let slug = serviceAreaSlug else { return WaymoOfficialFleet.latestOfficialFleet }
        return WaymoOfficialFleet.officialCount(for: slug)
    }

    private var accentColor: Color {
        isWaymo ? Theme.Colors.waymoBlue : Theme.Colors.teslaAmber
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            // Row 1: App title
            CompactTitleBar()
                .opacity(titleVisible ? 1 : 0)
                .offset(y: titleVisible ? 0 : -8)

            // Row 2: Provider toggle + city selector
            ProviderCityRow(
                selectedProvider: selectedProvider,
                selectedArea: selectedArea,
                serviceAreas: serviceAreas,
                onProviderSelect: onProviderSelect,
                onAreaSelect: onAreaSelect,
                namespace: providerAnimation
            )
            .opacity(controlsVisible ? 1 : 0)
            .offset(y: controlsVisible ? 0 : 6)

            // Row 3: Hero stats grid
            HeroStatsGrid(
                cityVehicles: cityVehicles,
                cityVehiclesNonTestTotal: cityVehiclesNonTestTotal,
                cityVehiclesIncludingTest: cityVehiclesIncludingTest,
                use30DayFilter: use30DayFilter,
                deprecatedCount: deprecatedCount,
                showWaitTimeCard: showWaitTimeCard,
                formattedWaitTime: formattedWaitTime,
                waitTimeStatus: waitTimeStatus,
                availablePoints: availablePoints,
                totalPoints: totalPoints,
                isLoading: isLoading,
                provider: selectedProvider,
                serviceAreaSlug: serviceAreaSlug,
                officialFleetCount: officialFleetCount,
                accentColor: accentColor,
                selectedTab: $selectedTab
            )
            .opacity(statsVisible ? 1 : 0)
            .scaleEffect(statsVisible ? 1.0 : 0.95)

            // Row 4: Insight chips
            InsightChipsRow(
                use30DayFilter: use30DayFilter,
                deprecatedCount: deprecatedCount,
                cybercabCount: cybercabCount,
                unsupervisedCount: unsupervisedCount,
                provider: selectedProvider,
                serviceAreaSlug: serviceAreaSlug,
                onShowUnsupervisedVehicles: onShowUnsupervisedVehicles,
                selectedTab: $selectedTab
            )
            .opacity(chipsVisible ? 1 : 0)
            .offset(x: chipsVisible ? 0 : 20)
        }
        .onAppear {
            withAnimation(Theme.Animation.stagger) {
                titleVisible = true
            }
            withAnimation(Theme.Animation.stagger.delay(0.05)) {
                controlsVisible = true
            }
            withAnimation(Theme.Animation.stagger.delay(0.1)) {
                statsVisible = true
            }
            withAnimation(Theme.Animation.stagger.delay(0.18)) {
                chipsVisible = true
            }
        }
    }
}

// MARK: - Compact Title Bar
private struct CompactTitleBar: View {
    private let greyGradient = LinearGradient(
        colors: [Color.white, Color(hex: "a1a1aa")],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.sm) {
            Image("app-logo")
                .resizable()
                .scaledToFit()
                .frame(width: 26, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            Text("Robotaxi Tracker")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(greyGradient)

            Spacer()
        }
    }
}

// MARK: - Provider & City Row
private struct ProviderCityRow: View {
    let selectedProvider: VehicleProvider
    let selectedArea: ServiceArea?
    let serviceAreas: [ServiceArea]
    let onProviderSelect: (VehicleProvider) -> Void
    let onAreaSelect: (ServiceArea) -> Void
    var namespace: Namespace.ID

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            // Provider toggle capsule — liquid glass
            HStack(spacing: 0) {
                ForEach(VehicleProvider.allCases) { provider in
                    Button {
                        Haptics.impact(.medium)
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            onProviderSelect(provider)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Group {
                                if provider == .tesla {
                                    TeslaLogo(
                                        size: 11,
                                        color: provider == selectedProvider
                                            ? .white
                                            : Theme.Colors.textMuted.opacity(0.5)
                                    )
                                } else {
                                    WaymoLogo(
                                        size: 13,
                                        isSelected: provider == selectedProvider
                                    )
                                }
                            }
                            .frame(width: 14, height: 14)

                            Text(provider.displayName)
                                .font(.system(size: 13, weight: provider == selectedProvider ? .bold : .medium))
                                .foregroundStyle(
                                    provider == selectedProvider
                                        ? .white
                                        : Theme.Colors.textMuted.opacity(0.7)
                                )
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            if provider == selectedProvider {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                provider.primaryColor.opacity(0.9),
                                                provider.primaryColor.opacity(0.7)
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5)
                                    }
                                    .shadow(color: provider.primaryColor.opacity(0.3), radius: 8, y: 2)
                                    .matchedGeometryEffect(id: "providerPill", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background {
                Capsule()
                    .fill(.ultraThinMaterial)
                    .opacity(0.35)
                    .overlay {
                        Capsule()
                            .fill(Color.white.opacity(0.03))
                    }
            }
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.14),
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.5
                    )
            }
            .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedProvider)

            Spacer()

            // City selector pill — liquid glass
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
                            .shadow(color: area.indicatorColor.opacity(0.4), radius: 3)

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
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .padding(3)
                .background {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .opacity(0.35)
                        .overlay {
                            Capsule()
                                .fill(Color.white.opacity(0.03))
                        }
                }
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.14),
                                    Color.white.opacity(0.05)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.5
                        )
                }
                .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedArea?.id)
        }
    }
}

// MARK: - Hero Stats Grid
private struct HeroStatsGrid: View {
    let cityVehicles: Int
    let cityVehiclesNonTestTotal: Int
    let cityVehiclesIncludingTest: Int
    let use30DayFilter: Bool
    let deprecatedCount: Int
    let showWaitTimeCard: Bool
    let formattedWaitTime: String
    let waitTimeStatus: WaitTimeStatus
    let availablePoints: Int
    let totalPoints: Int
    let isLoading: Bool
    let provider: VehicleProvider
    let serviceAreaSlug: String?
    let officialFleetCount: Int?
    let accentColor: Color
    @Binding var selectedTab: Tab

    private var isWaymo: Bool { provider == .waymo }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Primary stat: Vehicle Count
            Button { selectedTab = .vehicles } label: {
                HeroVehicleCountCard(
                    displayCount: cityVehicles,
                    nonTestTotalCount: cityVehiclesNonTestTotal,
                    totalCount: cityVehiclesIncludingTest,
                    isUsing30DayFilter: use30DayFilter,
                    deprecatedCount: deprecatedCount,
                    isLoading: isLoading,
                    officialCount: officialFleetCount,
                    isWaymo: isWaymo,
                    serviceAreaSlug: serviceAreaSlug,
                    accentColor: accentColor
                )
            }
            .buttonStyle(.plain)

            // Secondary stat: Wait Time
            if showWaitTimeCard {
                Button { selectedTab = .map } label: {
                    HeroWaitTimeCard(
                        formattedWaitTime: formattedWaitTime,
                        status: waitTimeStatus,
                        availablePoints: availablePoints,
                        totalPoints: totalPoints,
                        isLoading: isLoading,
                        serviceAreaSlug: serviceAreaSlug
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Hero Vehicle Count Card
private struct HeroVehicleCountCard: View {
    let displayCount: Int
    let nonTestTotalCount: Int
    let totalCount: Int
    let isUsing30DayFilter: Bool
    let deprecatedCount: Int
    let isLoading: Bool
    var officialCount: Int? = nil
    var isWaymo: Bool = false
    var serviceAreaSlug: String? = nil
    let accentColor: Color

    @State private var lineProgress: CGFloat = 0

    private var testVehicleCount: Int {
        totalCount - nonTestTotalCount
    }

    private var shouldUseOfficialCount: Bool {
        isWaymo && officialCount != nil
    }

    private var displayValue: String {
        if shouldUseOfficialCount, let official = officialCount {
            return "\(official)"
        }
        return "\(displayCount)"
    }

    private var providerName: String {
        isWaymo ? "Waymo" : "Tesla"
    }

    private var shareURL: URL {
        let provider = isWaymo ? "waymo" : "tesla"
        if let slug = serviceAreaSlug {
            return URL(string: "\(AppConfig.apiURL)/vehicles?provider=\(provider)&area=\(slug)")!
        }
        return URL(string: "\(AppConfig.apiURL)/vehicles?provider=\(provider)")!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Header label
            HStack(spacing: 6) {
                Image(systemName: "car.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(accentColor)

                Text("Vehicles")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer(minLength: 0)

            // Hero number
            if isLoading {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(width: 60, height: 36)
                    .skeleton()
            } else if shouldUseOfficialCount, let official = officialCount {
                Text("\(official)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .shadow(color: accentColor.opacity(0.2), radius: 8)
                    .contentTransition(.numericText())
            } else {
                Text("\(displayCount)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .shadow(color: accentColor.opacity(0.2), radius: 8)
                    .contentTransition(.numericText())
            }

            // Subtitle
            if isLoading {
                Text(" ")
                    .font(.system(size: 11))
            } else if shouldUseOfficialCount, officialCount != nil {
                Text("\(nonTestTotalCount) discovered")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.textMuted)
            } else if isUsing30DayFilter && deprecatedCount > 0 {
                Text("\(displayCount) active (30d)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.textMuted)
            } else if testVehicleCount > 0 {
                Text("\(totalCount) incl. test")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.textMuted)
            } else {
                Text("in service area")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            // Animated accent line
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 1)
                    .fill(
                        LinearGradient(
                            colors: [accentColor, accentColor.opacity(0.3)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * lineProgress, height: 2)
            }
            .frame(height: 2)
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 140)
        .liquidGlass()
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.3)) {
                lineProgress = 1.0
            }
        }
        .contextMenu {
            Button {
                UIPasteboard.general.string = displayValue
            } label: {
                Label("Copy Vehicle Count", systemImage: "doc.on.doc")
            }

            if isWaymo, officialCount != nil {
                Button {
                    UIPasteboard.general.string = "\(nonTestTotalCount)"
                } label: {
                    Label("Copy Discovered Count", systemImage: "magnifyingglass")
                }
            }

            if testVehicleCount > 0 {
                Button {
                    UIPasteboard.general.string = "\(totalCount)"
                } label: {
                    Label("Copy Total (incl. test)", systemImage: "car.2.fill")
                }
            }

            Divider()

            ShareLink(item: shareURL) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}

// MARK: - Hero Wait Time Card
private struct HeroWaitTimeCard: View {
    let formattedWaitTime: String
    let status: WaitTimeStatus
    let availablePoints: Int
    let totalPoints: Int
    let isLoading: Bool
    var serviceAreaSlug: String? = nil

    private var availabilityPercentage: Int {
        guard totalPoints > 0 else { return 0 }
        return Int((Double(availablePoints) / Double(totalPoints)) * 100)
    }

    private var shareURL: URL {
        if let slug = serviceAreaSlug {
            return URL(string: "\(AppConfig.apiURL)/wait-times?area=\(slug)")!
        }
        return URL(string: "\(AppConfig.apiURL)/wait-times")!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Header
            HStack(spacing: 6) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(status.color)

                Text("Avg. Wait")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer(minLength: 0)

            // Wait time value
            if isLoading {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(width: 70, height: 28)
                    .skeleton()
            } else {
                Text(formattedWaitTime)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(status.color)
            }

            // Availability row with ring
            HStack(spacing: 8) {
                AvailabilityRingView(
                    percentage: availabilityPercentage,
                    color: status.color,
                    size: 32
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text(status.label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(status.color)

                    Text("\(availablePoints)/\(totalPoints) pts")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 140)
        .liquidGlass()
        .contextMenu {
            Button {
                UIPasteboard.general.string = formattedWaitTime
            } label: {
                Label("Copy Wait Time", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = "\(availabilityPercentage)%"
            } label: {
                Label("Copy Availability", systemImage: "percent")
            }

            Divider()

            ShareLink(item: shareURL) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}

// MARK: - Availability Ring View
private struct AvailabilityRingView: View {
    let percentage: Int
    let color: Color
    let size: CGFloat

    @State private var animatedProgress: CGFloat = 0

    private var progress: CGFloat {
        CGFloat(percentage) / 100.0
    }

    var body: some View {
        ZStack {
            // Background ring
            Circle()
                .stroke(color.opacity(0.15), lineWidth: 3)

            // Foreground ring
            Circle()
                .trim(from: 0, to: animatedProgress)
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            // Percentage text
            Text("\(percentage)%")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.4)) {
                animatedProgress = progress
            }
        }
        .onChange(of: percentage) { _, _ in
            withAnimation(.easeOut(duration: 0.5)) {
                animatedProgress = progress
            }
        }
    }
}

// MARK: - Insight Chips Row
private struct InsightChipsRow: View {
    let use30DayFilter: Bool
    let deprecatedCount: Int
    let cybercabCount: Int
    let unsupervisedCount: Int
    let provider: VehicleProvider
    let serviceAreaSlug: String?
    let onShowUnsupervisedVehicles: () -> Void
    @Binding var selectedTab: Tab

    private var showUnsupervised: Bool {
        provider == .tesla && serviceAreaSlug == "austin" && unsupervisedCount > 0
    }

    private var showDeprecated: Bool {
        provider == .tesla && use30DayFilter && deprecatedCount > 0
    }

    private var showCybercab: Bool {
        provider == .tesla && cybercabCount > 0
    }

    private var hasAny: Bool {
        showUnsupervised || showDeprecated || showCybercab
    }

    var body: some View {
        if hasAny {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.sm) {
                    if showUnsupervised {
                        Button {
                            onShowUnsupervisedVehicles()
                            selectedTab = .vehicles
                        } label: {
                            InsightChip(
                                label: "Unsupervised",
                                count: unsupervisedCount,
                                systemIcon: "person.fill.checkmark",
                                tint: Theme.Colors.available
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if showCybercab {
                        NavigationLink {
                            CybercabView()
                        } label: {
                            InsightChip(
                                label: "Cybercabs",
                                count: cybercabCount,
                                systemIcon: "bolt.fill",
                                tint: Theme.Colors.teslaAmber
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if showDeprecated {
                        InsightChip(
                            label: "Inactive",
                            count: deprecatedCount,
                            systemIcon: "archivebox.fill",
                            tint: Theme.Colors.textMuted
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - Insight Chip
private struct InsightChip: View {
    let label: String
    let count: Int
    let systemIcon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            // Left accent bar
            RoundedRectangle(cornerRadius: 1)
                .fill(tint)
                .frame(width: 2, height: 16)

            Image(systemName: systemIcon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)

            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Colors.textSecondary)

            Text("\(count)")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(tint.opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 10)
        .liquidGlass(cornerRadius: Theme.CornerRadius.medium)
    }
}
