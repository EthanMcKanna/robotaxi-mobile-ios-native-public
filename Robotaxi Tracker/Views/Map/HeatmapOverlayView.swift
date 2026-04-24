//
//  HeatmapOverlayView.swift
//  Robotaxi Tracker
//
//  A smooth heatmap overlay for MapKit with optimized rendering.
//  Uses high-resolution grid cells with color blending for natural gradients.
//

import SwiftUI
import MapKit

// MARK: - Heatmap Grid Cell

/// Represents a single cell in the heatmap grid
struct HeatmapGridCell: Identifiable {
    let id: UUID
    let minLat: Double
    let maxLat: Double
    let minLng: Double
    let maxLng: Double
    let value: Double?
    let status: WaitTimeStatus
    let color: Color
    let coordinates: [CLLocationCoordinate2D]

    init(data: HeatmapGridCellData) {
        self.init(
            minLat: data.minLat,
            maxLat: data.maxLat,
            minLng: data.minLng,
            maxLng: data.maxLng,
            value: data.value,
            status: data.status,
            color: Self.colorForStatus(data.status, value: data.value)
        )
    }

    init(
        minLat: Double,
        maxLat: Double,
        minLng: Double,
        maxLng: Double,
        value: Double?,
        status: WaitTimeStatus,
        color: Color? = nil
    ) {
        self.id = UUID()
        self.minLat = minLat
        self.maxLat = maxLat
        self.minLng = minLng
        self.maxLng = maxLng
        self.value = value
        self.status = status
        self.color = color ?? Self.colorForStatus(status, value: value)
        self.coordinates = [
            CLLocationCoordinate2D(latitude: minLat, longitude: minLng),
            CLLocationCoordinate2D(latitude: minLat, longitude: maxLng),
            CLLocationCoordinate2D(latitude: maxLat, longitude: maxLng),
            CLLocationCoordinate2D(latitude: maxLat, longitude: minLng),
            CLLocationCoordinate2D(latitude: minLat, longitude: minLng)
        ]
    }

    // Smooth, modern color palette with gradient interpolation
    private static func colorForStatus(_ status: WaitTimeStatus, value: Double?) -> Color {
        switch status {
        case .highDemand:
            return Color(red: 0.88, green: 0.30, blue: 0.30) // Soft coral red
        case .busy:
            // Gradient from amber to orange based on value
            if let v = value {
                let t = min(1, max(0, (v - 1.0))) // 1.0 to 2.0 range normalized
                return Color(
                    red: 0.95 + t * 0.03,
                    green: 0.68 - t * 0.25,
                    blue: 0.22 - t * 0.05
                )
            }
            return Color(red: 0.95, green: 0.68, blue: 0.22) // Warm amber
        case .available:
            // Gradient from emerald to lime based on value
            if let v = value {
                let t = min(1, max(0, v)) // 0.0 to 1.0 range
                return Color(
                    red: 0.18 + t * 0.20,
                    green: 0.78 - t * 0.06,
                    blue: 0.48 - t * 0.16
                )
            }
            return Color(red: 0.18, green: 0.78, blue: 0.48) // Emerald
        }
    }
}

// MARK: - Heatmap Layer Content

/// MapContent that renders the heatmap as overlapping polygons with smooth colors
struct HeatmapLayerContent: MapContent {
    let cells: [HeatmapGridCell]
    let opacity: Double

    // Filter out degenerate cells
    private var validCells: [HeatmapGridCell] {
        cells.filter { cell in
            let latDelta = abs(cell.maxLat - cell.minLat)
            let lngDelta = abs(cell.maxLng - cell.minLng)
            return latDelta > 0.00005 && lngDelta > 0.00005
        }
    }

    var body: some MapContent {
        ForEach(validCells) { cell in
            MapPolygon(coordinates: cell.coordinates)
                .foregroundStyle(cell.color.opacity(opacity))
        }
    }
}

// MARK: - Service Area Boundary Content

/// Renders service area boundary outline or fill
struct ServiceAreaBoundaryContent: MapContent {
    let coordinates: [CLLocationCoordinate2D]
    let strokeColor: Color
    let lineWidth: CGFloat
    var fillColor: Color? = nil

    var body: some MapContent {
        if let fillColor = fillColor {
            MapPolygon(coordinates: coordinates)
                .foregroundStyle(fillColor)
                .stroke(strokeColor, lineWidth: lineWidth)
        } else {
            MapPolyline(coordinates: coordinates)
                .stroke(strokeColor, lineWidth: lineWidth)
        }
    }
}

// MARK: - Heatmap State

/// Observable state manager for heatmap rendering
@MainActor
@Observable
final class HeatmapState {
    // MARK: - Public State

    /// Grid cells for polygon rendering
    var cells: [HeatmapGridCell] = []

    /// Whether currently computing
    var isComputing = false

    /// Timestamp of last computation
    var lastComputedAt: Date?

    /// Current map zoom level
    var currentZoom: Double = 9

    // MARK: - Configuration

    /// Base opacity (before zoom adjustments)
    var baseOpacity: Double = 0.62

    /// Grid resolution (higher = smoother but more polygons)
    private let defaultGridSize = 50

    // MARK: - Private

    private var computeTask: Task<Void, Never>?
    private var lastBoundary: [CLLocationCoordinate2D]?
    private var lastPointsHash: Int?

    // MARK: - Computed Properties

    /// Animated opacity based on zoom level
    var opacity: Double {
        calculateOpacity(for: currentZoom)
    }

    /// Whether heatmap should be visible
    var shouldShowHeatmap: Bool {
        opacity > 0.02
    }

    // MARK: - Public API

