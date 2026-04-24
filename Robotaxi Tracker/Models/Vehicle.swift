//
//  Vehicle.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - Vehicle
struct Vehicle: Codable, Identifiable, Hashable {
    let id: String
    let plateNumber: String
    let color: String?
    let interiorColor: String?
    let vehicleModel: String?
    let provider: VehicleProvider
    let firstSpotted: Date?
    let lastSpotted: Date?
    let totalTrips: Int
    let serviceAreaId: String?
    let isTestVehicle: Bool?
    let isUnsupervisedPassenger: Bool?
    let spottedBy: String?

    enum CodingKeys: String, CodingKey {
        case id
        case plateNumber = "plate_number"
        case color
        case interiorColor = "interior_color"
        case vehicleModel = "vehicle_model"
        case provider
        case firstSpotted = "first_spotted"
        case lastSpotted = "last_spotted"
        case totalTrips = "total_trips"
        case serviceAreaId = "service_area_id"
        case isTestVehicle = "is_test_vehicle"
        case isUnsupervisedPassenger = "is_unsupervised_passenger"
        case spottedBy = "spotted_by"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case plateNumber
        case color
        case interiorColor
        case vehicleModel
        case firstSpotted
        case lastSpotted
        case totalTrips
        case serviceAreaId
        case isTestVehicle
        case isUnsupervisedPassenger
        case spottedBy
        case serviceArea
    }

    private struct ServiceAreaRef: Decodable {
        let id: String
    }

    private struct SpotterRef: Decodable {
        let id: String
    }

