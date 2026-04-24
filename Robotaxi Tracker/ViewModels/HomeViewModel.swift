//
//  HomeViewModel.swift
//  Robotaxi Tracker
//

import Foundation
import SwiftUI

@Observable
final class HomeViewModel {
    // MARK: - State
    var vehicles: [Vehicle] = []
    var serviceAreas: [ServiceArea] = []
    var trips: [Trip] = []
    var serviceAreaWaitTimes: [String: ServiceAreaWaitTime] = [:]  // Aggregated wait times from Convex
    var waitTimeHistory: [WaitTimeHistoryPoint] = []
    var isLoading = false
    var isWaitTimeHistoryLoading = false
    var error: Error?
    private var waitTimeHistoryCache: [String: [WaitTimeHistoryPoint]] = [:]
    private var waitTimeHistoryTask: Task<Void, Never>?
    private var loadRequestID: UInt64 = 0

    // MARK: - Caching
    private let cache = CacheService.shared
    private var hasLoadedOnce = false
    private static let historyMergeTolerance: TimeInterval = 120
    private static let historyTimestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    // MARK: - Selection State
    var selectedProvider: VehicleProvider = LocalPreferences.defaultProvider()
    var selectedServiceArea: ServiceArea?
    var selectedWaitTimePeriod: WaitTimePeriod = .oneHour
    var vehicleRankingSortOption: VehicleRankingSortOption = .recentlyDiscovered

    // MARK: - Computed Properties

    private var selectedAreaVehicles: [Vehicle] {
        guard let area = selectedServiceArea else { return [] }
        return vehicles.filter { $0.serviceAreaId == area.id }
    }

    private var selectedAreaNonTestVehicles: [Vehicle] {
        selectedAreaVehicles.filter { !$0.isTestOrCybercab }
    }

    var use30DayFilter: Bool {
        guard selectedProvider == .tesla, let area = selectedServiceArea else { return false }
        let slug = WaitTimeServiceAreaMapping.slug(for: area)
        return slug != "bay_area"
    }

    var activeCityVehicles: [Vehicle] {
        let vehicles = selectedAreaNonTestVehicles
        guard use30DayFilter else { return vehicles }

        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        return vehicles.filter { vehicle in
            let firstSpotted = vehicle.firstSpotted ?? Date.distantPast
            let lastSpotted = vehicle.lastSpotted ?? Date.distantPast
            return firstSpotted >= cutoff || lastSpotted >= cutoff
        }
    }

    var deprecatedCityVehicles: [Vehicle] {
        guard use30DayFilter else { return [] }
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        return selectedAreaNonTestVehicles.filter { vehicle in
            guard let lastSpotted = vehicle.lastSpotted else { return false }
            return lastSpotted < cutoff
        }
    }

    var unsupervisedCityVehicles: [Vehicle] {
        guard selectedProvider == .tesla else { return [] }
        return selectedAreaNonTestVehicles.filter { $0.isUnsupervisedPassengerResolved }
    }

    var cybercabCityVehicles: [Vehicle] {
        selectedAreaVehicles.filter { $0.isCybercab }
    }

    var supportsWaitTimes: Bool {
        guard let area = selectedServiceArea else { return false }
        return WaitTimeServiceAreaMapping.supportsWaitTimes(for: area)
    }

    private func loadWaymoWaitTimeSummaryIfNeeded(for area: ServiceArea) async {
        guard area.provider == .waymo else { return }
        let areaSlug = WaitTimeServiceAreaMapping.slug(for: area)

        do {
            let response = try await api.fetchWaitTimePoints(area: areaSlug, provider: .waymo)
            let summary = Self.buildSummaryFromPoints(
                response.points,
                serviceAreaName: response.serviceArea ?? area.name,
                collectedAt: response.collectedAt
            )
            serviceAreaWaitTimes[areaSlug] = summary
        } catch {
            print("[HomeViewModel] Failed to load Waymo wait time summary: \(error)")
        }
    }

    private static func buildSummaryFromPoints(
        _ points: [WaitTimePoint],
        serviceAreaName: String,
        collectedAt: Date?
    ) -> ServiceAreaWaitTime {
        let availablePoints = points.filter { $0.isAvailable }
        let etaValues = availablePoints.compactMap { $0.etaMinutes }
        let avgEta = etaValues.isEmpty ? nil : etaValues.reduce(0, +) / Double(etaValues.count)
        let minEta = etaValues.min()
        let maxEta = etaValues.max()

        return ServiceAreaWaitTime(
            serviceArea: serviceAreaName,
            avgEtaMinutes: avgEta,
            minEtaMinutes: minEta,
            maxEtaMinutes: maxEta,
            availablePointCount: etaValues.count,
            unavailablePointCount: max(0, points.count - etaValues.count),
            totalPoints: points.count,
            collectedAt: collectedAt ?? Date()
        )
    }