    /// Compute heatmap from unified wait time points
    func computeGrid(
        points: [UnifiedWaitTime],
        boundary: [CLLocationCoordinate2D],
        gridSize: Int = 50
    ) {
        guard !boundary.isEmpty, !points.isEmpty else {
            clear()
            return
        }

        // Check if data changed
        let newHash = computePointsHash(points)
        if newHash == lastPointsHash && coordinatesEqual(boundary, lastBoundary) && !cells.isEmpty {
            return
        }

        isComputing = true
        computeTask?.cancel()

        let dataPoints = HeatmapInterpolation.processPoints(points)
        let boundarySnapshot = boundary
        let size = min(gridSize, defaultGridSize)

        lastBoundary = boundary
        lastPointsHash = newHash

        computeTask = Task { [weak self] in
            let cellData = await Task.detached(priority: .userInitiated) {
                HeatmapInterpolation.interpolateGrid(
                    points: dataPoints,
                    boundary: boundarySnapshot,
                    gridSize: size
                )
            }.value

            guard let self = self else { return }
            guard !Task.isCancelled else { return }

            await MainActor.run {
                self.cells = cellData.map { HeatmapGridCell(data: $0) }
                self.isComputing = false
                self.lastComputedAt = Date()
            }
        }
    }

    /// Compute heatmap from WaitTimePoint array
    func computeGrid(
        points: [WaitTimePoint],
        boundary: [CLLocationCoordinate2D],
        gridSize: Int = 50
    ) {
        guard !boundary.isEmpty, !points.isEmpty else {
            clear()
            return
        }

        isComputing = true
        computeTask?.cancel()

        let dataPoints = HeatmapInterpolation.processWaitTimePoints(points)
        let boundarySnapshot = boundary
        let size = min(gridSize, defaultGridSize)

        lastBoundary = boundary

        computeTask = Task { [weak self] in
            let cellData = await Task.detached(priority: .userInitiated) {
                HeatmapInterpolation.interpolateGrid(
                    points: dataPoints,
                    boundary: boundarySnapshot,
                    gridSize: size
                )
            }.value

            guard let self = self else { return }
            guard !Task.isCancelled else { return }

            await MainActor.run {
                self.cells = cellData.map { HeatmapGridCell(data: $0) }
                self.isComputing = false
                self.lastComputedAt = Date()
            }
        }
    }

    /// Clear all data
    func clear() {
        computeTask?.cancel()
        computeTask = nil
        cells = []
        lastComputedAt = nil
        lastBoundary = nil
        lastPointsHash = nil
        isComputing = false
    }

    // MARK: - Opacity Calculation

    /// Calculate opacity with smooth easing
    func calculateOpacity(for zoom: Double) -> Double {
        // Fully visible at zoom <= 10, fade from 10 to 12.5
        let fadeStart: Double = 10.0
        let fadeEnd: Double = 12.5

        if zoom <= fadeStart {
            return baseOpacity
        }
        if zoom >= fadeEnd {
            return 0
        }

        // Cubic ease-out for smooth fade
        let progress = (zoom - fadeStart) / (fadeEnd - fadeStart)
        let eased = 1 - pow(1 - progress, 3)
        return baseOpacity * (1 - eased)
    }

    func opacity(for zoom: Double) -> Double {
        calculateOpacity(for: zoom)
    }

    func shouldShowHeatmap(for zoom: Double) -> Bool {
        calculateOpacity(for: zoom) > 0.02
    }

    // MARK: - Private Helpers

    private func computePointsHash(_ points: [UnifiedWaitTime]) -> Int {
        var hasher = Hasher()
        for point in points.prefix(50) {
            hasher.combine(point.pointLabel)
            hasher.combine(point.etaMinutes)
        }
        hasher.combine(points.count)
        return hasher.finalize()
    }

    private func coordinatesEqual(_ coords1: [CLLocationCoordinate2D], _ coords2: [CLLocationCoordinate2D]?) -> Bool {
        guard let coords2 = coords2 else { return false }
        guard coords1.count == coords2.count else { return false }
        for (c1, c2) in zip(coords1, coords2) {
            if c1.latitude != c2.latitude || c1.longitude != c2.longitude {
                return false
            }
        }
        return true
    }
}

// MARK: - Preview Helpers

#if DEBUG
extension HeatmapGridCell {
    static var preview: HeatmapGridCell {
        HeatmapGridCell(
            minLat: 30.25,
            maxLat: 30.26,
            minLng: -97.75,
            maxLng: -97.74,
            value: 0.5,
            status: .available,
            color: Theme.Colors.available
        )
    }

    static var previewCells: [HeatmapGridCell] {
        [
            HeatmapGridCell(
                minLat: 30.25,
                maxLat: 30.26,
                minLng: -97.75,
                maxLng: -97.74,
                value: 0.3,
                status: .available,
                color: Color(hex: "22c55e")
            ),
            HeatmapGridCell(
                minLat: 30.26,
                maxLat: 30.27,
                minLng: -97.75,
                maxLng: -97.74,
                value: 0.7,
                status: .available,
                color: Color(hex: "84cc16")
            ),
            HeatmapGridCell(
                minLat: 30.25,
                maxLat: 30.26,
                minLng: -97.74,
                maxLng: -97.73,
                value: 1.2,
                status: .busy,
                color: Color(hex: "eab308")
            ),
            HeatmapGridCell(
                minLat: 30.26,
                maxLat: 30.27,
                minLng: -97.74,
                maxLng: -97.73,
                value: nil,
                status: .highDemand,
                color: Color(hex: "ef4444")
            )
        ]
    }
}
#endif
