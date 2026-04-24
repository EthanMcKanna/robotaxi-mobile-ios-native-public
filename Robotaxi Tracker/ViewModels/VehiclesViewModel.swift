//
//  VehiclesViewModel.swift
//  Robotaxi Tracker
//

import Foundation
import SwiftUI

@Observable
final class VehiclesViewModel {
    // MARK: - State
    var vehicles: [Vehicle] = []
    var filteredVehicles: [Vehicle] = []
    var isLoading = false
    var error: Error?

    // MARK: - Filters
    var searchText: String = "" {
        didSet { applyFilters() }
    }
    var selectedProvider: VehicleProvider? {
        didSet {
            guard selectedProvider != oldValue else { return }
            if selectedProvider != .tesla {
                showUnsupervisedOnly = false
            }
            applyFilters()
        }
    }
    var selectedServiceArea: String? {
        didSet {
            guard selectedServiceArea != oldValue else { return }
            showUnsupervisedOnly = false
            applyFilters()
        }
    }
    var sortOption: SortOption = .lastSpotted {
        didSet {
            guard sortOption != oldValue else { return }
            applyFilters()
        }
    }
    var showUnsupervisedOnly: Bool = false {
        didSet {
            guard showUnsupervisedOnly != oldValue else { return }
            applyFilters()
        }
    }

    // MARK: - View State
    var viewMode: ViewMode = .grid

    // MARK: - Private
    private let convex = ConvexService.shared
    private let cache = CacheService.shared
    private var hasLoadedOnce = false

    // MARK: - Computed
    var serviceAreas: [String] {
        Array(Set(vehicles.compactMap { $0.serviceAreaId })).sorted()
    }

    // MARK: - Load Data
    func loadData() async {
        error = nil

        print("[VehiclesViewModel] Loading vehicles...")

        // Check cache first - use generic vehicles cache key for all vehicles
        let cacheKey = CacheKey.vehicles.rawValue
        if let cached: [Vehicle] = cache.get(cacheKey) {
            vehicles = cached
            applyFilters()
            print("[VehiclesViewModel] Using cached vehicles: \(cached.count)")

            // If cache is valid and we've loaded once, skip network fetch
            if cache.hasValidCache(cacheKey) && hasLoadedOnce {
                return
            }
        }

        // Show loading only if no cached data
        if vehicles.isEmpty {
            isLoading = true
        }

        do {
            // Load all vehicles without provider filter (filter client-side)
            let allVehicles: [Vehicle] = try await convex.fetchVehicles(
                provider: nil,
                limit: 1000,
                includeTestVehicles: true
            )

            print("[VehiclesViewModel] Loaded \(allVehicles.count) total vehicles")
            cache.set(cacheKey, data: allVehicles, ttl: cache.config.vehiclesTTL)
            vehicles = allVehicles
            applyFilters()
            hasLoadedOnce = true
        } catch {
            print("[VehiclesViewModel] Error: \(error)")
            self.error = error
        }

        isLoading = false
    }

    // MARK: - Filtering
    private func applyFilters() {
        var result = vehicles

        // Always exclude test vehicles (including Cybercab) from main list
        result = result.filter { !$0.isTestOrCybercab }

        // Provider filter
        if let provider = selectedProvider {
            result = result.filter { $0.provider == provider }
        }

        // Service area filter
        if let area = selectedServiceArea {
            result = result.filter { $0.serviceAreaId == area }
        }

        // Unsupervised passenger filter (Tesla only)
        if showUnsupervisedOnly {
            result = result.filter { $0.isUnsupervisedPassengerResolved }
        }

        // Search filter
        if !searchText.isEmpty {
            result = result.filter { vehicle in
                vehicle.plateNumber.localizedCaseInsensitiveContains(searchText) ||
                (vehicle.color?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }

        // Sort
        switch sortOption {
        case .lastSpotted:
            result.sort { ($0.lastSpotted ?? $0.sortableFirstSpotted) > ($1.lastSpotted ?? $1.sortableFirstSpotted) }
        case .firstSpotted:
            result.sort { $0.sortableFirstSpotted < $1.sortableFirstSpotted }
        case .plateNumber:
            result.sort { $0.plateNumber < $1.plateNumber }
        case .trips:
            result.sort { $0.totalTrips > $1.totalTrips }
        }

        filteredVehicles = result
    }

    // MARK: - Actions
    func refresh() async {
        // Invalidate cache to force fresh data
        cache.invalidate(CacheKey.vehicles.rawValue)
        hasLoadedOnce = false
        await loadData()
    }

    func clearFilters() {
        searchText = ""
        selectedProvider = nil
        selectedServiceArea = nil
        sortOption = .lastSpotted
        showUnsupervisedOnly = false
    }
}

// MARK: - Sort Option
enum SortOption: String, CaseIterable, Identifiable {
    case lastSpotted = "Last Spotted"
    case firstSpotted = "First Spotted"
    case plateNumber = "Plate Number"
    case trips = "Most Trips"

    var id: String { rawValue }
}

// MARK: - View Mode
enum ViewMode: String, CaseIterable {
    case grid
    case list

    var icon: String {
        switch self {
        case .grid: return "square.grid.2x2"
        case .list: return "list.bullet"
        }
    }
}