    // City-specific vehicle counts
    var cityVehicles: Int {
        activeCityVehicles.count
    }

    var cityVehiclesIncludingTest: Int {
        selectedAreaVehicles.count
    }

    var cityVehiclesNonTestTotal: Int {
        selectedAreaNonTestVehicles.count
    }

    var totalVehicles: Int {
        vehicles.filter { !$0.isTestOrCybercab }.count
    }

    var totalVehiclesIncludingTest: Int {
        vehicles.count
    }

    var totalMiles: Double {
        trips.reduce(0) { $0 + $1.miles }
    }

    // Wait time stats for current area (using API-aggregated data)
    var currentServiceAreaWaitTime: ServiceAreaWaitTime? {
        guard let area = selectedServiceArea else { return nil }
        let slug = WaitTimeServiceAreaMapping.slug(for: area)
        return serviceAreaWaitTimes[slug] ?? serviceAreaWaitTimes[area.slug]
    }

    var availablePointsCount: Int {
        currentServiceAreaWaitTime?.availablePointCount ?? 0
    }

    var totalPointsCount: Int {
        currentServiceAreaWaitTime?.totalPoints ?? 0
    }

    var averageWaitTime: Double? {
        currentServiceAreaWaitTime?.avgEtaMinutes
    }

    var formattedAverageWaitTime: String {
        guard let waitTime = currentServiceAreaWaitTime else { return "N/A" }
        return waitTime.formattedEta
    }

    var waitTimeStatus: WaitTimeStatus {
        currentServiceAreaWaitTime?.status ?? .highDemand
    }

    var serviceAreaStats: [ServiceAreaStats] {
        serviceAreas.map { area in
            let areaVehicles = vehicles.filter { $0.serviceAreaId == area.id && !$0.isTestOrCybercab }
            let areaTrips = trips.filter { $0.serviceAreaId == area.id }
            let areaMiles = areaTrips.reduce(0.0) { $0 + $1.miles }
            return ServiceAreaStats(
                serviceAreaId: area.id,
                serviceAreaName: area.name,
                serviceAreaSlug: area.slug,
                totalTrips: areaTrips.count,
                totalMiles: areaMiles,
                totalVehicles: areaVehicles.count
            )
        }
    }


    var recentTrips: [Trip] {
        Array(trips.prefix(10))
    }

    // Fleet growth data for the chart (cumulative count over time by service area)
    var fleetGrowthData: [FleetGrowthDataPoint] {
        if selectedProvider == .waymo {
            return waymoOfficialFleetGrowthData()
        }

        let calendar = Calendar.current

        // Group non-test vehicles by local calendar day + service area.
        var vehiclesByDayAndArea: [Date: [String: Int]] = [:]  // day -> areaId -> additions

        for vehicle in vehicles where !vehicle.isTestOrCybercab {
            guard let firstSpotted = vehicle.firstSpotted else { continue }
            guard let areaId = vehicle.serviceAreaId else { continue }

            let day = calendar.startOfDay(for: firstSpotted)
            vehiclesByDayAndArea[day, default: [:]][areaId, default: 0] += 1
        }

        guard let firstDay = vehiclesByDayAndArea.keys.min() else { return [] }
        let today = calendar.startOfDay(for: Date())
        let lastObservedDay = vehiclesByDayAndArea.keys.max() ?? today
        let lastDay = max(today, lastObservedDay)

        var cumulativeTotalsByAreaId: [String: Int] = [:]
        for area in serviceAreas {
            cumulativeTotalsByAreaId[area.id] = 0
        }

        var points: [FleetGrowthDataPoint] = []
        var currentDay = firstDay

        while currentDay <= lastDay {
            if let dailyAdditions = vehiclesByDayAndArea[currentDay] {
                for (areaId, count) in dailyAdditions where cumulativeTotalsByAreaId[areaId] != nil {
                    cumulativeTotalsByAreaId[areaId, default: 0] += count
                }
            }

            var areaCounts: [String: Int] = [:]
            for area in serviceAreas {
                areaCounts[area.slug] = cumulativeTotalsByAreaId[area.id] ?? 0
            }

            points.append(FleetGrowthDataPoint(
                date: currentDay,
                areaCounts: areaCounts,
                total: areaCounts.values.reduce(0, +)
            ))

            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: currentDay) else {
                break
            }
            currentDay = nextDay
        }

