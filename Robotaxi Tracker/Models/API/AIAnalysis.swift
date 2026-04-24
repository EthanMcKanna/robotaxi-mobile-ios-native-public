//
//  AIAnalysis.swift
//  Robotaxi Tracker
//
//  Models for AI-assisted vehicle analysis from images.
//

import Foundation

// MARK: - Analysis Response

/// Response from the /api/submissions/analyze endpoint
struct AnalysisResponse: Decodable {
    let success: Bool
    let data: VehicleAnalysisResult?
    let error: String?
}

/// Result from Gemini Vision AI analysis of a vehicle image
struct VehicleAnalysisResult: Decodable {
    let plateNumber: String?
    let provider: String?           // "tesla" or "waymo"
    let vehicleModel: String?       // "model_y" or "cybercab"
    let exteriorColor: String?      // e.g., "Pearl White", "Diamond Black"
    let location: String?           // Service area slug e.g., "austin", "bay-area"
    let confidence: ConfidenceScores

    enum CodingKeys: String, CodingKey {
        case plateNumber = "plate_number"
        case provider
        case vehicleModel = "vehicle_model"
        case exteriorColor = "exterior_color"
        case location
        case confidence
    }

    /// Empty result for fallback scenarios
    static let empty = VehicleAnalysisResult(
        plateNumber: nil,
        provider: nil,
        vehicleModel: nil,
        exteriorColor: nil,
        location: nil,
        confidence: .empty
    )
}

/// Confidence scores (0-100) for each detected field
struct ConfidenceScores: Decodable {
    let plate: Int
    let provider: Int
    let vehicleModel: Int
    let color: Int
    let location: Int

    enum CodingKeys: String, CodingKey {
        case plate
        case provider
        case vehicleModel = "vehicle_model"
        case color
        case location
    }

    /// Empty confidence scores
    static let empty = ConfidenceScores(
        plate: 0,
        provider: 0,
        vehicleModel: 0,
        color: 0,
        location: 0
    )

    /// Initialize with default values for missing keys
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        plate = try container.decodeIfPresent(Int.self, forKey: .plate) ?? 0
        provider = try container.decodeIfPresent(Int.self, forKey: .provider) ?? 0
        vehicleModel = try container.decodeIfPresent(Int.self, forKey: .vehicleModel) ?? 0
        color = try container.decodeIfPresent(Int.self, forKey: .color) ?? 0
        location = try container.decodeIfPresent(Int.self, forKey: .location) ?? 0
    }

    init(plate: Int, provider: Int, vehicleModel: Int, color: Int, location: Int) {
        self.plate = plate
        self.provider = provider
        self.vehicleModel = vehicleModel
        self.color = color
        self.location = location
    }
}

// MARK: - Upload Response

/// Response from the /api/submissions/upload endpoint
struct ImageUploadResponse: Decodable {
    let success: Bool?
    let url: String?
    let path: String?
    let error: String?
}

// MARK: - Plate Check Response

/// Response from the /api/submissions/check endpoint
struct PlateCheckResponse: Decodable {
    let status: PlateStatus
    let message: String?
    let vehicle: ExistingVehicleInfo?
    let submission: PendingSubmissionInfo?
    let error: String?

    enum PlateStatus: String, Decodable {
        case invalid
        case available
        case inFleet = "in_fleet"
        case pending
    }

    struct ExistingVehicleInfo: Decodable {
        let id: String?
        let plateNumber: String?
        let color: String?
        let serviceAreaId: String?

        enum CodingKeys: String, CodingKey {
            case id
            case plateNumber = "plate_number"
            case color
            case serviceAreaId = "service_area_id"
        }
    }

    struct PendingSubmissionInfo: Decodable {
        let id: String
        let status: String
        let submittedAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case status
            case submittedAt = "submitted_at"
        }
    }
}

// MARK: - Analysis State

/// Represents the current state of AI analysis
enum AIAnalysisState: Equatable {
    case idle
    case analyzing
    case completed(VehicleAnalysisResult)
    case failed(String)

    static func == (lhs: AIAnalysisState, rhs: AIAnalysisState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.analyzing, .analyzing):
            return true
        case (.completed, .completed):
            return true
        case (.failed(let lMsg), .failed(let rMsg)):
            return lMsg == rMsg
        default:
            return false
        }
    }
}
