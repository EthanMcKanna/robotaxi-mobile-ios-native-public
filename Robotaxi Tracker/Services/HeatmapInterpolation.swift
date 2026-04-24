//
//  HeatmapInterpolation.swift
//  Robotaxi Tracker
//
//  Interpolation utilities for creating heatmap surfaces from sparse data points
//  Uses Inverse Distance Weighting (IDW) algorithm
//

import Foundation
import CoreLocation

// MARK: - Normalized Point
struct HeatmapNormalizedPoint: Sendable {
    let lat: Double
    let lng: Double
    let latRad: Double
    let lngRad: Double
    let value: Double? // nil = unavailable
    let status: WaitTimeStatus
}

// MARK: - Grid Cell Data
struct HeatmapGridCellData: Sendable {
    let minLat: Double
    let maxLat: Double
    let minLng: Double
    let maxLng: Double
    let value: Double?
    let status: WaitTimeStatus
}

// MARK: - Heatmap Interpolation
/// Pure utility enum for heatmap calculations - safe to call from any actor context
enum HeatmapInterpolation: Sendable {

    // MARK: - Distance Approximation
    /// Calculate squared distance between two lat/lng points in kilometers
    nonisolated static func distanceSquaredKm(
        targetLatRad: Double,
        targetLngRad: Double,
        point: HeatmapNormalizedPoint
    ) -> Double {
        // Equirectangular approximation, accurate for small distances (service areas)
        // earthRadiusKmSquared = 6371 * 6371 = 40589641
        let x = (targetLngRad - point.lngRad) * cos((targetLatRad + point.latRad) * 0.5)
        let y = targetLatRad - point.latRad
        return 40589641.0 * (x * x + y * y)
    }

    // MARK: - Point in Polygon
    /// Ray casting algorithm for point-in-polygon test
    /// Polygon coordinates should be in [lng, lat] format (GeoJSON order)
    nonisolated static func pointInPolygon(lat: Double, lng: Double, polygon: [[Double]]) -> Bool {
        var inside = false
        let n = polygon.count

        var j = n - 1
        for i in 0..<n {
            let xi = polygon[i][0] // lng
            let yi = polygon[i][1] // lat
            let xj = polygon[j][0] // lng
            let yj = polygon[j][1] // lat

            let intersect = ((yi > lat) != (yj > lat)) &&
                (lng < (xj - xi) * (lat - yi) / (yj - yi) + xi)

            if intersect { inside = !inside }
            j = i
        }

        return inside
    }

    /// Point in polygon using CLLocationCoordinate2D
    nonisolated static func pointInPolygon(lat: Double, lng: Double, polygon: [CLLocationCoordinate2D]) -> Bool {
        let polygonArray = polygon.map { [$0.longitude, $0.latitude] }
        return pointInPolygon(lat: lat, lng: lng, polygon: polygonArray)
    }

    // MARK: - Bounding Box
    struct BoundingBox {
        let minLat: Double
        let maxLat: Double
        let minLng: Double
        let maxLng: Double
    }

    nonisolated static func getBounds(polygon: [[Double]]) -> BoundingBox {
        var minLng = Double.infinity
        var maxLng = -Double.infinity
        var minLat = Double.infinity
        var maxLat = -Double.infinity

        for coord in polygon {
            let lng = coord[0]
            let lat = coord[1]
            minLng = min(minLng, lng)
            maxLng = max(maxLng, lng)
            minLat = min(minLat, lat)
            maxLat = max(maxLat, lat)
        }

        return BoundingBox(minLat: minLat, maxLat: maxLat, minLng: minLng, maxLng: maxLng)
    }

    nonisolated static func getBounds(polygon: [CLLocationCoordinate2D]) -> BoundingBox {
        let polygonArray = polygon.map { [$0.longitude, $0.latitude] }
        return getBounds(polygon: polygonArray)
    }

    // MARK: - ETA to Normalized Value
    struct NormalizedValue {
        let value: Double?
        let status: WaitTimeStatus
    }

    /// Convert eta_minutes to a normalized status value for color interpolation
    static func etaToNormalizedValue(etaMinutes: Double?, source: String?) -> NormalizedValue {
        // Check if unavailable
        if etaMinutes == nil || source == "tripx_unavailable" || source == "error" {
            return NormalizedValue(value: nil, status: .highDemand)
        }

        guard let eta = etaMinutes else {
            return NormalizedValue(value: nil, status: .highDemand)
        }

        // Short wait (< 10 min) = available
        if eta < 10 {
            return NormalizedValue(value: eta / 10, status: .available)
        }

        // Long wait (>= 10 min) = busy
        // Normalize to 1-2 range, capped at 30 min
        let normalized = 1 + min((eta - 10) / 20, 1)
        return NormalizedValue(value: normalized, status: .busy)
    }

