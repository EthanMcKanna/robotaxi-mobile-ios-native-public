//
//  TeslaModels.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - Tesla Ride

struct TeslaRide: Codable, Identifiable, Sendable {
    let rideId: String?
    let rideIntegerId: Int?
    let rideStartedAt: String?
    let rideCompletedAt: String?
    let licensePlate: String?
    let totalDistanceMiles: Double?
    let driveDistanceMiles: Double?
    let billedDistanceMiles: Double?
    let totalDurationSeconds: Int?
    let driveDurationSeconds: Int?
    let vin: String?
    let vehicleModel: String?
    let pickupLocationName: String?
    let pickupLocationLatitude: Double?
    let pickupLocationLongitude: Double?
    let pickupLocationTimezone: String?
    let dropoffLocationName: String?
    let dropoffLocationLatitude: Double?
    let dropoffLocationLongitude: Double?
    let dropoffLocationTimezone: String?
    let totalDue: Double?
    let totalDueTaxExcl: Double?
    let currencyCode: String?
    let rideFeeStatus: String?
    let status: Int?  // API returns this as a number
    let state: String?

    var id: String { rideId ?? UUID().uuidString }

    // Allow unknown keys and flexible type handling
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        rideId = try container.decodeIfPresent(String.self, forKey: .rideId)
        rideIntegerId = try container.decodeIfPresent(Int.self, forKey: .rideIntegerId)
        rideStartedAt = try container.decodeIfPresent(String.self, forKey: .rideStartedAt)
        rideCompletedAt = try container.decodeIfPresent(String.self, forKey: .rideCompletedAt)
        licensePlate = try container.decodeIfPresent(String.self, forKey: .licensePlate)
        totalDistanceMiles = try container.decodeIfPresent(Double.self, forKey: .totalDistanceMiles)
        driveDistanceMiles = try container.decodeIfPresent(Double.self, forKey: .driveDistanceMiles)
        billedDistanceMiles = try container.decodeIfPresent(Double.self, forKey: .billedDistanceMiles)
        totalDurationSeconds = try container.decodeIfPresent(Int.self, forKey: .totalDurationSeconds)
        driveDurationSeconds = try container.decodeIfPresent(Int.self, forKey: .driveDurationSeconds)
        vin = try container.decodeIfPresent(String.self, forKey: .vin)
        vehicleModel = try container.decodeIfPresent(String.self, forKey: .vehicleModel)
        pickupLocationName = try container.decodeIfPresent(String.self, forKey: .pickupLocationName)
        pickupLocationLatitude = try container.decodeIfPresent(Double.self, forKey: .pickupLocationLatitude)
        pickupLocationLongitude = try container.decodeIfPresent(Double.self, forKey: .pickupLocationLongitude)
        pickupLocationTimezone = try container.decodeIfPresent(String.self, forKey: .pickupLocationTimezone)
        dropoffLocationName = try container.decodeIfPresent(String.self, forKey: .dropoffLocationName)
        dropoffLocationLatitude = try container.decodeIfPresent(Double.self, forKey: .dropoffLocationLatitude)
        dropoffLocationLongitude = try container.decodeIfPresent(Double.self, forKey: .dropoffLocationLongitude)
        dropoffLocationTimezone = try container.decodeIfPresent(String.self, forKey: .dropoffLocationTimezone)
        totalDue = try container.decodeIfPresent(Double.self, forKey: .totalDue)
        totalDueTaxExcl = try container.decodeIfPresent(Double.self, forKey: .totalDueTaxExcl)
        currencyCode = try container.decodeIfPresent(String.self, forKey: .currencyCode)
        rideFeeStatus = try container.decodeIfPresent(String.self, forKey: .rideFeeStatus)
        status = try container.decodeIfPresent(Int.self, forKey: .status)
        state = try container.decodeIfPresent(String.self, forKey: .state)
    }

    private enum CodingKeys: String, CodingKey {
        case rideId, rideIntegerId, rideStartedAt, rideCompletedAt
        case licensePlate, totalDistanceMiles, driveDistanceMiles, billedDistanceMiles
        case totalDurationSeconds, driveDurationSeconds
        case vin, vehicleModel
        case pickupLocationName, pickupLocationLatitude, pickupLocationLongitude, pickupLocationTimezone
        case dropoffLocationName, dropoffLocationLatitude, dropoffLocationLongitude, dropoffLocationTimezone
        case totalDue, totalDueTaxExcl, currencyCode
        case rideFeeStatus, status, state
    }

    // MARK: - Computed Properties

    var formattedDate: String {
        guard let dateString = rideCompletedAt else { return "Unknown date" }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        if let date = isoFormatter.date(from: dateString) {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }

        // Try without fractional seconds
        isoFormatter.formatOptions = [.withInternetDateTime]
        if let date = isoFormatter.date(from: dateString) {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }

        return dateString
    }

    var formattedDistance: String {
        guard let miles = driveDistanceMiles ?? totalDistanceMiles else {
            return "-- mi"
        }
        return String(format: "%.1f mi", miles)
    }

    var formattedCost: String {
        guard let cost = totalDue else { return "--" }
        let currency = currencyCode ?? "USD"

        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency

        return formatter.string(from: NSNumber(value: cost)) ?? String(format: "$%.2f", cost)
    }

    var completedDate: Date? {
        guard let dateString = rideCompletedAt else { return nil }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        if let date = isoFormatter.date(from: dateString) {
            return date
        }

        isoFormatter.formatOptions = [.withInternetDateTime]
        return isoFormatter.date(from: dateString)
    }
}