        return points
    }

    private func waymoOfficialFleetGrowthData() -> [FleetGrowthDataPoint] {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"

        let timeline = WaymoOfficialFleet.timeline.compactMap { point -> (date: Date, fleet: Int, source: String)? in
            guard let parsed = formatter.date(from: point.date) else { return nil }
            return (date: parsed, fleet: point.fleet, source: point.source)
        }
        .sorted { $0.date < $1.date }

        guard let firstPoint = timeline.first, let lastPoint = timeline.last else {
            return []
        }

        let milestoneByDate = Dictionary(uniqueKeysWithValues: timeline.map { (dateOnly($0.date), $0.source) })
        var points: [FleetGrowthDataPoint] = []

        var currentDate = dateOnly(firstPoint.date)
        let endDate = dateOnly(lastPoint.date)
        while currentDate <= endDate {
            let fleet = interpolateWaymoFleet(at: currentDate, timeline: timeline)
            let source = milestoneByDate[currentDate]
            points.append(FleetGrowthDataPoint(
                date: currentDate,
                areaCounts: [WaymoOfficialFleet.totalSlug: fleet],
                total: fleet,
                source: source,
                isOfficial: source != nil
            ))

            guard let next = Calendar.current.date(byAdding: .day, value: 1, to: currentDate) else {
                break
            }
            currentDate = next
        }

        return points
    }

    private func interpolateWaymoFleet(
        at targetDate: Date,
        timeline: [(date: Date, fleet: Int, source: String)]
    ) -> Int {
        guard let first = timeline.first, let last = timeline.last else { return 0 }
        let target = targetDate.timeIntervalSince1970
        let firstTime = first.date.timeIntervalSince1970
        let lastTime = last.date.timeIntervalSince1970

        if target <= firstTime { return first.fleet }
        if target >= lastTime { return last.fleet }

        for index in 0..<(timeline.count - 1) {
            let start = timeline[index]
            let end = timeline[index + 1]
            let startTime = start.date.timeIntervalSince1970
            let endTime = end.date.timeIntervalSince1970

            if target > endTime { continue }
            let range = endTime - startTime
            if range <= 0 { return end.fleet }

            let progress = (target - startTime) / range
            return Int(round(Double(start.fleet) + (Double(end.fleet - start.fleet) * progress)))
        }

        return last.fleet
    }

    private func dateOnly(_ date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    // Ranked vehicles for the Vehicle Rankings section
    var rankedVehicles: [Vehicle] {
        let areaVehicles: [Vehicle]
        if let area = selectedServiceArea {
            areaVehicles = vehicles.filter { $0.serviceAreaId == area.id }
        } else {
            areaVehicles = vehicles
        }

        switch vehicleRankingSortOption {
        case .recentlyDiscovered:
            return areaVehicles
                .filter { !$0.isTestOrCybercab }
                .sorted { $0.sortableFirstSpotted > $1.sortableFirstSpotted }
        case .recentlySpotted:
            return areaVehicles
                .filter { !$0.isTestOrCybercab }
                .sorted {
                    let date0 = $0.lastSpotted ?? $0.sortableFirstSpotted
                    let date1 = $1.lastSpotted ?? $1.sortableFirstSpotted
                    return date0 > date1
                }
        }
    }

    // MARK: - Private Properties
    private let convex = ConvexService.shared
    private let api = APIClient.shared

    // MARK: - Load Data
    private var preferredCityNameForProviderSwitch: String?

    func loadData() async {
        loadRequestID &+= 1
        let requestID = loadRequestID
        let providerKey = selectedProvider.rawValue
        error = nil

        print("[HomeViewModel] Loading data for provider: \(selectedProvider)")

        // Try to show cached data immediately
        var hasCachedData = false

        if let cachedAreas = cache.getServiceAreasStale()?.data {
            let areas = cachedAreas.filter { $0.provider == selectedProvider }
            serviceAreas = areas
            if areas.isEmpty {
                selectedServiceArea = nil
            } else {
                setDefaultServiceAreaIfNeeded(from: areas, preferredCityName: preferredCityNameForProviderSwitch)
                preferredCityNameForProviderSwitch = nil
            }
            hasCachedData = true
            print("[HomeViewModel] Using cached service areas: \(areas.count)")
        }

        if let cachedVehicles = cache.getVehiclesStale(provider: providerKey)?.data {
            vehicles = cachedVehicles.filter { $0.provider == selectedProvider }
            hasCachedData = true
            print("[HomeViewModel] Using cached vehicles: \(vehicles.count)")
        }

        if let cachedTrips = cache.getTripsStale()?.data {
            trips = cachedTrips
            hasCachedData = true
            print("[HomeViewModel] Using cached trips: \(trips.count)")
        }

        if supportsWaitTimes {
            if let cachedWaitTimes = cache.getWaitTimesUnifiedStale(provider: providerKey)?.data, !cachedWaitTimes.isEmpty {
                serviceAreaWaitTimes = cachedWaitTimes
                hasCachedData = true
                print("[HomeViewModel] Using cached wait times")
            } else if !serviceAreaWaitTimes.isEmpty {
                // Keep last-known values visible while fresh wait-time data is loading.
                hasCachedData = true
                print("[HomeViewModel] Keeping in-memory wait times during refresh")
            }
        } else {
            serviceAreaWaitTimes = [:]
        }

        // If we have valid cache and already loaded once, skip network fetch
        let hasValidVehicleCache = cache.getVehicles(provider: providerKey) != nil
        let hasValidAreasCache = cache.getServiceAreas() != nil
        if hasValidVehicleCache && hasValidAreasCache && hasLoadedOnce {
            print("[HomeViewModel] Using valid cache, skipping network fetch")
            // Still load wait time history if needed
            if supportsWaitTimes {
                await loadWaitTimeHistory()
            }
            if requestID == loadRequestID {
                isLoading = false
            }
            return
        }

        // Show loading only if we don't have cached data
        if !hasCachedData {
            isLoading = true
        }

        do {
            // Load service areas first (without provider filter to see all areas)
            print("[HomeViewModel] Fetching service areas...")
            let allAreas: [ServiceArea] = try await convex.fetchServiceAreas()
            guard requestID == loadRequestID else { return }
            print("[HomeViewModel] Loaded \(allAreas.count) total service areas")

            // Cache all areas
            cache.setServiceAreas(allAreas)

            // Filter by provider client-side
            let areas = allAreas.filter { $0.provider == selectedProvider }
            serviceAreas = areas
            print("[HomeViewModel] Filtered to \(areas.count) \(selectedProvider.rawValue) service areas")

            // Set default selected area if not set
            setDefaultServiceAreaIfNeeded(from: areas, preferredCityName: preferredCityNameForProviderSwitch)

            // Clear the preferred city name after use
            preferredCityNameForProviderSwitch = nil

            // Load vehicles for selected provider
            print("[HomeViewModel] Fetching vehicles...")
            let vehicleData: [Vehicle] = try await convex.fetchVehicles(
                provider: selectedProvider,
                limit: 1000,
                includeTestVehicles: true
            )
            guard requestID == loadRequestID else { return }
            print("[HomeViewModel] Loaded \(vehicleData.count) total vehicles")

            // Cache vehicles by provider
            cache.setVehicles(vehicleData, provider: providerKey)
            vehicles = vehicleData
            print("[HomeViewModel] Filtered to \(vehicleData.count) \(selectedProvider.rawValue) vehicles")

            // Load trips
            print("[HomeViewModel] Fetching trips...")
            let tripData: [Trip] = try await convex.fetchTrips(limit: 100)
            guard requestID == loadRequestID else { return }
            cache.setTrips(tripData)
            trips = tripData
            print("[HomeViewModel] Loaded \(tripData.count) trips")

            // Load wait times via REST API (provider-aware unified endpoint)
            if supportsWaitTimes {
                do {
                    print("[HomeViewModel] Fetching wait times via REST API for \(selectedProvider.rawValue)...")
                    let response = try await api.fetchWaitTimes(provider: selectedProvider)
                    guard requestID == loadRequestID else { return }
                    cache.setWaitTimesUnified(response.data, provider: providerKey)
                    serviceAreaWaitTimes = response.data
                    print("[HomeViewModel] Loaded wait times for \(response.data.count) service areas")
                    for (key, value) in response.data {
                        print("[HomeViewModel] \(key): \(value.availablePointCount)/\(value.totalPoints) available, avg: \(value.avgEtaMinutes ?? -1) min")
                    }
                } catch {
                    if selectedProvider == .waymo, let area = selectedServiceArea {
                        print("[HomeViewModel] Unified wait time fetch failed for Waymo, falling back to points summary")
                        await loadWaymoWaitTimeSummaryIfNeeded(for: area)
                    } else {
                        throw error
                    }
                }

                await loadWaitTimeHistory()
            }

            hasLoadedOnce = true
        } catch {
            guard requestID == loadRequestID else { return }
            print("[HomeViewModel] ERROR: \(error)")
            self.error = error
        }

        if requestID == loadRequestID {
            isLoading = false
        }
    }

    private func setDefaultServiceAreaIfNeeded(from areas: [ServiceArea], preferredCityName: String? = nil) {
        // Set default selected area if not set
        // Priority: 1) Match by city name (for provider switching), 2) Saved preference, 3) Default
        if selectedServiceArea == nil || selectedServiceArea?.provider != selectedProvider {
            // First, try to match by city name (when switching providers)
            if let cityName = preferredCityName,
               let matchingArea = areas.first(where: { $0.name == cityName }) {
                selectedServiceArea = matchingArea
                return
            }

            // Then, check saved preferences
            if let preferredSlug = LocalPreferences.defaultServiceAreaSlug(for: selectedProvider),
               let preferredArea = areas.first(where: { $0.slug == preferredSlug }) {
                selectedServiceArea = preferredArea
                return
            }

            // Finally, use provider defaults
            if selectedProvider == .tesla {
                selectedServiceArea = areas.first { $0.slug == "austin" } ?? areas.first
            } else {
                selectedServiceArea = areas.first { $0.slug == "phoenix" } ?? areas.first
            }
        }
    }

    func loadWaitTimeHistory() async {
        guard let area = selectedServiceArea else { return }
        guard supportsWaitTimes else {
            waitTimeHistoryTask?.cancel()
            waitTimeHistory = []
            isWaitTimeHistoryLoading = false
            return
        }

        let cacheKey = "\(selectedProvider.rawValue)|\(area.slug)|\(selectedWaitTimePeriod.rawValue)"

        // Show cached data immediately if available
        if let cached = waitTimeHistoryCache[cacheKey], !cached.isEmpty {
            waitTimeHistory = cached
        } else {
            isWaitTimeHistoryLoading = true
        }

        waitTimeHistoryTask?.cancel()

        // Fetch + aggregate off the main thread to keep UI responsive
        let areaSlug = WaitTimeServiceAreaMapping.slug(for: area)
        let provider = area.provider
        let hours = selectedWaitTimePeriod.hours
        let requestKey = cacheKey
        waitTimeHistoryTask = Task { @MainActor [areaSlug, hours, requestKey, provider] in
            let result = await Task.detached(priority: .userInitiated) {
                try await Self.fetchWaitTimeHistoryData(
                    areaSlug: areaSlug,
                    hours: hours,
                    provider: provider
                )
            }.result

            guard !Task.isCancelled else { return }
            let currentKey = "\(self.selectedProvider.rawValue)|\(self.selectedServiceArea?.slug ?? "")|\(self.selectedWaitTimePeriod.rawValue)"
            guard currentKey == requestKey else { return }

            switch result {
            case .success(let points):
                let merged = Self.mergedHistory(points, latestSummary: self.currentServiceAreaWaitTime)
                waitTimeHistory = merged
                waitTimeHistoryCache[requestKey] = merged
                print("[HomeViewModel] Loaded \(merged.count) aggregated history points")
            case .failure(let error):
                print("[HomeViewModel] Failed to load wait time history: \(error)")
                let existing = waitTimeHistoryCache[requestKey] ?? waitTimeHistory
                let merged = Self.mergedHistory(existing, latestSummary: self.currentServiceAreaWaitTime)
                waitTimeHistory = merged
                waitTimeHistoryCache[requestKey] = merged
            }

            isWaitTimeHistoryLoading = false
        }
    }

    private static func fetchWaitTimeHistoryData(
        areaSlug: String,
        hours: Int,
        provider: VehicleProvider
    ) async throws -> [WaitTimeHistoryPoint] {
        print("[HomeViewModel] Fetching wait time history for \(areaSlug) via REST API, hours: \(hours)...")

        // Use the REST API endpoint which returns pre-aggregated data
        let response = try await APIClient.shared.fetchWaitTimeHistory(area: areaSlug, hours: hours, provider: provider)

        print("[HomeViewModel] Loaded \(response.data.count) history points via REST API")

        return response.data
    }

    private static func mergedHistory(
        _ history: [WaitTimeHistoryPoint],
        latestSummary: ServiceAreaWaitTime?
    ) -> [WaitTimeHistoryPoint] {
        guard let latestSummary else { return sortedHistory(history) }

        let latestPoint = WaitTimeHistoryPoint(
            timestamp: historyTimestampFormatter.string(from: latestSummary.collectedAt),
            avgEtaMinutes: latestSummary.avgEtaMinutes,
            availableCount: latestSummary.availablePointCount,
            unavailableCount: latestSummary.unavailablePointCount,
            totalPoints: latestSummary.totalPoints
        )

        guard !history.isEmpty else { return [latestPoint] }

        var merged = history
        let datedHistory = history.enumerated().compactMap { index, point in
            WaitTimeDateParser.parse(point.timestamp).map { (index: index, date: $0) }
        }

        if let nearest = datedHistory.min(by: {
            abs($0.date.timeIntervalSince(latestSummary.collectedAt)) < abs($1.date.timeIntervalSince(latestSummary.collectedAt))
        }),
           abs(nearest.date.timeIntervalSince(latestSummary.collectedAt)) <= historyMergeTolerance {
            merged[nearest.index] = latestPoint
            return sortedHistory(merged)
        }

        if let latestHistoryDate = datedHistory.map(\.date).max(),
           latestSummary.collectedAt > latestHistoryDate {
            merged.append(latestPoint)
            return sortedHistory(merged)
        }

        return sortedHistory(merged)
    }

    private static func sortedHistory(_ history: [WaitTimeHistoryPoint]) -> [WaitTimeHistoryPoint] {
        history.sorted { left, right in
            let leftDate = WaitTimeDateParser.parse(left.timestamp)
            let rightDate = WaitTimeDateParser.parse(right.timestamp)

            switch (leftDate, rightDate) {
            case let (leftDate?, rightDate?):
                return leftDate < rightDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return left.timestamp < right.timestamp
            }
        }
    }

    // MARK: - Actions
    func selectProvider(_ provider: VehicleProvider) async {
        guard provider != selectedProvider else { return }

        // Store the current city name so loadData can match it in the new provider
        let currentCityName = selectedServiceArea?.name
        preferredCityNameForProviderSwitch = currentCityName

        selectedProvider = provider

        // Apply cached provider data immediately for smooth switching.
        if let cachedAreas = cache.getServiceAreasStale()?.data {
            let providerAreas = cachedAreas.filter { $0.provider == provider }
            serviceAreas = providerAreas
            setDefaultServiceAreaIfNeeded(from: providerAreas, preferredCityName: currentCityName)
        } else {
            selectedServiceArea = nil
        }

        await loadData()
    }

    func selectServiceArea(_ area: ServiceArea) async {
        selectedServiceArea = area
        if supportsWaitTimes {
            await loadWaitTimeHistory()
        } else {
            waitTimeHistory = []
        }
    }

    func selectWaitTimePeriod(_ period: WaitTimePeriod) async {
        selectedWaitTimePeriod = period
        await loadWaitTimeHistory()
    }

    func refresh() async {
        // Invalidate caches to force fresh data
        let providerKey = selectedProvider.rawValue
        cache.invalidate(CacheKey.vehicles(provider: providerKey))
        cache.invalidate(CacheKey.serviceAreas.rawValue)
        cache.invalidate(CacheKey.trips.rawValue)
        hasLoadedOnce = false
        await loadData()
    }
}


// MARK: - Wait Time Period
enum WaitTimePeriod: String, CaseIterable, Identifiable {
    case oneHour = "1h"
    case twelveHours = "12h"
    case twentyFourHours = "24h"

    var id: String { rawValue }

    var hours: Int {
        switch self {
        case .oneHour: return 1
        case .twelveHours: return 12
        case .twentyFourHours: return 24
        }
    }

    var displayName: String {
        switch self {
        case .oneHour: return "1H"
        case .twelveHours: return "12H"
        case .twentyFourHours: return "24H"
        }
    }
}

// MARK: - Fleet Growth Data Point
struct FleetGrowthDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let areaCounts: [String: Int]  // slug -> count
    let total: Int
    let source: String?
    let isOfficial: Bool

    func count(for slug: String) -> Int {
        areaCounts[slug] ?? 0
    }

    var displayDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    init(
        date: Date,
        areaCounts: [String: Int],
        total: Int,
        source: String? = nil,
        isOfficial: Bool = false
    ) {
        self.date = date
        self.areaCounts = areaCounts
        self.total = total
        self.source = source
        self.isOfficial = isOfficial
    }
}