    // MARK: - IDW Interpolation
    /// Inverse Distance Weighting interpolation
    nonisolated static func idwInterpolate(
        targetLat: Double,
        targetLng: Double,
        points: [HeatmapNormalizedPoint],
        power: Double = 2,
        maxDistance: Double = 50 // km
    ) -> NormalizedValue {
        // If no points, return unavailable
        if points.isEmpty {
            return NormalizedValue(value: nil, status: .highDemand)
        }

        // Calculate distances and weights
        var nearestDistanceSquared = Double.infinity
        var nearestPoint: HeatmapNormalizedPoint?
        var availableWeight: Double = 0
        var busyWeight: Double = 0
        var unavailableWeight: Double = 0
        var availableValueSum: Double = 0
        var busyValueSum: Double = 0
        let maxDistanceSquared = maxDistance * maxDistance
        let targetLatRad = targetLat * (.pi / 180)
        let targetLngRad = targetLng * (.pi / 180)

        for point in points {
            let distanceSquared = distanceSquaredKm(
                targetLatRad: targetLatRad,
                targetLngRad: targetLngRad,
                point: point
            )

            // Skip points too far away
            if distanceSquared > maxDistanceSquared { continue }

            // Track nearest point
            if distanceSquared < nearestDistanceSquared {
                nearestDistanceSquared = distanceSquared
                nearestPoint = point
            }

            // If very close to a point (< 100m), return that point's value
            if distanceSquared < 0.01 {
                return NormalizedValue(value: point.value, status: point.status)
            }

            let weight: Double
            if power == 2 {
                weight = 1 / distanceSquared
            } else {
                let distance = sqrt(distanceSquared)
                weight = 1 / pow(distance, power)
            }

            switch point.status {
            case .highDemand:
                unavailableWeight += weight
            case .busy:
                busyWeight += weight
                if let value = point.value {
                    busyValueSum += value * weight
                }
            case .available:
                availableWeight += weight
                if let value = point.value {
                    availableValueSum += value * weight
                }
            }
        }

        // If no nearby points at all, check nearest
        let totalWeight = availableWeight + busyWeight + unavailableWeight
        if totalWeight == 0 {
            if let nearest = nearestPoint {
                return NormalizedValue(value: nearest.value, status: nearest.status)
            }
            return NormalizedValue(value: nil, status: .highDemand)
        }

        // Determine dominant status
        let statusWeights: [(WaitTimeStatus, Double)] = [
            (.highDemand, unavailableWeight),
            (.busy, busyWeight),
            (.available, availableWeight)
        ].sorted { $0.1 > $1.1 }

        var status = statusWeights[0].0

        // If tied, use nearest point's status
        if statusWeights.count > 1 && statusWeights[0].1 == statusWeights[1].1 {
            if let nearest = nearestPoint {
                status = nearest.status
            }
        }

        switch status {
        case .highDemand:
            return NormalizedValue(value: nil, status: status)
        case .busy:
            let value = busyWeight > 0 ? busyValueSum / busyWeight : nil
            return NormalizedValue(value: value, status: status)
        case .available:
            let value = availableWeight > 0 ? availableValueSum / availableWeight : nil
            return NormalizedValue(value: value, status: status)
        }
    }

    // MARK: - Generate Interpolated Grid
    /// Generate a grid of interpolated values within a polygon boundary
    nonisolated static func interpolateGrid(
        points: [HeatmapNormalizedPoint],
        boundary: [CLLocationCoordinate2D],
        gridSize: Int = 40, // Lower resolution for mobile performance
        power: Double = 2
    ) -> [HeatmapGridCellData] {
        let polygonArray = boundary.map { [$0.longitude, $0.latitude] }
        let bounds = getBounds(polygon: polygonArray)

        let latStep = (bounds.maxLat - bounds.minLat) / Double(gridSize)
        let lngStep = (bounds.maxLng - bounds.minLng) / Double(gridSize)

        var cells: [HeatmapGridCellData] = []
        cells.reserveCapacity(gridSize * gridSize)

        for i in 0..<gridSize {
            for j in 0..<gridSize {
                let cellMinLng = bounds.minLng + Double(j) * lngStep
                let cellMaxLng = cellMinLng + lngStep
                let cellMinLat = bounds.minLat + Double(i) * latStep
                let cellMaxLat = cellMinLat + latStep

                // Check if cell center is inside polygon
                let centerLng = (cellMinLng + cellMaxLng) / 2
                let centerLat = (cellMinLat + cellMaxLat) / 2

                if !pointInPolygon(lat: centerLat, lng: centerLng, polygon: polygonArray) {
                    continue // Skip cells outside the service area
                }

                // Interpolate value at cell center
                let result = idwInterpolate(
                    targetLat: centerLat,
                    targetLng: centerLng,
                    points: points,
                    power: power
                )

                let cell = HeatmapGridCellData(
                    minLat: cellMinLat,
                    maxLat: cellMaxLat,
                    minLng: cellMinLng,
                    maxLng: cellMaxLng,
                    value: result.value,
                    status: result.status
                )

                cells.append(cell)
            }
        }

        return cells
    }

    // MARK: - Process Points
    /// Convert wait time points to heatmap data points
    static func processPoints(_ points: [UnifiedWaitTime]) -> [HeatmapNormalizedPoint] {
        points.map { point in
            normalizedPoint(
                lat: point.lat,
                lng: point.lng,
                value: point.etaMinutes,
                source: point.source
            )
        }
    }

    static func processWaitTimePoints(_ points: [WaitTimePoint]) -> [HeatmapNormalizedPoint] {
        points.map { point in
            normalizedPoint(
                lat: point.lat,
                lng: point.lng,
                value: point.etaMinutes,
                source: point.source
            )
        }
    }

    private static func normalizedPoint(
        lat: Double,
        lng: Double,
        value: Double?,
        source: String?
    ) -> HeatmapNormalizedPoint {
        let normalized = etaToNormalizedValue(etaMinutes: value, source: source)
        let latRad = lat * (.pi / 180)
        let lngRad = lng * (.pi / 180)
        return HeatmapNormalizedPoint(
            lat: lat,
            lng: lng,
            latRad: latRad,
            lngRad: lngRad,
            value: normalized.value,
            status: normalized.status
        )
    }
}
