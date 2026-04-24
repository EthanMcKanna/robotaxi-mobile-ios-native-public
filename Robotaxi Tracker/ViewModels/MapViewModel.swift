//
//  MapViewModel.swift
//  Robotaxi Tracker
//

import Foundation
import SwiftUI
import MapKit
import CoreLocation

@MainActor
@Observable
final class MapViewModel {
    // MARK: - State
    var waitTimePoints: [UnifiedWaitTime] = []
    var selectedPoint: UnifiedWaitTime?
    var isLoading = false
    var error: Error?

    // MARK: - Service Areas
    var serviceAreas: [ServiceArea] = []
    var selectedServiceArea: ServiceArea?
    var isLoadingServiceAreas = false

    // MARK: - Heatmap State
    var heatmapState = HeatmapState()
    var showHeatmap = true
    var isGeneratingHeatmap = false
    var enabledProviders: Set<VehicleProvider> = Set(VehicleProvider.allCases) // All providers enabled
    var currentZoom: Double = 9 // Matches default span of 0.5 for heatmap visibility

    // MARK: - User Location
    var isShowingUserLocation = false
    var userLocation: CLLocationCoordinate2D?
    private let locationManager = LocationManager()

    // Discretized zoom level for forcing marker re-renders (every 2 zoom levels to reduce lag)
    var zoomLevel: Int {
        Int(currentZoom / 2)
    }

    // MARK: - Point Detail Sheet State
    var isPointDetailSheetPresented = false
    var pointHistory: [PointWaitTimeHistoryPoint] = []
    var isLoadingPointHistory = false
    var pointHistoryError: Error?
    private var pointHistoryTask: Task<Void, Never>?

    // MARK: - Waymo Camera Monitoring
    var showWaymoCameraMonitoring = false
    var waymoDetections: [WaymoDetectionPoint] = []
    var waymoCameras: [WaymoCamera] = []
    var isLoadingWaymoCameraMonitoring = false
    var waymoCameraMonitoringError: Error?

    var selectedWaymoCamera: WaymoCamera?
    var isWaymoCameraSheetPresented = false
    var selectedWaymoCameraDetections: [WaymoCameraDetection] = []
    var isLoadingWaymoCameraDetections = false
    var selectedWaymoCameraDetectionsHasMore = false
    var selectedWaymoCameraImageLastModified: Date?

