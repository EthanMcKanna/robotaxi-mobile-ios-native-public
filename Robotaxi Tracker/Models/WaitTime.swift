//
//  WaitTime.swift
//  Robotaxi Tracker
//

import Foundation
import SwiftUI
import CoreLocation

// MARK: - Wait Time Status
enum WaitTimeStatus: Sendable {
    case available      // ETA < 10 min or availability >= 40%
    case busy           // 10-40% availability
    case highDemand     // Unavailable or > 40% high demand

    var color: Color {
        switch self {
        case .available: return Theme.Colors.available
        case .busy: return Theme.Colors.busy
        case .highDemand: return Theme.Colors.highDemand
        }
    }

    var label: String {
        switch self {
        case .available: return "Available"
        case .busy: return "Busy"
        case .highDemand: return "High Demand"
        }
    }
}

// MARK: - Unified Wait Time (from Convex data)
struct UnifiedWaitTime: Codable, Identifiable {
    let id: String
    let collectedAt: Date
    let runId: String?
    let serviceArea: String
    let pointLabel: String
    let lat: Double
    let lng: Double
    let etaMinutes: Double?
    let etaSeconds: Double?
    let source: String?
    let unavailableReason: String?
    let maxWaitMinutes: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case collectedAt = "collected_at"
        case runId = "run_id"
        case serviceArea = "service_area"
        case pointLabel = "point_label"
        case lat, lng
        case etaMinutes = "eta_minutes"
        case etaSeconds = "eta_seconds"
        case source
        case unavailableReason = "unavailable_reason"
        case maxWaitMinutes = "max_wait_minutes"
    }

    // Explicit memberwise initializer for programmatic creation
    init(
        id: String,
        collectedAt: Date,
        runId: String?,
        serviceArea: String,
        pointLabel: String,
        lat: Double,
        lng: Double,
        etaMinutes: Double?,
        etaSeconds: Double?,
        source: String?,
        unavailableReason: String?,
        maxWaitMinutes: Double?
    ) {
        self.id = id
        self.collectedAt = collectedAt
        self.runId = runId
        self.serviceArea = serviceArea
        self.pointLabel = pointLabel
        self.lat = lat
        self.lng = lng
        self.etaMinutes = etaMinutes
        self.etaSeconds = etaSeconds
        self.source = source
        self.unavailableReason = unavailableReason
        self.maxWaitMinutes = maxWaitMinutes
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    var status: WaitTimeStatus {
        guard let eta = etaMinutes else { return .highDemand }
        if eta < 10 { return .available }
        if eta < 30 { return .busy }
        return .highDemand
    }

    var isAvailable: Bool {
        // Match website logic: eta_minutes !== null && source !== 'tripx_unavailable' && source !== 'error'
        guard let eta = etaMinutes, eta >= 0 else { return false }
        guard let src = source else { return true }
        return src != "tripx_unavailable" && src != "error"
    }

    var formattedEta: String {
        guard let eta = etaMinutes else {
            return unavailableReason ?? "Unavailable"
        }
        if eta < 1 {
            return "< 1 min"
        }
        return String(format: "%.0f min", eta)
    }

    var availabilityPercentage: Double {
        // Simple heuristic based on ETA
        guard let eta = etaMinutes else { return 0 }
        if eta < 5 { return 100 }
        if eta < 10 { return 75 }
        if eta < 15 { return 50 }
        if eta < 20 { return 25 }
        return 10
    }
}

// MARK: - Service Area Wait Time
struct ServiceAreaWaitTime: Codable, Identifiable {
    var id: String { serviceArea }
    let serviceArea: String
    let avgEtaMinutes: Double?
    let minEtaMinutes: Double?
    let maxEtaMinutes: Double?
    let availablePointCount: Int
    let unavailablePointCount: Int
    let totalPoints: Int
    let collectedAt: Date

    enum CodingKeys: String, CodingKey {
        case serviceArea
        case avgEtaMinutes
        case minEtaMinutes
        case maxEtaMinutes
        case availablePointCount
        case unavailablePointCount
        case totalPoints
        case collectedAt
    }

    enum LegacyCodingKeys: String, CodingKey {
        case serviceArea = "service_area"
        case avgEtaMinutes = "avg_eta_minutes"
        case minEtaMinutes = "min_eta_minutes"
        case maxEtaMinutes = "max_eta_minutes"
        case availablePointCount = "available_point_count"
        case unavailablePointCount = "unavailable_point_count"
        case totalPoints = "total_points"
        case collectedAt = "collected_at"
    }

