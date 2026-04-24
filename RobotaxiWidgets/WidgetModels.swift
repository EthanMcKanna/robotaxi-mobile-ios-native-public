//
//  WidgetModels.swift
//  RobotaxiWidgetsExtension
//
//  Shared data models for widget extension
//

import Foundation

// MARK: - Widget Data
struct WidgetData: Codable {
    let waitTime: ServiceAreaWaitTimeWidget?
    let vehicleCount: Int
    let serviceAreaName: String
    let providerName: String
    let lastUpdated: Date

    static let placeholder = WidgetData(
        waitTime: ServiceAreaWaitTimeWidget(
            serviceArea: "austin",
            avgEtaMinutes: 5.0,
            availablePointCount: 8,
            unavailablePointCount: 2,
            totalPoints: 10,
            collectedAt: Date()
        ),
        vehicleCount: 42,
        serviceAreaName: "Austin",
        providerName: "Tesla",
        lastUpdated: Date()
    )
}

// MARK: - Service Area Wait Time (Widget version)
struct ServiceAreaWaitTimeWidget: Codable {
    let serviceArea: String
    let avgEtaMinutes: Double?
    let availablePointCount: Int
    let unavailablePointCount: Int
    let totalPoints: Int
    let collectedAt: Date

    var availabilityPercentage: Double {
        guard totalPoints > 0 else { return 0 }
        return Double(availablePointCount) / Double(totalPoints) * 100
    }

    var status: WaitTimeStatusWidget {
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

// MARK: - Wait Time Status
enum WaitTimeStatusWidget: String, Codable {
    case available
    case busy
    case highDemand
}

// MARK: - Vehicle Provider
enum VehicleProviderWidget: String, CaseIterable, Codable {
    case tesla
    case waymo

    var displayName: String {
        switch self {
        case .tesla: return "Tesla"
        case .waymo: return "Waymo"
        }
    }

    var iconName: String {
        switch self {
        case .tesla: return "bolt.car.fill"
        case .waymo: return "car.side.fill"
        }
    }
}

// MARK: - Service Area Configuration
struct ServiceAreaConfig: Codable, Hashable {
    let id: String
    let name: String
    let slug: String
    let provider: VehicleProviderWidget

    static let defaultAreas: [ServiceAreaConfig] = [
        // Tesla only for now
        ServiceAreaConfig(id: "austin", name: "Austin", slug: "austin", provider: .tesla),
        ServiceAreaConfig(id: "bay_area", name: "Bay Area", slug: "bay_area", provider: .tesla)
    ]

    static var `default`: ServiceAreaConfig {
        defaultAreas.first!
    }
}

// MARK: - API Response Models
struct WaitTimeUnifiedResponseWidget: Codable {
    let data: [String: ServiceAreaWaitTimeWidget]
    let timestamp: Date?
}

struct FleetResponseWidget: Codable {
    let stats: FleetStatsWidget?
    let serviceAreas: [ServiceAreaStatsWidget]
    let vehicles: [VehicleWidget]

    enum CodingKeys: String, CodingKey {
        case stats
        case serviceAreas = "service_areas"
        case vehicles
    }
}

struct FleetStatsWidget: Codable {
    let totalVehicles: Int

    enum CodingKeys: String, CodingKey {
        case totalVehicles = "total_vehicles"
    }
}

struct ServiceAreaStatsWidget: Codable {
    let serviceAreaId: String
    let serviceAreaSlug: String
    let totalVehicles: Int

    enum CodingKeys: String, CodingKey {
        case serviceAreaId = "service_area_id"
        case serviceAreaSlug = "service_area_slug"
        case totalVehicles = "total_vehicles"
    }
}

struct VehicleWidget: Codable {
    let id: String
    let provider: String
    let serviceAreaId: String?
    let isTestVehicle: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case provider
        case serviceAreaId = "service_area_id"
        case isTestVehicle = "is_test_vehicle"
    }
}