    // Custom decoder to handle potentially null fields and date parsing
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        plateNumber = try container.decodeIfPresent(String.self, forKey: .plateNumber)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .plateNumber)
            ?? ""
        color = try container.decodeIfPresent(String.self, forKey: .color)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .color)
        interiorColor = try container.decodeIfPresent(String.self, forKey: .interiorColor)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .interiorColor)
        vehicleModel = try container.decodeIfPresent(String.self, forKey: .vehicleModel)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .vehicleModel)
        provider = try container.decode(VehicleProvider.self, forKey: .provider)
        totalTrips = try container.decodeIfPresent(Int.self, forKey: .totalTrips)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .totalTrips)
            ?? 0
        serviceAreaId = try container.decodeIfPresent(String.self, forKey: .serviceAreaId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .serviceAreaId)
            ?? convexContainer.decodeIfPresent(ServiceAreaRef.self, forKey: .serviceArea)?.id
        isTestVehicle = try container.decodeIfPresent(Bool.self, forKey: .isTestVehicle)
            ?? convexContainer.decodeIfPresent(Bool.self, forKey: .isTestVehicle)
        isUnsupervisedPassenger = try container.decodeIfPresent(Bool.self, forKey: .isUnsupervisedPassenger)
            ?? convexContainer.decodeIfPresent(Bool.self, forKey: .isUnsupervisedPassenger)
        spottedBy = try container.decodeIfPresent(String.self, forKey: .spottedBy)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .spottedBy)
            ?? convexContainer.decodeIfPresent(SpotterRef.self, forKey: .spottedBy)?.id

        // Parse dates from strings
        if let dateString = (try? container.decodeIfPresent(String.self, forKey: .firstSpotted))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .firstSpotted)) {
            firstSpotted = Self.parseDate(dateString)
        } else if let timestamp = (try? container.decodeIfPresent(Double.self, forKey: .firstSpotted))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .firstSpotted)) {
            firstSpotted = Self.parseTimestamp(timestamp)
        } else {
            firstSpotted = nil
        }

        if let dateString = (try? container.decodeIfPresent(String.self, forKey: .lastSpotted))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .lastSpotted)) {
            lastSpotted = Self.parseDate(dateString)
        } else if let timestamp = (try? container.decodeIfPresent(Double.self, forKey: .lastSpotted))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .lastSpotted)) {
            lastSpotted = Self.parseTimestamp(timestamp)
        } else {
            lastSpotted = nil
        }
    }

    private static func parseDate(_ string: String) -> Date? {
        // Try ISO8601 with fractional seconds
        let iso8601Formatter = ISO8601DateFormatter()
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso8601Formatter.date(from: string) {
            return date
        }

        // Try ISO8601 without fractional seconds
        iso8601Formatter.formatOptions = [.withInternetDateTime]
        if let date = iso8601Formatter.date(from: string) {
            return date
        }

        // Try simple date format (yyyy-MM-dd)
        let simpleDateFormatter = DateFormatter()
        simpleDateFormatter.dateFormat = "yyyy-MM-dd"
        if let date = simpleDateFormatter.date(from: string) {
            return date
        }

        return nil
    }

    private static func parseTimestamp(_ value: Double) -> Date {
        if value > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: value / 1000.0)
        }
        if value > 1_000_000_000 {
            return Date(timeIntervalSince1970: value)
        }
        return Date(timeIntervalSinceReferenceDate: value)
    }

    // Memberwise initializer for previews
    init(id: String, plateNumber: String, color: String?, interiorColor: String?, vehicleModel: String?, provider: VehicleProvider, firstSpotted: Date?, lastSpotted: Date?, totalTrips: Int, serviceAreaId: String?, isTestVehicle: Bool?, isUnsupervisedPassenger: Bool?, spottedBy: String?) {
        self.id = id
        self.plateNumber = plateNumber
        self.color = color
        self.interiorColor = interiorColor
        self.vehicleModel = vehicleModel
        self.provider = provider
        self.firstSpotted = firstSpotted
        self.lastSpotted = lastSpotted
        self.totalTrips = totalTrips
        self.serviceAreaId = serviceAreaId
        self.isTestVehicle = isTestVehicle
        self.isUnsupervisedPassenger = isUnsupervisedPassenger
        self.spottedBy = spottedBy
    }

    // Convenience for sorting - returns firstSpotted or a very old date if nil
    var sortableFirstSpotted: Date {
        firstSpotted ?? Date.distantPast
    }

    // Computed properties
    private static let unsupervisedPassengerPlates = Set([
        "XFY5118",
        "XFY5201"
    ])

    private var normalizedPlateNumber: String {
        plateNumber.replacingOccurrences(of: " ", with: "").uppercased()
    }

    var isCybercab: Bool {
        vehicleModel?.lowercased() == "cybercab"
    }

    var isTestOrCybercab: Bool {
        isTestVehicle == true || isCybercab
    }

    var isUnsupervisedPassengerResolved: Bool {
        if let value = isUnsupervisedPassenger {
            return value
        }
        return Vehicle.unsupervisedPassengerPlates.contains(normalizedPlateNumber)
    }

    var displayColor: String {
        color?.capitalized ?? "Unknown"
    }

    var teslaModel: TeslaVehicleModel? {
        guard provider == .tesla, let model = vehicleModel else { return nil }
        return TeslaVehicleModel(rawValue: model)
    }

    var modelDisplayName: String {
        if let teslaModel = teslaModel {
            return teslaModel.displayName
        }
        return vehicleModel?.replacingOccurrences(of: "_", with: " ").capitalized ?? "Unknown"
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Vehicle, rhs: Vehicle) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Fleet Stats
struct FleetStats: Codable {
    let totalTrips: Int
    let totalMiles: Double
    let totalVehicles: Int

    enum CodingKeys: String, CodingKey {
        case totalTrips = "total_trips"
        case totalMiles = "total_miles"
        case totalVehicles = "total_vehicles"
    }
}

// MARK: - Service Area Stats
struct ServiceAreaStats: Codable, Identifiable {
    var id: String { serviceAreaId }
    let serviceAreaId: String
    let serviceAreaName: String
    let serviceAreaSlug: String
    let totalTrips: Int
    let totalMiles: Double
    let totalVehicles: Int

    enum CodingKeys: String, CodingKey {
        case serviceAreaId = "service_area_id"
        case serviceAreaName = "service_area_name"
        case serviceAreaSlug = "service_area_slug"
        case totalTrips = "total_trips"
        case totalMiles = "total_miles"
        case totalVehicles = "total_vehicles"
    }
}

// MARK: - Fleet Response
struct FleetResponse: Codable {
    let apiVersion: String?
    let updatedAt: Date?
    let provider: String?
    let stats: FleetStats?
    let serviceAreas: [ServiceAreaStats]
    let vehicles: [Vehicle]

    enum CodingKeys: String, CodingKey {
        case apiVersion = "api_version"
        case updatedAt = "updated_at"
        case provider
        case stats
        case serviceAreas = "service_areas"
        case vehicles
    }
}