    // Explicit memberwise initializer for programmatic creation
    init(
        serviceArea: String,
        avgEtaMinutes: Double?,
        minEtaMinutes: Double?,
        maxEtaMinutes: Double?,
        availablePointCount: Int,
        unavailablePointCount: Int,
        totalPoints: Int,
        collectedAt: Date
    ) {
        self.serviceArea = serviceArea
        self.avgEtaMinutes = avgEtaMinutes
        self.minEtaMinutes = minEtaMinutes
        self.maxEtaMinutes = maxEtaMinutes
        self.availablePointCount = availablePointCount
        self.unavailablePointCount = unavailablePointCount
        self.totalPoints = totalPoints
        self.collectedAt = collectedAt
    }

    init(from decoder: Decoder) throws {
        let container = try? decoder.container(keyedBy: CodingKeys.self)
        let legacy = try? decoder.container(keyedBy: LegacyCodingKeys.self)

        let codingKeyFallback = decoder.codingPath.last?.stringValue

        serviceArea =
            (try? container?.decodeIfPresent(String.self, forKey: .serviceArea)) ??
            (try? legacy?.decodeIfPresent(String.self, forKey: .serviceArea)) ??
            codingKeyFallback ??
            "unknown"

        avgEtaMinutes =
            (try? container?.decodeIfPresent(Double.self, forKey: .avgEtaMinutes)) ??
            (try? legacy?.decodeIfPresent(Double.self, forKey: .avgEtaMinutes))

        minEtaMinutes =
            (try? container?.decodeIfPresent(Double.self, forKey: .minEtaMinutes)) ??
            (try? legacy?.decodeIfPresent(Double.self, forKey: .minEtaMinutes))

        maxEtaMinutes =
            (try? container?.decodeIfPresent(Double.self, forKey: .maxEtaMinutes)) ??
            (try? legacy?.decodeIfPresent(Double.self, forKey: .maxEtaMinutes))

        availablePointCount =
            (try? container?.decodeIfPresent(Int.self, forKey: .availablePointCount)) ??
            (try? legacy?.decodeIfPresent(Int.self, forKey: .availablePointCount)) ??
            0

        unavailablePointCount =
            (try? container?.decodeIfPresent(Int.self, forKey: .unavailablePointCount)) ??
            (try? legacy?.decodeIfPresent(Int.self, forKey: .unavailablePointCount)) ??
            0

        totalPoints =
            (try? container?.decodeIfPresent(Int.self, forKey: .totalPoints)) ??
            (try? legacy?.decodeIfPresent(Int.self, forKey: .totalPoints)) ??
            0

        if let collectedString = (try? container?.decodeIfPresent(String.self, forKey: .collectedAt))
            ?? (try? legacy?.decodeIfPresent(String.self, forKey: .collectedAt)),
           let date = WaitTimeDateParser.parse(collectedString) {
            collectedAt = date
        } else if let collectedDouble = (try? container?.decodeIfPresent(Double.self, forKey: .collectedAt))
            ?? (try? legacy?.decodeIfPresent(Double.self, forKey: .collectedAt)) {
            collectedAt = WaitTimeDateParser.parse(collectedDouble)
        } else {
            collectedAt = Date()
        }
    }

    var availabilityPercentage: Double {
        guard totalPoints > 0 else { return 0 }
        return Double(availablePointCount) / Double(totalPoints) * 100
    }

    var status: WaitTimeStatus {
        if let eta = avgEtaMinutes, eta < 10 {
            return .available
        }
        if availabilityPercentage >= 40 {
            return .available
        } else if availabilityPercentage >= 10 {
            return .busy
        }
        return .highDemand
    }

    var formattedEta: String {
        guard let eta = avgEtaMinutes else { return "N/A" }
        if eta < 1 {
            return "< 1 min"
        }
        return String(format: "%.0f min", eta)
    }
}

// MARK: - Wait Time Point
struct WaitTimePoint: Codable, Identifiable {
    var id: String { pointLabel }
    let pointLabel: String
    let lat: Double
    let lng: Double
    let etaMinutes: Double?
    let etaSeconds: Double?
    let source: String
    let unavailableReason: String?
    let maxWaitMinutes: Double?
    let collectedAt: Date

    // API returns camelCase keys
    enum CodingKeys: String, CodingKey {
        case pointLabel
        case lat
        case lng
        case etaMinutes
        case etaSeconds
        case source
        case unavailableReason
        case maxWaitMinutes
        case collectedAt
    }