// MARK: - Tesla Rides Response

/// Handles both { data: { rides: [...] } } and { rides: [...] } response formats
struct TeslaRidesResponse: Codable {
    let data: TeslaRidesData?
    let rides: [TeslaRide]?
    let error: String?

    // Flexible init to handle various response structures
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        // Try to decode 'data' field
        data = try container.decodeIfPresent(TeslaRidesData.self, forKey: .data)

        // Try to decode 'rides' directly at top level
        rides = try container.decodeIfPresent([TeslaRide].self, forKey: .rides)

        // Check for error
        error = try container.decodeIfPresent(String.self, forKey: .error)
    }

    private enum CodingKeys: String, CodingKey {
        case data, rides, error
    }
}

struct TeslaRidesData: Codable {
    let rides: [TeslaRide]?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rides = try container.decodeIfPresent([TeslaRide].self, forKey: .rides)
    }

    private enum CodingKeys: String, CodingKey {
        case rides
    }
}

// MARK: - Tesla Token Response

struct TeslaTokenResponse: Codable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: Int
    let tokenType: String

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case tokenType = "token_type"
    }
}

// MARK: - Tesla Import Result

struct TeslaImportResult: Codable {
    let success: Bool?
    let imported: Int?
    let deleted: Int?
    let skipped: Int?
    let vehiclesCreated: [String]?
    let unmatchedVins: Int?
    let error: String?

    /// Safe check for success - defaults to true if imported count exists and no error
    var isSuccess: Bool { success ?? (error == nil && imported != nil) }
    var importedCount: Int { imported ?? 0 }
    var deletedCount: Int { deleted ?? 0 }
    var skippedCount: Int { skipped ?? 0 }
    var newVehicles: [String] { vehiclesCreated ?? [] }
}

// MARK: - Tesla Import Stats

struct TeslaImportStats: Equatable {
    let totalTrips: Int
    let totalMiles: Double
    let totalSpent: Double
    let uniqueVehicles: Int
    let uniqueVins: Set<String>
    let firstTripDate: Date?
    let lastTripDate: Date?

    var formattedTotalMiles: String {
        String(format: "%.1f mi", totalMiles)
    }

    var formattedTotalSpent: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "USD"
        return formatter.string(from: NSNumber(value: totalSpent)) ?? String(format: "$%.2f", totalSpent)
    }

    var formattedDateRange: String {
        guard let first = firstTripDate, let last = lastTripDate else {
            return "Unknown"
        }

        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none

        if Calendar.current.isDate(first, inSameDayAs: last) {
            return formatter.string(from: first)
        }

        return "\(formatter.string(from: first)) - \(formatter.string(from: last))"
    }

    static func calculate(from rides: [TeslaRide]) -> TeslaImportStats {
        let totalMiles = rides.reduce(0.0) { sum, ride in
            sum + (ride.driveDistanceMiles ?? ride.totalDistanceMiles ?? 0)
        }

        let totalSpent = rides.reduce(0.0) { sum, ride in
            sum + (ride.totalDue ?? 0)
        }

        let vins = Set(rides.compactMap { $0.vin })
        let plates = Set(rides.compactMap { $0.licensePlate })

        let dates = rides.compactMap { $0.completedDate }
        let sortedDates = dates.sorted()

        return TeslaImportStats(
            totalTrips: rides.count,
            totalMiles: totalMiles,
            totalSpent: totalSpent,
            uniqueVehicles: max(vins.count, plates.count),
            uniqueVins: vins,
            firstTripDate: sortedDates.first,
            lastTripDate: sortedDates.last
        )
    }
}