    // MARK: - Map State
    // Default zoom level that shows the heatmap (span ~0.5 = zoom ~9)
    private static let defaultRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 30.2672, longitude: -97.7431), // Austin
        span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
    )

    var cameraPosition: MapCameraPosition = .region(defaultRegion)

    /// Current map region for UIKit map view
    var mapRegion: MKCoordinateRegion = defaultRegion

    // MARK: - Private
    private let convex = ConvexService.shared
    private let api = APIClient.shared
    private let cache = CacheService.shared
    private var hasLoadedServiceAreas = false
    private var hasLoadedPoints = false
    private var waitTimeLoadTask: Task<Void, Never>?
    private var waymoCameraRefreshTask: Task<Void, Never>?
    private var selectedWaymoCameraRefreshTask: Task<Void, Never>?
    private var selectedWaymoCameraCursor: String?
    private var isRefreshingWaymoCameraMonitoring = false

    private func supportsWaitTimes(for area: ServiceArea) -> Bool {
        WaitTimeServiceAreaMapping.supportsWaitTimes(for: area)
    }

    // MARK: - Computed Properties
    var selectedServiceAreaName: String {
        selectedServiceArea?.name ?? "Austin"
    }

    var teslaServiceAreas: [ServiceArea] {
        serviceAreas.filter { $0.provider == .tesla }
    }

    var waymoServiceAreas: [ServiceArea] {
        serviceAreas.filter { $0.provider == .waymo }
    }

    /// All unique providers available in service areas
    var availableProviders: [VehicleProvider] {
        Array(Set(serviceAreas.map { $0.provider })).sorted { $0.rawValue < $1.rawValue }
    }

    /// Providers with wait time data for the selected city
    var waitTimeProvidersInSelectedCity: [VehicleProvider] {
        let providers = serviceAreasInSelectedCity
            .filter { supportsWaitTimes(for: $0) }
            .map { $0.provider }
        return Array(Set(providers)).sorted { $0.rawValue < $1.rawValue }
    }

    /// Selected provider for wait time data (if supported)
    var selectedWaitTimesProvider: VehicleProvider? {
        guard let area = selectedServiceArea, supportsWaitTimes(for: area) else { return nil }
        return area.provider
    }

    var waymoCameraMonitoringAvailable: Bool {
        guard let cityName = selectedServiceArea?.name else { return false }
        return serviceAreas.contains { area in
            guard area.name == cityName, area.provider == .waymo else { return false }
            let normalized = area.slug
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: "_", with: "-")
            return normalized == "austin-waymo" || normalized == "austin"
        }
    }

    var shouldShowWaymoCameraAnnotations: Bool {
        showWaymoCameraMonitoring && waymoCameraMonitoringAvailable
    }

    var effectiveMapWaitTimePoints: [UnifiedWaitTime] {
        (shouldShowWaymoCameraAnnotations || !showHeatmap) ? [] : waitTimePoints
    }

    var effectiveMapShowHeatmap: Bool {
        showHeatmap && !shouldShowWaymoCameraAnnotations
    }

    var latestWaymoDetection: WaymoDetectionPoint? {
        waymoDetections.last
    }

    var maxWaymoDetectionsInRange: Int {
        waymoDetections.map(\.waymoCount).max() ?? 0
    }

    var recentWaymoCameraActivity: [WaymoCamera] {
        waymoCameras
            .filter { $0.lastDetection != nil }
            .sorted { lhs, rhs in
                guard let lhsTime = lhs.lastDetection?.timestamp else { return false }
                guard let rhsTime = rhs.lastDetection?.timestamp else { return true }
                return lhsTime > rhsTime
            }
            .prefix(5)
            .map { $0 }
    }

    /// Service areas for enabled providers (excludes currently selected Tesla area to avoid double-rendering)
    var visibleServiceAreas: [ServiceArea] {
        serviceAreas.filter { area in
            enabledProviders.contains(area.provider) && area.id != selectedServiceArea?.id
        }
    }

    var boundaryCoordinates: [CLLocationCoordinate2D] {
        selectedServiceArea?.boundaryCoordinates ?? []
    }

    /// All service areas in the same city as the selected area (for showing multiple provider boundaries)
    var serviceAreasInSelectedCity: [ServiceArea] {
        guard let selectedName = selectedServiceArea?.name else { return [] }
        return serviceAreas.filter { $0.name == selectedName }
    }

    /// Service area boundaries for the map overlay (shows all providers in the selected city)
    var serviceAreaBoundaries: [ServiceAreaBoundary] {
        serviceAreasInSelectedCity
            .filter { area in
                guard enabledProviders.contains(area.provider) else { return false }
                if shouldShowWaymoCameraAnnotations {
                    return area.provider != .tesla
                }
                return true
            }
            .map { area in
            ServiceAreaBoundary(
                id: area.id,
                provider: area.provider,
                coordinates: area.boundaryCoordinates,
                isSelected: area.id == selectedServiceArea?.id
            )
        }
    }

    /// Unique city names from all service areas
    var uniqueCityNames: [String] {
        Array(Set(serviceAreas.map { $0.name })).sorted()
    }

    /// Get all providers available for a given city
    func providersForCity(_ cityName: String) -> [VehicleProvider] {
        serviceAreas
            .filter { $0.name == cityName }
            .map { $0.provider }
            .sorted { $0.rawValue < $1.rawValue }
    }

    func isProviderEnabled(_ provider: VehicleProvider) -> Bool {
        enabledProviders.contains(provider)
    }

    func selectWaitTimesProvider(_ provider: VehicleProvider) async {
        guard let cityName = selectedServiceArea?.name else { return }
        let areasInCity = serviceAreas.filter { $0.name == cityName }
        if let target = areasInCity.first(where: { $0.provider == provider && supportsWaitTimes(for: $0) }) {
            if target.id != selectedServiceArea?.id {
                await selectServiceArea(target)
            }
        }
    }

    // MARK: - Point Detail Computed Properties
    var selectedPointAverageWaitTime: Double? {
        let validPoints = pointHistory.compactMap { $0.etaMinutes }
        guard !validPoints.isEmpty else { return nil }
        return validPoints.reduce(0, +) / Double(validPoints.count)
    }

    var selectedPointAvailabilityPercentage: Double {
        guard !pointHistory.isEmpty else { return 0 }
        let availableCount = pointHistory.filter { $0.isAvailable }.count
        return Double(availableCount) / Double(pointHistory.count) * 100
    }

    /// Human-friendly title for a point based on its position in the selected service area.
    func pointDisplayTitle(for point: UnifiedWaitTime) -> String {
        let cityName = selectedServiceArea?.name ?? formattedServiceAreaName(point.serviceArea)

        guard let bounds = regionNamingBounds else {
            return cityName
        }

        let latRange = bounds.maxLat - bounds.minLat
        let lngRange = bounds.maxLng - bounds.minLng

        guard latRange > 0.0001, lngRange > 0.0001 else {
            return cityName
        }

        let latProgress = min(max((point.lat - bounds.minLat) / latRange, 0), 1)
        let lngProgress = min(max((point.lng - bounds.minLng) / lngRange, 0), 1)

        let vertical = directionalBucket(for: latProgress, low: "South", mid: "Central", high: "North")
        let horizontal = directionalBucket(for: lngProgress, low: "West", mid: "Central", high: "East")
        let regionTitle = combinedRegionLabel(vertical: vertical, horizontal: horizontal)

        return "\(regionTitle) \(cityName)"
    }

    // MARK: - Load Service Areas
    func loadServiceAreas(preferredArea: ServiceArea? = nil) async {
        // Check cache first
        if let cachedAreas = cache.getServiceAreas() {
            serviceAreas = cachedAreas
            print("[MapViewModel] Using cached service areas: \(cachedAreas.count)")

            // Select preferred area if provided, otherwise first Tesla area (for wait time data)
            if selectedServiceArea == nil {
                if let preferred = preferredArea,
                   let matchingArea = cachedAreas.first(where: { $0.slug == preferred.slug && $0.provider == preferred.provider }) {
                    await selectServiceArea(matchingArea)
                } else if let firstTesla = cachedAreas.first(where: { $0.provider == .tesla }) {
                    await selectServiceArea(firstTesla)
                } else if let firstArea = cachedAreas.first {
                    await selectServiceArea(firstArea)
                }
            }

            // If cache is valid and we've loaded once, skip network fetch
            if cache.hasValidCache(CacheKey.serviceAreas.rawValue) && hasLoadedServiceAreas {
                return
            }
        }

        // Show loading only if no cached data
        if serviceAreas.isEmpty {
            isLoadingServiceAreas = true
        }

        do {
            let areas = try await convex.fetchServiceAreas()
            cache.setServiceAreas(areas)
            serviceAreas = areas

            // Update selected service area with fresh data (includes boundary)
            // or select one if none selected
            if let currentSlug = selectedServiceArea?.slug,
               let currentProvider = selectedServiceArea?.provider,
               let updatedArea = areas.first(where: { $0.slug == currentSlug && $0.provider == currentProvider }) {
                // Re-select with boundary data to trigger heatmap computation
                selectedServiceArea = updatedArea
            } else if selectedServiceArea == nil {
                if let preferred = preferredArea,
                   let matchingArea = areas.first(where: { $0.slug == preferred.slug && $0.provider == preferred.provider }) {
                    await selectServiceArea(matchingArea)
                } else if let firstTesla = areas.first(where: { $0.provider == .tesla }) {
                    await selectServiceArea(firstTesla)
                } else if let firstArea = areas.first {
                    await selectServiceArea(firstArea)
                }
            }

            hasLoadedServiceAreas = true
            print("[MapViewModel] Loaded \(areas.count) service areas")
        } catch {
            print("[MapViewModel] Error loading service areas: \(error)")
            // Fall back to predefined areas if no cached data
            if serviceAreas.isEmpty {
                serviceAreas = [.austin, .bayArea, .phoenix, .losAngeles]
                if selectedServiceArea == nil {
                    // Use preferred area if it matches a predefined area
                    if let preferred = preferredArea {
                        if preferred.slug == "austin" {
                            await selectServiceArea(.austin)
                        } else if preferred.slug == "bay_area" || preferred.slug == "sf-bay-area" || preferred.slug == "bay-area" {
                            await selectServiceArea(.bayArea)
                        } else if preferred.slug == "phoenix" {
                            await selectServiceArea(.phoenix)
                        } else if preferred.slug == "los-angeles" {
                            await selectServiceArea(.losAngeles)
                        } else {
                            await selectServiceArea(.austin)
                        }
                    } else {
                        await selectServiceArea(.austin)
                    }
                }
            }
        }

        isLoadingServiceAreas = false
    }

    // MARK: - Load Wait Time Points
    func loadWaitTimePoints() async {
        guard let area = selectedServiceArea else { return }
        await loadWaitTimePoints(for: area)
    }

    private func startWaitTimeLoad(for area: ServiceArea) {
        waitTimeLoadTask?.cancel()
        waitTimeLoadTask = Task { [weak self] in
            await self?.loadWaitTimePoints(for: area)
        }
    }

    private func loadWaitTimePoints(for area: ServiceArea) async {
        guard !Task.isCancelled else { return }

        error = nil
        let areaSlug = WaitTimeServiceAreaMapping.slug(for: area)
        let providerKey = area.provider.rawValue
        let cacheKey = CacheKey.waitTimePoints(area: areaSlug, provider: providerKey)

        print("[MapViewModel] Loading wait time points for \(area.name)...")

        // Check cache first
        if let cached = cache.getWaitTimePoints(area: areaSlug, provider: providerKey) {
            // Convert WaitTimePoint to UnifiedWaitTime for compatibility
            let cachedPoints = cached.points.map { point in
                UnifiedWaitTime(
                    id: point.pointLabel,
                    collectedAt: point.collectedAt,
                    runId: nil,
                    serviceArea: areaSlug,
                    pointLabel: point.pointLabel,
                    lat: point.lat,
                    lng: point.lng,
                    etaMinutes: point.etaMinutes,
                    etaSeconds: point.etaSeconds,
                    source: point.source,
                    unavailableReason: point.unavailableReason,
                    maxWaitMinutes: point.maxWaitMinutes
                )
            }
            guard selectedServiceArea?.id == area.id else { return }
            waitTimePoints = cachedPoints
            print("[MapViewModel] Using cached wait time points: \(waitTimePoints.count)")

            // If cache is valid and we've loaded once, skip network fetch
            if cache.hasValidCache(cacheKey) && hasLoadedPoints {
                return
            }
        }

        // Show loading only if no cached data
        if waitTimePoints.isEmpty {
            isLoading = true
        }

        do {
            let response = try await api.fetchWaitTimePoints(area: areaSlug, provider: area.provider)
            guard !Task.isCancelled else { return }
            cache.setWaitTimePoints(response, area: areaSlug, provider: providerKey)

            // Convert WaitTimePoint to UnifiedWaitTime for compatibility
            let responsePoints = response.points.map { point in
                UnifiedWaitTime(
                    id: point.pointLabel,
                    collectedAt: point.collectedAt,
                    runId: nil,
                    serviceArea: areaSlug,
                    pointLabel: point.pointLabel,
                    lat: point.lat,
                    lng: point.lng,
                    etaMinutes: point.etaMinutes,
                    etaSeconds: point.etaSeconds,
                    source: point.source,
                    unavailableReason: point.unavailableReason,
                    maxWaitMinutes: point.maxWaitMinutes
                )
            }
            guard selectedServiceArea?.id == area.id else { return }
            waitTimePoints = responsePoints

            print("[MapViewModel] Loaded \(waitTimePoints.count) points via REST API")
            hasLoadedPoints = true
        } catch {
            guard !Task.isCancelled else { return }
            guard selectedServiceArea?.id == area.id else { return }
            print("[MapViewModel] Error loading wait time points: \(error)")
            self.error = error
        }

        guard selectedServiceArea?.id == area.id else { return }
        isLoading = false
    }

    // MARK: - Compute Heatmap
    func computeHeatmap() {
        guard !boundaryCoordinates.isEmpty, !waitTimePoints.isEmpty else {
            heatmapState.clear()
            return
        }

        // Use higher grid resolution for smoother appearance
        // 45x45 grid provides good balance between smoothness and performance
        heatmapState.computeGrid(
            points: waitTimePoints,
            boundary: boundaryCoordinates,
            gridSize: 45
        )
    }

    // MARK: - Actions

    /// Select a city by name - will prefer Tesla area for wait time data
    func selectCity(_ cityName: String) async {
        // Prefer Tesla area for the city (has wait time data)
        // Otherwise fall back to first available provider
        let areasInCity = serviceAreas.filter { $0.name == cityName }
        let waitTimeAreas = areasInCity.filter { supportsWaitTimes(for: $0) }
        if let teslaWaitTimes = waitTimeAreas.first(where: { $0.provider == .tesla }) {
            await selectServiceArea(teslaWaitTimes)
        } else if let firstWaitTime = waitTimeAreas.first {
            await selectServiceArea(firstWaitTime)
        } else if let teslaArea = areasInCity.first(where: { $0.provider == .tesla }) {
            await selectServiceArea(teslaArea)
        } else if let firstArea = areasInCity.first {
            await selectServiceArea(firstArea)
        }
    }

    func selectServiceArea(_ area: ServiceArea) async {
        selectedServiceArea = area
        hasLoadedPoints = false  // Reset for new area

        // Update camera position - compute from boundary if available
        let region = computeRegionForServiceArea(area)
        cameraPosition = .region(region)
        mapRegion = region

        // Update current zoom to match the new span
        currentZoom = log2(360 / region.span.latitudeDelta)

        // Reset legacy heatmap cache used by prior map implementation
        heatmapState.clear()

        // Only load wait time points for supported providers/areas
        if supportsWaitTimes(for: area) {
            startWaitTimeLoad(for: area)
        } else {
            waitTimeLoadTask?.cancel()
            waitTimePoints = []
            isLoading = false
        }

        guard waymoCameraMonitoringAvailable else {
            showWaymoCameraMonitoring = false
            stopWaymoCameraMonitoringRefresh()
            dismissWaymoCameraDetail()
            return
        }

        if showWaymoCameraMonitoring {
            startWaymoCameraMonitoringRefresh()
            await refreshWaymoCameraMonitoring(force: true)
        }
    }

    /// Computes a map region that perfectly centers and fits the service area boundary with padding
    private func computeRegionForServiceArea(_ area: ServiceArea) -> MKCoordinateRegion {
        let boundaryCoords = area.boundaryCoordinates

        // If we have boundary coordinates, compute bounding box
        if !boundaryCoords.isEmpty {
            var minLat = boundaryCoords[0].latitude
            var maxLat = boundaryCoords[0].latitude
            var minLng = boundaryCoords[0].longitude
            var maxLng = boundaryCoords[0].longitude

            for coord in boundaryCoords {
                minLat = min(minLat, coord.latitude)
                maxLat = max(maxLat, coord.latitude)
                minLng = min(minLng, coord.longitude)
                maxLng = max(maxLng, coord.longitude)
            }

            // Calculate center from bounding box
            let centerLat = (minLat + maxLat) / 2
            let centerLng = (minLng + maxLng) / 2
            let center = CLLocationCoordinate2D(latitude: centerLat, longitude: centerLng)

            // Calculate span with 40% padding for a zoomed-out view
            let latDelta = (maxLat - minLat) * 1.4
            let lngDelta = (maxLng - minLng) * 1.4
            let span = MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lngDelta)

            return MKCoordinateRegion(center: center, span: span)
        }

        // Fallback to stored center coordinates if no boundary
        if let coordinate = area.coordinate {
            let span = MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
            return MKCoordinateRegion(center: coordinate, span: span)
        }

        // Ultimate fallback to Austin
        return Self.defaultRegion
    }

    private var regionNamingBounds: (minLat: Double, maxLat: Double, minLng: Double, maxLng: Double)? {
        if !boundaryCoordinates.isEmpty {
            return bounds(for: boundaryCoordinates)
        }

        guard !waitTimePoints.isEmpty else { return nil }

        let coords = waitTimePoints.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
        return bounds(for: coords)
    }

    private func bounds(for coordinates: [CLLocationCoordinate2D]) -> (minLat: Double, maxLat: Double, minLng: Double, maxLng: Double)? {
        guard let first = coordinates.first else { return nil }

        var minLat = first.latitude
        var maxLat = first.latitude
        var minLng = first.longitude
        var maxLng = first.longitude

        for coord in coordinates.dropFirst() {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLng = min(minLng, coord.longitude)
            maxLng = max(maxLng, coord.longitude)
        }

        return (minLat, maxLat, minLng, maxLng)
    }

    private func directionalBucket(for value: Double, low: String, mid: String, high: String) -> String {
        if value < 0.35 { return low }
        if value > 0.65 { return high }
        return mid
    }

    private func combinedRegionLabel(vertical: String, horizontal: String) -> String {
        if vertical == "Central" && horizontal == "Central" { return "Central" }
        if vertical == "Central" { return horizontal }
        if horizontal == "Central" { return vertical }

        switch (vertical, horizontal) {
        case ("North", "West"): return "Northwest"
        case ("North", "East"): return "Northeast"
        case ("South", "West"): return "Southwest"
        case ("South", "East"): return "Southeast"
        default: return "\(vertical) \(horizontal)"
        }
    }

    private func formattedServiceAreaName(_ raw: String) -> String {
        let sanitized = raw
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if sanitized.isEmpty {
            return "Service Area"
        }

        return sanitized.capitalized
    }

    func selectPoint(_ point: UnifiedWaitTime?) {
        pointHistoryTask?.cancel()
        selectedPoint = point
        if point != nil {
            isPointDetailSheetPresented = true
            Task {
                await loadPointHistory()
            }
        } else {
            isPointDetailSheetPresented = false
            pointHistory = []
            pointHistoryError = nil
        }
    }

    func dismissPointDetail() {
        pointHistoryTask?.cancel()
        isPointDetailSheetPresented = false
        selectedPoint = nil
        pointHistory = []
        pointHistoryError = nil
    }

    func loadPointHistory() async {
        guard let point = selectedPoint, let area = selectedServiceArea else { return }

        isLoadingPointHistory = true
        pointHistoryError = nil
        pointHistoryTask?.cancel()

        let areaSlug = WaitTimeServiceAreaMapping.slug(for: area)
        let provider = area.provider
        let pointLabel = point.pointLabel
        pointHistoryTask = Task { [areaSlug, pointLabel, provider] in
            let result = await Task.detached(priority: .userInitiated) {
                try await Self.fetchPointHistory(
                    areaSlug: areaSlug,
                    pointLabel: pointLabel,
                    provider: provider
                )
            }.result

            guard !Task.isCancelled else { return }
            guard selectedPoint?.pointLabel == pointLabel else { return }

            switch result {
            case .success(let points):
                pointHistory = points
                print("[MapViewModel] Loaded \(points.count) history points for \(pointLabel)")
            case .failure(let error):
                print("[MapViewModel] Error loading point history: \(error)")
                pointHistoryError = error
            }

            isLoadingPointHistory = false
        }
    }

    private static func fetchPointHistory(
        areaSlug: String,
        pointLabel: String,
        provider: VehicleProvider
    ) async throws -> [PointWaitTimeHistoryPoint] {
        print("[MapViewModel] Fetching point history for \(pointLabel) via REST API...")

        // Use the REST API endpoint with points granularity
        let response = try await APIClient.shared.fetchPointWaitTimeHistory(
            area: areaSlug,
            pointLabel: pointLabel,
            hours: 24,
            granularity: "points",
            provider: provider
        )

        print("[MapViewModel] Loaded \(response.data.count) point history entries via REST API")

        return response.data
    }

    func updateZoom(_ zoom: Double) {
        let clampedZoom = max(0, zoom)

        // Update if zoom changed enough to affect marker appearance
        // Lower threshold (0.1) for responsive marker scaling
        guard abs(clampedZoom - currentZoom) >= 0.1 else { return }

        currentZoom = clampedZoom
        heatmapState.currentZoom = clampedZoom
    }

    func toggleHeatmap() {
        showHeatmap.toggle()
        if !showHeatmap {
            pointHistoryTask?.cancel()
            selectedPoint = nil
            isPointDetailSheetPresented = false
            pointHistory = []
            pointHistoryError = nil
        }
    }

    func toggleWaymoCameraMonitoring() {
        guard waymoCameraMonitoringAvailable else { return }
        showWaymoCameraMonitoring.toggle()
        if showWaymoCameraMonitoring {
            pointHistoryTask?.cancel()
            selectedPoint = nil
            isPointDetailSheetPresented = false
            pointHistory = []
            pointHistoryError = nil
            startWaymoCameraMonitoringRefresh()
            Task {
                await refreshWaymoCameraMonitoring(force: true)
            }
        } else {
            stopWaymoCameraMonitoringRefresh()
            dismissWaymoCameraDetail()
        }
    }

    func selectWaymoCamera(_ camera: WaymoCamera) {
        pointHistoryTask?.cancel()
        isPointDetailSheetPresented = false
        selectedPoint = nil

        selectedWaymoCamera = camera
        selectedWaymoCameraDetections = []
        selectedWaymoCameraDetectionsHasMore = false
        selectedWaymoCameraCursor = nil
        selectedWaymoCameraImageLastModified = nil
        waymoCameraMonitoringError = nil
        isWaymoCameraSheetPresented = true

        Task {
            await refreshSelectedWaymoCameraDetections(reset: true)
            await refreshSelectedWaymoCameraImageTime()
        }
        startSelectedWaymoCameraRefresh(cameraId: camera.id)
    }

    func dismissWaymoCameraDetail() {
        selectedWaymoCameraRefreshTask?.cancel()
        selectedWaymoCameraRefreshTask = nil
        isWaymoCameraSheetPresented = false
        selectedWaymoCamera = nil
        selectedWaymoCameraDetections = []
        selectedWaymoCameraDetectionsHasMore = false
        selectedWaymoCameraCursor = nil
        selectedWaymoCameraImageLastModified = nil
        isLoadingWaymoCameraDetections = false
    }

    func loadMoreWaymoCameraDetections() async {
        guard selectedWaymoCameraDetectionsHasMore, !isLoadingWaymoCameraDetections else { return }
        await refreshSelectedWaymoCameraDetections(reset: false)
    }

    private func startWaymoCameraMonitoringRefresh() {
        stopWaymoCameraMonitoringRefresh()
        waymoCameraRefreshTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                guard !Task.isCancelled else { return }
                guard self.showWaymoCameraMonitoring, self.waymoCameraMonitoringAvailable else { return }
                if self.isWaymoCameraSheetPresented {
                    continue
                }
                await self.refreshWaymoCameraMonitoring(force: false)
            }
        }
    }

    private func stopWaymoCameraMonitoringRefresh() {
        waymoCameraRefreshTask?.cancel()
        waymoCameraRefreshTask = nil
    }

    private func refreshWaymoCameraMonitoring(force: Bool) async {
        guard showWaymoCameraMonitoring, waymoCameraMonitoringAvailable else { return }
        guard !isRefreshingWaymoCameraMonitoring else { return }
        isRefreshingWaymoCameraMonitoring = true
        if force || (waymoCameras.isEmpty && waymoDetections.isEmpty) {
            isLoadingWaymoCameraMonitoring = true
        }
        defer {
            isRefreshingWaymoCameraMonitoring = false
            isLoadingWaymoCameraMonitoring = false
        }

        do {
            async let detectionsResponse = api.fetchWaymoDetections(range: "24h")
            async let camerasResponse = api.fetchWaymoCameras()
            let (detections, cameras) = try await (detectionsResponse, camerasResponse)
            guard showWaymoCameraMonitoring, waymoCameraMonitoringAvailable else { return }

            waymoDetections = detections.data
            waymoCameras = cameras.cameras
            waymoCameraMonitoringError = nil

            if let selectedId = selectedWaymoCamera?.id,
               let refreshedSelection = cameras.cameras.first(where: { $0.id == selectedId }) {
                if refreshedSelection != selectedWaymoCamera {
                    selectedWaymoCamera = refreshedSelection
                }
            }
        } catch {
            waymoCameraMonitoringError = error
        }
    }

    private func startSelectedWaymoCameraRefresh(cameraId: String) {
        selectedWaymoCameraRefreshTask?.cancel()
        selectedWaymoCameraRefreshTask = Task { [weak self] in
            guard let self else { return }
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                guard !Task.isCancelled else { return }
                guard self.isWaymoCameraSheetPresented,
                      self.selectedWaymoCamera?.id == cameraId else { return }

                await self.refreshSelectedWaymoCameraImageTime()
                tick += 1
                // Refresh detections every ~3 minutes to reduce list churn.
                if tick % 4 == 0 {
                    await self.refreshSelectedWaymoCameraDetections(reset: true)
                }
            }
        }
    }

    private func refreshSelectedWaymoCameraDetections(reset: Bool) async {
        guard let selectedCamera = selectedWaymoCamera else { return }
        guard !isLoadingWaymoCameraDetections else { return }

        if !reset {
            guard selectedWaymoCameraDetectionsHasMore else { return }
            guard selectedWaymoCameraCursor?.isEmpty == false else { return }
        }

        isLoadingWaymoCameraDetections = true
        defer { isLoadingWaymoCameraDetections = false }

        do {
            let response = try await api.fetchCameraDetections(
                cameraId: selectedCamera.id,
                limit: 50,
                cursor: reset ? nil : selectedWaymoCameraCursor
            )
            guard selectedWaymoCamera?.id == selectedCamera.id else { return }

            if reset {
                let shouldReplace = selectedWaymoCameraDetections.count != response.detections.count
                    || selectedWaymoCameraDetections.first?.id != response.detections.first?.id
                    || selectedWaymoCameraDetections.last?.id != response.detections.last?.id
                if shouldReplace {
                    selectedWaymoCameraDetections = response.detections
                }
            } else {
                selectedWaymoCameraDetections.append(contentsOf: response.detections)
            }
            selectedWaymoCameraDetectionsHasMore = response.hasMore
            selectedWaymoCameraCursor = response.nextCursor
            waymoCameraMonitoringError = nil
        } catch {
            waymoCameraMonitoringError = error
        }
    }

    private func refreshSelectedWaymoCameraImageTime() async {
        guard let cameraId = selectedWaymoCamera?.id else { return }
        do {
            let response = try await api.fetchCameraImageTime(cameraId: cameraId)
            guard selectedWaymoCamera?.id == cameraId else { return }
            selectedWaymoCameraImageLastModified = HTTPDateParser.parse(response.lastModified)
        } catch {
            waymoCameraMonitoringError = error
        }
    }

    func toggleProvider(_ provider: VehicleProvider) {
        if enabledProviders.contains(provider) {
            enabledProviders.remove(provider)
        } else {
            enabledProviders.insert(provider)
        }
    }

    func toggleUserLocation() {
        if isShowingUserLocation {
            isShowingUserLocation = false
        } else {
            locationManager.requestLocationPermission { [weak self] granted in
                guard let self = self else { return }
                Task { @MainActor in
                    if granted {
                        self.isShowingUserLocation = true
                        self.locationManager.startUpdatingLocation { [weak self] location in
                            Task { @MainActor in
                                self?.userLocation = location
                            }
                        }
                    }
                }
            }
        }
    }

    func centerOnUserLocation() {
        guard let location = userLocation else { return }
        let region = MKCoordinateRegion(
            center: location,
            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        )
        cameraPosition = .region(region)
        mapRegion = region
    }

    // MARK: - Refresh
    func refresh() async {
        // Invalidate cache to force fresh data
        if let area = selectedServiceArea {
            let areaSlug = WaitTimeServiceAreaMapping.slug(for: area)
            cache.invalidate(CacheKey.waitTimePoints(area: areaSlug, provider: area.provider.rawValue))
        }
        hasLoadedPoints = false
        if let area = selectedServiceArea {
            startWaitTimeLoad(for: area)
        }
        if showWaymoCameraMonitoring && waymoCameraMonitoringAvailable {
            await refreshWaymoCameraMonitoring(force: true)
            await refreshSelectedWaymoCameraDetections(reset: true)
            await refreshSelectedWaymoCameraImageTime()
        }
    }

}