    // Custom decoder to handle missing optional fields
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pointLabel = try container.decode(String.self, forKey: .pointLabel)
        lat = try container.decode(Double.self, forKey: .lat)
        lng = try container.decode(Double.self, forKey: .lng)
        etaMinutes = try container.decodeIfPresent(Double.self, forKey: .etaMinutes)
        etaSeconds = try container.decodeIfPresent(Double.self, forKey: .etaSeconds)
        source = try container.decode(String.self, forKey: .source)
        unavailableReason = try container.decodeIfPresent(String.self, forKey: .unavailableReason)
        maxWaitMinutes = try container.decodeIfPresent(Double.self, forKey: .maxWaitMinutes)
        if let collectedString = try container.decodeIfPresent(String.self, forKey: .collectedAt),
           let date = WaitTimeDateParser.parse(collectedString) {
            collectedAt = date
        } else if let collectedDouble = try container.decodeIfPresent(Double.self, forKey: .collectedAt) {
            collectedAt = WaitTimeDateParser.parse(collectedDouble)
        } else {
            collectedAt = Date()
        }
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    var status: WaitTimeStatus {
        guard let eta = etaMinutes else { return .highDemand }
        if eta < 10 { return .available }
        if eta < 30 { return .busy }
        return .highDemand
    }

    var isAvailable: Bool {
        // Match website logic: eta_minutes !== null && source !== 'tripx_unavailable' && source !== 'error'
        guard let eta = etaMinutes, eta >= 0 else { return false }
        return source != "tripx_unavailable" && source != "error"
    }

    var formattedEta: String {
        guard let eta = etaMinutes else {
            return unavailableReason ?? "Unavailable"
        }
        if eta < 1 {
            return "< 1 min"
        }
        return String(format: "%.0f min", eta)
    }
}

// MARK: - Wait Time History Point
enum WaitTimeDateParser {
    static let withFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static let withoutFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func parse(_ timestamp: String) -> Date? {
        if let date = withFractionalSeconds.date(from: timestamp) {
            return date
        }
        return withoutFractionalSeconds.date(from: timestamp)
    }

    static func parse(_ timestamp: Double) -> Date {
        if timestamp > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: timestamp / 1000.0)
        }
        if timestamp > 1_000_000_000 {
            return Date(timeIntervalSince1970: timestamp)
        }
        return Date(timeIntervalSinceReferenceDate: timestamp)
    }
}

struct WaitTimeHistoryPoint: Codable, Identifiable {
    var id: String { timestamp }
    let timestamp: String
    let avgEtaMinutes: Double?
    let availableCount: Int
    let unavailableCount: Int
    let totalPoints: Int

    enum CodingKeys: String, CodingKey {
        case timestamp
        case avgEtaMinutes
        case availableCount
        case unavailableCount
        case totalPoints
    }

    enum LegacyCodingKeys: String, CodingKey {
        case timestamp
        case avgEtaMinutes = "avg_eta_minutes"
        case availableCount = "available_count"
        case unavailableCount = "unavailable_count"
        case totalPoints = "total_points"
    }

    init(
        timestamp: String,
        avgEtaMinutes: Double?,
        availableCount: Int,
        unavailableCount: Int,
        totalPoints: Int
    ) {
        self.timestamp = timestamp
        self.avgEtaMinutes = avgEtaMinutes
        self.availableCount = availableCount
        self.unavailableCount = unavailableCount
        self.totalPoints = totalPoints
    }

