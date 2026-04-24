//
//  Trip.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - Trip
struct Trip: Codable, Identifiable {
    let id: String
    let miles: Double
    let vehicleId: String?
    let userId: String?
    let tripDate: Date?
    let serviceAreaId: String?
    let notes: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case miles
        case vehicleId = "vehicle_id"
        case userId = "user_id"
        case tripDate = "trip_date"
        case serviceAreaId = "service_area_id"
        case notes
        case createdAt = "created_at"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case miles
        case vehicleId
        case userId
        case tripDate
        case serviceAreaId
        case notes
        case createdAt
        case vehicle
        case serviceArea
    }

    private struct VehicleRef: Decodable {
        let id: String
    }

    private struct ServiceAreaRef: Decodable {
        let id: String
    }

    // Custom decoder to handle potentially null fields and various date formats
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        miles = try container.decodeIfPresent(Double.self, forKey: .miles)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .miles)
            ?? 0.0
        vehicleId = try container.decodeIfPresent(String.self, forKey: .vehicleId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .vehicleId)
            ?? convexContainer.decodeIfPresent(VehicleRef.self, forKey: .vehicle)?.id
        userId = try container.decodeIfPresent(String.self, forKey: .userId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .userId)
        serviceAreaId = try container.decodeIfPresent(String.self, forKey: .serviceAreaId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .serviceAreaId)
            ?? convexContainer.decodeIfPresent(ServiceAreaRef.self, forKey: .serviceArea)?.id
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .notes)

        // Parse tripDate (simple date format: yyyy-MM-dd)
        if let tripDateString = (try? container.decodeIfPresent(String.self, forKey: .tripDate))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .tripDate)) {
            tripDate = Self.parseDate(tripDateString)
        } else {
            tripDate = nil
        }

        // Parse createdAt (ISO8601 format)
        if let createdAtString = (try? container.decodeIfPresent(String.self, forKey: .createdAt))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .createdAt)) {
            createdAt = Self.parseDate(createdAtString) ?? Date()
        } else if let createdAtTimestamp = (try? container.decodeIfPresent(Double.self, forKey: .createdAt))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .createdAt)) {
            createdAt = Self.parseTimestamp(createdAtTimestamp)
        } else {
            createdAt = Date()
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
    init(id: String, miles: Double, vehicleId: String?, userId: String?, tripDate: Date?, serviceAreaId: String?, notes: String?, createdAt: Date) {
        self.id = id
        self.miles = miles
        self.vehicleId = vehicleId
        self.userId = userId
        self.tripDate = tripDate
        self.serviceAreaId = serviceAreaId
        self.notes = notes
        self.createdAt = createdAt
    }

    var displayDate: String {
        let date = tripDate ?? createdAt
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    var relativeDate: String {
        let date = tripDate ?? createdAt
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Trips Response (for API compatibility)
struct TripsResponse: Codable {
    let trips: [Trip]
    let total: Int?
    let page: Int?
    let limit: Int?
}
