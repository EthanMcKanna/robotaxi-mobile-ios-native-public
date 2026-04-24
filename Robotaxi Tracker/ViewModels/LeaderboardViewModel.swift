//
//  LeaderboardViewModel.swift
//  Robotaxi Tracker
//

import Foundation

@Observable
final class LeaderboardViewModel {
    // MARK: - State
    var entries: [LeaderboardEntry] = []
    var isLoading = false
    var error: Error?

    // MARK: - Selection State
    var selectedCategory: LeaderboardCategory = .trips
    var selectedTimeframe: LeaderboardTimeframe = .allTime
    var selectedVehicleMode: LeaderboardVehicleMode = .whoRodeFirst

    // MARK: - Private Properties
    private let convex = ConvexService.shared
    private let cache = CacheService.shared
    private var hasLoadedOnce = false

    // MARK: - Computed Properties

    /// Get the primary value for a leaderboard entry based on the selected category
    func getValue(for entry: LeaderboardEntry, distanceUnit: DistanceUnit) -> String {
        switch selectedCategory {
        case .vehicles:
            return formatNumber(entry.vehiclesApproved)
        case .trips:
            return formatNumber(entry.tripsApproved)
        case .miles:
            return formatMiles(entry.milesContributed, unit: distanceUnit)
        }
    }

    /// Get the label for the current category
    func categoryLabel(for distanceUnit: DistanceUnit) -> String {
        switch selectedCategory {
        case .vehicles:
            switch selectedVehicleMode {
            case .whoRodeFirst:
                return "rode first"
            case .whoAddedSyncedFirst:
                return "added first"
            }
        case .trips: return "trips"
        case .miles: return distanceUnit.abbreviation
        }
    }

    // MARK: - Load Data
    func loadData() async {
        let category = selectedCategory.apiValue
        let timeframe = selectedTimeframe.apiValue
        let vehiclesMode = selectedCategory == .vehicles ? selectedVehicleMode.apiValue : nil
        error = nil

        // Check cache first
        if let cached = cache.getLeaderboard(category: category, timeframe: timeframe, vehiclesMode: vehiclesMode) {
            entries = cached
            print("[LeaderboardViewModel] Using cached leaderboard data")

            // If cache is valid and we've loaded once, skip network fetch
            let cacheKey = CacheKey.leaderboard(category: category, timeframe: timeframe, vehiclesMode: vehiclesMode)
            if cache.hasValidCache(cacheKey) && hasLoadedOnce {
                return
            }
        }

        // Show loading only if no cached data
        if entries.isEmpty {
            isLoading = true
        }

        do {
            let response = try await convex.fetchLeaderboard(
                category: category,
                timeframe: timeframe,
                limit: 25,
                vehiclesMode: vehiclesMode
            )
            let normalized = normalizeEntries(response.data)
            cache.setLeaderboard(normalized, category: category, timeframe: timeframe, vehiclesMode: vehiclesMode)
            entries = normalized
            hasLoadedOnce = true
        } catch {
            self.error = error
            print("[LeaderboardViewModel] Error loading leaderboard: \(error)")
        }

        isLoading = false
    }

    // MARK: - Actions
    func selectCategory(_ category: LeaderboardCategory) async {
        selectedCategory = category
        await loadData()
    }

    func selectTimeframe(_ timeframe: LeaderboardTimeframe) async {
        selectedTimeframe = timeframe
        await loadData()
    }

    func refresh() async {
        // Invalidate cache to force fresh data
        let vehiclesMode = selectedCategory == .vehicles ? selectedVehicleMode.apiValue : nil
        let cacheKey = CacheKey.leaderboard(
            category: selectedCategory.apiValue,
            timeframe: selectedTimeframe.apiValue,
            vehiclesMode: vehiclesMode
        )
        cache.invalidate(cacheKey)
        hasLoadedOnce = false
        await loadData()
    }

    // MARK: - Private Helpers
    private func formatNumber(_ num: Int) -> String {
        if num >= 1000 {
            return String(format: "%.1fk", Double(num) / 1000.0)
        }
        return "\(num)"
    }

    private func formatMiles(_ miles: Double, unit: DistanceUnit) -> String {
        let value = unit.convert(miles)
        if value >= 1000 {
            return String(format: "%.1fk", value / 1000.0)
        }
        return String(format: "%.0f", value)
    }

    private func normalizeEntries(_ entries: [LeaderboardEntry]) -> [LeaderboardEntry] {
        let filtered = entries.filter { entry in
            switch selectedCategory {
            case .vehicles:
                return entry.vehiclesApproved > 0
            case .trips:
                return entry.tripsApproved > 0
            case .miles:
                return entry.milesContributed > 0
            }
        }

        return filtered.prefix(25).enumerated().map { index, entry in
            LeaderboardEntry(
                userId: entry.userId,
                username: entry.username,
                twitterUsername: entry.twitterUsername,
                displayName: entry.displayName,
                avatarUrl: entry.avatarUrl,
                avatarSource: entry.avatarSource,
                vehiclesApproved: entry.vehiclesApproved,
                tripsApproved: entry.tripsApproved,
                milesContributed: entry.milesContributed,
                totalContributions: entry.totalContributions,
                rank: index + 1
            )
        }
    }
}

// MARK: - Leaderboard Category
enum LeaderboardCategory: String, CaseIterable, Identifiable {
    case trips
    case vehicles
    case miles

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .trips: return "Trips"
        case .vehicles: return "Vehicles"
        case .miles: return "Miles"
        }
    }

    var icon: String {
        switch self {
        case .vehicles: return "car.fill"
        case .trips: return "road.lanes"
        case .miles: return "location.fill"
        }
    }

    var apiValue: String {
        rawValue
    }
}

// MARK: - Leaderboard Timeframe
enum LeaderboardTimeframe: String, CaseIterable, Identifiable {
    case allTime
    case monthly
    case weekly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .allTime: return "All Time"
        case .monthly: return "This Month"
        case .weekly: return "This Week"
        }
    }

    var apiValue: String {
        switch self {
        case .allTime: return "all-time"
        case .monthly: return "monthly"
        case .weekly: return "weekly"
        }
    }
}

enum LeaderboardVehicleMode: String, CaseIterable, Identifiable {
    case whoRodeFirst
    case whoAddedSyncedFirst

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .whoRodeFirst:
            return "Who Rode First"
        case .whoAddedSyncedFirst:
            return "Who Added First"
        }
    }

    var apiValue: String {
        switch self {
        case .whoRodeFirst:
            return "who-rode-first"
        case .whoAddedSyncedFirst:
            return "who-added-synced-first"
        }
    }
}