    init(from decoder: Decoder) throws {
        do {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let timestamp = try container.decode(String.self, forKey: .timestamp)
            let avgEtaMinutes = try container.decodeIfPresent(Double.self, forKey: .avgEtaMinutes)
            let availableCount = try container.decode(Int.self, forKey: .availableCount)
            let unavailableCount = try container.decode(Int.self, forKey: .unavailableCount)
            let totalPoints = try container.decode(Int.self, forKey: .totalPoints)
            self.init(
                timestamp: timestamp,
                avgEtaMinutes: avgEtaMinutes,
                availableCount: availableCount,
                unavailableCount: unavailableCount,
                totalPoints: totalPoints
            )
        } catch {
            let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
            let timestamp = try legacy.decode(String.self, forKey: .timestamp)
            let avgEtaMinutes = try legacy.decodeIfPresent(Double.self, forKey: .avgEtaMinutes)
            let availableCount = try legacy.decode(Int.self, forKey: .availableCount)
            let unavailableCount = try legacy.decode(Int.self, forKey: .unavailableCount)
            let totalPoints = try legacy.decode(Int.self, forKey: .totalPoints)
            self.init(
                timestamp: timestamp,
                avgEtaMinutes: avgEtaMinutes,
                availableCount: availableCount,
                unavailableCount: unavailableCount,
                totalPoints: totalPoints
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encodeIfPresent(avgEtaMinutes, forKey: .avgEtaMinutes)
        try container.encode(availableCount, forKey: .availableCount)
        try container.encode(unavailableCount, forKey: .unavailableCount)
        try container.encode(totalPoints, forKey: .totalPoints)
    }

    var availabilityPercentage: Double {
        guard totalPoints > 0 else { return 0 }
        return Double(availableCount) / Double(totalPoints) * 100
    }

    var date: Date? {
        WaitTimeDateParser.parse(timestamp)
    }
}

// MARK: - Point Wait Time History (for individual point detail)
struct PointWaitTimeHistoryPoint: Codable, Identifiable {
    var id: String { timestamp }
    let timestamp: String
    let etaMinutes: Double?
    let source: String?
    let pointLabel: String

    enum CodingKeys: String, CodingKey {
        case timestamp
        case etaMinutes
        case source
        case pointLabel
    }

    init(
        timestamp: String,
        etaMinutes: Double?,
        source: String?,
        pointLabel: String
    ) {
        self.timestamp = timestamp
        self.etaMinutes = etaMinutes
        self.source = source
        self.pointLabel = pointLabel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        timestamp = try container.decode(String.self, forKey: .timestamp)
        etaMinutes = try container.decodeIfPresent(Double.self, forKey: .etaMinutes)
        source = try container.decodeIfPresent(String.self, forKey: .source)
        pointLabel = try container.decode(String.self, forKey: .pointLabel)
    }

    var date: Date? {
        WaitTimeDateParser.parse(timestamp)
    }

    var isAvailable: Bool {
        guard let eta = etaMinutes, eta >= 0 else { return false }
        guard let src = source else { return true }
        return src != "tripx_unavailable" && src != "error"
    }

    var status: WaitTimeStatus {
        guard let eta = etaMinutes else { return .highDemand }
        if eta < 10 { return .available }
        if eta < 30 { return .busy }
        return .highDemand
    }
}

struct PointWaitTimeHistoryResponse: Codable {
    let data: [PointWaitTimeHistoryPoint]
}

// MARK: - Wait Time Responses
struct WaitTimeUnifiedResponse: Codable {
    let data: [String: ServiceAreaWaitTime]
    let timestamp: Date?

    enum CodingKeys: String, CodingKey {
        case data
        case timestamp
    }

    var waitTimes: [ServiceAreaWaitTime] {
        Array(data.values)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([String: ServiceAreaWaitTime].self, forKey: .data)
        if let timestampString = try container.decodeIfPresent(String.self, forKey: .timestamp),
           let date = WaitTimeDateParser.parse(timestampString) {
            timestamp = date
        } else if let timestampDouble = try container.decodeIfPresent(Double.self, forKey: .timestamp) {
            timestamp = WaitTimeDateParser.parse(timestampDouble)
        } else {
            timestamp = nil
        }
    }
}

struct WaitTimeHistoryResponse: Codable {
    let data: [WaitTimeHistoryPoint]
    let serviceArea: String?
    let hours: Int?
    let granularity: String?

    enum CodingKeys: String, CodingKey {
        case data
        case serviceArea = "service_area"
        case hours
        case granularity
    }
}

struct WaitTimePointsResponse: Codable {
    let points: [WaitTimePoint]
    let serviceArea: String?
    let collectedAt: Date?

    // API returns camelCase keys
    enum CodingKeys: String, CodingKey {
        case points
        case serviceArea
        case collectedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        points = try container.decode([WaitTimePoint].self, forKey: .points)
        serviceArea = try container.decodeIfPresent(String.self, forKey: .serviceArea)
        if let collectedString = try container.decodeIfPresent(String.self, forKey: .collectedAt),
           let date = WaitTimeDateParser.parse(collectedString) {
            collectedAt = date
        } else if let collectedDouble = try container.decodeIfPresent(Double.self, forKey: .collectedAt) {
            collectedAt = WaitTimeDateParser.parse(collectedDouble)
        } else {
            collectedAt = nil
        }
    }
}

// MARK: - Waymo Camera Monitoring

struct WaymoDetectionPoint: Codable, Identifiable, Hashable {
    var id: String { timestamp.ISO8601Format() }
    let timestamp: Date
    let waymoCount: Int
    let camerasScanned: Int
    let camerasWithWaymos: Int

    enum CodingKeys: String, CodingKey {
        case timestamp
        case waymoCount
        case camerasScanned
        case camerasWithWaymos
    }
}

struct WaymoDetectionsResponse: Codable {
    let data: [WaymoDetectionPoint]
    let range: String?
    let latestTimestamp: Date?

    enum CodingKeys: String, CodingKey {
        case data
        case range
        case latestTimestamp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([WaymoDetectionPoint].self, forKey: .data)
        range = try container.decodeIfPresent(String.self, forKey: .range)
        latestTimestamp = try container.decodeIfPresent(Date.self, forKey: .latestTimestamp)
    }
}

struct WaymoCameraLastDetection: Codable, Hashable {
    let timestamp: Date
    let waymoCount: Int
    let confidence: Double?
}

struct WaymoCameraRecentDetection: Codable, Hashable {
    let timestamp: Date
    let waymoCount: Int
}

struct WaymoCamera: Codable, Identifiable, Hashable {
    let id: String
    let name: String?
    let lng: Double
    let lat: Double
    let councilDistrict: Int?
    let totalSpottings: Int
    let totalWaymoCount: Int
    let lastDetection: WaymoCameraLastDetection?
    let recentDetections: [WaymoCameraRecentDetection]

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
}

struct WaymoCamerasResponse: Codable {
    let cameras: [WaymoCamera]
}

struct WaymoCameraDetection: Codable, Identifiable, Hashable {
    let id: String
    let timestamp: Date
    let waymoCount: Int
    let confidence: Double?
    let imageUrl: String?
}

struct WaymoCameraDetectionsResponse: Codable {
    let detections: [WaymoCameraDetection]
    let hasMore: Bool
    let nextCursor: String?
}

struct WaymoCameraImageTimeResponse: Codable {
    let lastModified: String?
}

enum HTTPDateParser {
    static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter
    }()

    static func parse(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        return formatter.date(from: value)
    }
}

// MARK: - Convex Raw Wait Time Row
struct WaitTimeRawRow: Codable {
    let runId: String
    let collectedAt: Double
    let pointLabel: String
    let lat: Double
    let lng: Double
    let etaMinutes: Double?
    let source: String?
    let unavailableReason: String?

