//
//  Submission.swift
//  Robotaxi Tracker
//
//  Models for vehicle submissions and trip reports.
//

import Foundation

// MARK: - Vehicle Submission

/// Request body for submitting a new vehicle spotting
struct VehicleSubmissionRequest: Encodable {
    let plateNumber: String
    let color: String?
    let interiorColor: String?
    let serviceAreaId: String
    let submitterNotes: String?
    let imageUrls: [String]
    let provider: String
    let vehicleModel: String?

    enum CodingKeys: String, CodingKey {
        case plateNumber = "plate_number"
        case color
        case interiorColor = "interior_color"
        case serviceAreaId = "service_area_id"
        case submitterNotes = "submitter_notes"
        case imageUrls = "image_urls"
        case provider
        case vehicleModel = "vehicle_model"
    }
}

/// Response from vehicle submission
struct VehicleSubmissionResponse: Decodable {
    let success: Bool?
    let data: SubmissionData?
    let error: String?

    struct SubmissionData: Decodable {
        let id: String
        let status: String?
    }
}

// MARK: - Trip Report

/// Request body for logging a trip
struct TripReportRequest: Encodable {
    let plateNumber: String
    let provider: String
    let miles: Double
    let tripDate: String?
    let serviceAreaId: String?
    let imageUrls: [String]?

    enum CodingKeys: String, CodingKey {
        case plateNumber
        case provider
        case miles
        case tripDate
        case serviceAreaId
        case imageUrls
    }
}

/// Response from trip report submission
struct TripReportResponse: Decodable {
    let success: Bool?
    let id: String?
    let error: String?
}

// MARK: - Vehicle Spotting (for existing vehicles)

/// Request body for submitting a spotting of an existing vehicle
struct SpottingRequest: Encodable {
    let vehicleId: String
    let spottedDate: String?
    let imageUrls: [String]
    let locationNotes: String?

    enum CodingKeys: String, CodingKey {
        case vehicleId = "vehicle_id"
        case spottedDate = "spotted_date"
        case imageUrls = "image_urls"
        case locationNotes = "location_notes"
    }
}

/// Response from spotting submission
struct SpottingResponse: Decodable {
    let success: Bool?
    let data: SpottingData?
    let message: String?
    let error: String?

    struct SpottingData: Decodable {
        let id: String
    }
}

// MARK: - Tesla Vehicle Colors
// These match the official Tesla Model Y colors used on the web version

enum TeslaExteriorColor: String, CaseIterable, Identifiable {
    case unknown = "Unknown"
    case pearlWhite = "Pearl White"
    case diamondBlack = "Diamond Black"
    case deepBlue = "Deep Blue"
    case stealthGrey = "Stealth Grey"
    case quicksilver = "Quicksilver"
    case ultraRed = "Ultra Red"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

enum TeslaInteriorColor: String, CaseIterable, Identifiable {
    case unknown = "Unknown"
    case white = "White"
    case black = "Black"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

// MARK: - Submission Type

enum SubmissionType: String, CaseIterable, Identifiable {
    case spotVehicle = "spot"
    case logTrip = "trip"
    case importTesla = "tesla"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spotVehicle: return "Spot Vehicle"
        case .logTrip: return "Log Trip"
        case .importTesla: return "Import Tesla Trips"
        }
    }

    var subtitle: String {
        switch self {
        case .spotVehicle: return "Report a new robotaxi you've seen"
        case .logTrip: return "Record a ride you took"
        case .importTesla: return "Sync your Tesla robotaxi ride history"
        }
    }

    var icon: String {
        switch self {
        case .spotVehicle: return "car.badge.gearshape"
        case .logTrip: return "road.lanes"
        case .importTesla: return "arrow.down.doc"
        }
    }
}

// MARK: - AI Color Mapping

extension TeslaExteriorColor {
    /// Map AI-detected color names to enum values
    /// AI may return variations like "Pearl White", "White", etc.
    static func from(aiColorName: String?) -> TeslaExteriorColor? {
        guard let colorName = aiColorName?.lowercased() else { return nil }

        // Check for exact matches first
        if let exact = TeslaExteriorColor.allCases.first(where: {
            $0.rawValue.lowercased() == colorName
        }) {
            return exact
        }

        // Fuzzy matching for common AI variations
        if colorName.contains("white") {
            return .pearlWhite
        }

        if colorName.contains("black") || colorName.contains("diamond") {
            return .diamondBlack
        }

        if colorName.contains("blue") {
            return .deepBlue
        }

        if colorName.contains("red") {
            return .ultraRed
        }

        if colorName.contains("stealth") || colorName.contains("gray") || colorName.contains("grey") {
            return .stealthGrey
        }

        if colorName.contains("quicksilver") || colorName.contains("silver") {
            return .quicksilver
        }

        return nil
    }
}

extension TeslaInteriorColor {
    /// Map AI-detected interior color names to enum values
    static func from(aiColorName: String?) -> TeslaInteriorColor? {
        guard let colorName = aiColorName?.lowercased() else { return nil }

        if colorName.contains("black") {
            return .black
        }
        if colorName.contains("white") {
            return .white
        }

        return nil
    }
}
