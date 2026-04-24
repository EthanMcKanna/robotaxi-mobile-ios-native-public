//
//  HomeView.swift
//  Robotaxi Tracker
//

import SwiftUI

// MARK: - Official Waymo Fleet Numbers
// Mirrors web official Waymo constants/timeline.
struct WaymoOfficialFleetTimelinePoint {
    let date: String // YYYY-MM-DD
    let fleet: Int
    let source: String
}

enum WaymoOfficialFleet {
    static let totalSlug = "waymo-official-total"
    static let totalName = "Official Fleet"

    // Waymo commercial fleet milestones (same set as web).
    static let timeline: [WaymoOfficialFleetTimelinePoint] = [
        .init(date: "2024-08-20", fleet: 700, source: "CNBC, Aug 20 2024"),
        .init(date: "2025-05-05", fleet: 1500, source: "Waymo Blog, May 5 2025"),
        .init(date: "2025-08-31", fleet: 2000, source: "TechCrunch, Aug 31 2025"),
        .init(date: "2025-11-20", fleet: 2500, source: "Reuters, Nov 20 2025"),
        .init(date: "2025-12-11", fleet: 3067, source: "CBS, Dec 11 2025")
    ]

    // City-level UI snapshot (same as web).
    private static let numbers: [String: Int] = [
        "bay-area-waymo": 1000,
        "los-angeles": 700,
        "phoenix": 500,
        "austin-waymo": 200,
        "atlanta": 100,
        "miami": 30
    ]

    private static let estimatedSlugs: Set<String> = ["miami"]

    private static let slugAliases: [String: String] = [
        "bay-area": "bay-area-waymo",
        "bay_area": "bay-area-waymo",
        "sf-bay-area": "bay-area-waymo",
        "sf_bay_area": "bay-area-waymo",
        "austin": "austin-waymo"
    ]

    static func officialCount(for slug: String) -> Int? {
        numbers[canonicalSlug(for: slug)]
    }

    static func isEstimated(for slug: String) -> Bool {
        estimatedSlugs.contains(canonicalSlug(for: slug))
    }

    static var latestOfficialFleet: Int {
        timeline.last?.fleet ?? numbers.values.reduce(0, +)
    }

    private static func canonicalSlug(for slug: String) -> String {
        let normalized = slug.lowercased().replacingOccurrences(of: "_", with: "-")
        return slugAliases[normalized] ?? normalized
    }
}

struct HomeView: View {
    @Bindable var viewModel: HomeViewModel
    @Binding var selectedTab: Tab
    let onShowUnsupervisedVehicles: () -> Void
    @Environment(\.appLayoutContext) private var layout

    private var providerBackgroundColor: Color {
        viewModel.selectedProvider == .tesla ? Theme.Colors.teslaRed : Theme.Colors.waymoTeal
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.dashboard) {
                    VStack(spacing: Theme.Spacing.xl) {
                        if layout.isExpanded {
                            HStack(alignment: .top, spacing: Theme.Spacing.lg) {
                                VStack(spacing: Theme.Spacing.xl) {
                                    dashboardHeader
                                        .zIndex(100)

                                    if viewModel.supportsWaitTimes {
                                        serviceAvailabilityChart
                                    }

                                    fleetGrowthChart
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                VStack(spacing: Theme.Spacing.xl) {
                                    vehicleRankingsSection

                                    leaderboardLink
                                }
                                .padding(.top, Theme.Spacing.md)
                                .frame(width: min(max(layout.width * 0.34, 320), 420), alignment: .top)
                            }
                        } else {
                            dashboardHeader
                                .zIndex(100)

                            if viewModel.supportsWaitTimes {
                                serviceAvailabilityChart
                            }

                            fleetGrowthChart
                            vehicleRankingsSection
                            leaderboardLink
                        }

                        Spacer(minLength: Theme.Spacing.xxxl)
                    }
                    .padding(.top, Theme.Spacing.sm)
                    .background(alignment: .top) {
                        // Provider-tinted ambient glow — scrolls with content
                        RadialGradient(
                            colors: [
                                providerBackgroundColor.opacity(0.08),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: 240
                        )
                        .frame(height: 400)
                        .offset(y: -60)
                        .allowsHitTesting(false)
                        .animation(.easeInOut(duration: 0.5), value: viewModel.selectedProvider)
                    }
                }
            }
            .background(Color.black.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    EmptyView()
                }
            }
            .refreshable {
                await viewModel.refresh()
            }
        }
        .task {
            await viewModel.loadData()
        }
    }

    private var dashboardHeader: some View {
        HomeDashboardHeaderView(
            selectedProvider: viewModel.selectedProvider,
            selectedArea: viewModel.selectedServiceArea,
            serviceAreas: viewModel.serviceAreas,
            onProviderSelect: { provider in
                guard provider != viewModel.selectedProvider else { return }
                Task { await viewModel.selectProvider(provider) }
            },
            onAreaSelect: { area in
                Task { await viewModel.selectServiceArea(area) }
            },
            cityVehicles: viewModel.cityVehicles,
            cityVehiclesNonTestTotal: viewModel.cityVehiclesNonTestTotal,
            cityVehiclesIncludingTest: viewModel.cityVehiclesIncludingTest,
            use30DayFilter: viewModel.use30DayFilter,
            deprecatedCount: viewModel.deprecatedCityVehicles.count,
            showWaitTimeCard: viewModel.supportsWaitTimes,
            formattedWaitTime: viewModel.formattedAverageWaitTime,
            waitTimeStatus: viewModel.waitTimeStatus,
            availablePoints: viewModel.availablePointsCount,
            totalPoints: viewModel.totalPointsCount,
            cybercabCount: viewModel.cybercabCityVehicles.count,
            unsupervisedCount: viewModel.unsupervisedCityVehicles.count,
            isLoading: viewModel.isLoading,
            serviceAreaSlug: viewModel.selectedServiceArea?.slug,
            onShowUnsupervisedVehicles: onShowUnsupervisedVehicles,
            selectedTab: $selectedTab
        )
    }

    private var serviceAvailabilityChart: some View {
        ServiceAvailabilityChartView(
            data: viewModel.waitTimeHistory,
            selectedPeriod: viewModel.selectedWaitTimePeriod,
            onPeriodChange: { period in
                Task { await viewModel.selectWaitTimePeriod(period) }
            },
            isLoading: viewModel.isLoading || viewModel.isWaitTimeHistoryLoading
        )
    }

    private var fleetGrowthChart: some View {
        FleetGrowthChartView(
            data: viewModel.fleetGrowthData,
            serviceAreas: viewModel.serviceAreas,
            isLoading: viewModel.isLoading,
            provider: viewModel.selectedProvider
        )
    }

    private var vehicleRankingsSection: some View {
        VehicleRankingsSectionView(
            vehicles: viewModel.rankedVehicles,
            isLoading: viewModel.isLoading,
            maxColumns: layout.isExpanded ? 2 : 4,
            sortOption: $viewModel.vehicleRankingSortOption,
            selectedTab: $selectedTab
        )
    }

    private var leaderboardLink: some View {
        NavigationLink {
            LeaderboardView()
        } label: {
            LeaderboardPreviewCard()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Time Range
enum TimeRange: String, CaseIterable, Identifiable {
    case oneHour = "1H"
    case twelveHours = "12H"
    case twentyFourHours = "24H"

    var id: String { rawValue }
}