    enum CodingKeys: String, CodingKey {
        case runId
        case collectedAt
        case pointLabel
        case lat
        case lng
        case etaMinutes
        case source
        case unavailableReason
    }
}

// MARK: - Wait Time Service Area Mapping
enum WaitTimeServiceAreaMapping {
    private static let serviceAreaSlugs: [String: String] = [
        "austin": "austin",
        "sf-bay-area": "bay_area",
        "bay-area": "bay_area",
        "bay_area": "bay_area",
        "bay-area-waymo": "bay_area",
        "bay_area_waymo": "bay_area",
        "sf-bay-area-waymo": "bay_area",
        "sf_bay_area_waymo": "bay_area",
        "los-angeles": "los-angeles",
        "los_angeles": "los-angeles",
        "los-angeles-waymo": "los-angeles",
        "los_angeles_waymo": "los-angeles",
        "la": "los-angeles",
        "phoenix": "phoenix",
        "phoenix-waymo": "phoenix",
        "phoenix_waymo": "phoenix"
    ]

    private static let nameToSlug: [String: String] = [
        "austin": "austin",
        "bay area": "bay_area",
        "los angeles": "los-angeles",
        "phoenix": "phoenix"
    ]

    private static let waymoSupportedWaitTimeSlugs: Set<String> = [
        "bay_area",
        "los-angeles",
        "phoenix",
    ]

    static func normalizedSlug(for value: String) -> String {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
        return serviceAreaSlugs[normalized] ?? normalized
    }

    static func slug(for area: ServiceArea) -> String {
        let slug = normalizedSlug(for: area.slug.isEmpty ? area.name : area.slug)
        if let mapped = nameToSlug[area.name.lowercased()] {
            return mapped
        }
        return slug
    }

    static func supportsWaitTimes(for area: ServiceArea) -> Bool {
        let normalized = slug(for: area)
        if area.provider == .tesla {
            return true
        }
        return area.provider == .waymo && waymoSupportedWaitTimeSlugs.contains(normalized)
    }
}
