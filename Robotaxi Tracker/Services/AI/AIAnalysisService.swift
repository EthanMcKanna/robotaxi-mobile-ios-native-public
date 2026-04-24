//
//  AIAnalysisService.swift
//  Robotaxi Tracker
//
//  Service for managing AI-assisted vehicle image analysis.
//

import Foundation
import SwiftUI

// MARK: - AI Analysis Service

@Observable
final class AIAnalysisService {
    static let shared = AIAnalysisService()

    private(set) var state: AIAnalysisState = .idle
    private(set) var lastResult: VehicleAnalysisResult?

    private let apiClient = APIClient.shared

    private init() {}

    // MARK: - Analysis

    /// Analyze an image using AI to extract vehicle information
    /// - Parameter imageData: JPEG image data to analyze
    /// - Returns: The analysis result if successful
    @MainActor
    func analyze(imageData: Data) async -> VehicleAnalysisResult? {
        state = .analyzing

        do {
            let response = try await apiClient.analyzeImage(imageData)

            if response.success, let data = response.data {
                lastResult = data
                state = .completed(data)
                return data
            } else {
                let errorMessage = response.error ?? "Analysis failed"
                state = .failed(errorMessage)
                return nil
            }
        } catch {
            print("[AIAnalysisService] Analysis error: \(error)")
            state = .failed(error.localizedDescription)
            return nil
        }
    }

    /// Reset the analysis state to idle
    @MainActor
    func reset() {
        state = .idle
        lastResult = nil
    }

    /// Check if currently analyzing
    var isAnalyzing: Bool {
        if case .analyzing = state {
            return true
        }
        return false
    }

    /// Get the last successful analysis result
    var analysisResult: VehicleAnalysisResult? {
        if case .completed(let result) = state {
            return result
        }
        return lastResult
    }
}

// MARK: - Image Upload Service

extension AIAnalysisService {
    /// Upload an image for submission storage
    /// - Parameter imageData: JPEG image data to upload
    /// - Returns: The uploaded image URL if successful
    @MainActor
    func uploadImage(imageData: Data) async throws -> String {
        let response = try await apiClient.uploadImage(imageData)

        if let url = response.url {
            return url
        } else if let error = response.error {
            throw AIUploadError.serverError(error)
        } else {
            throw AIUploadError.unknown
        }
    }
}

// MARK: - Upload Errors

enum AIUploadError: Error, LocalizedError {
    case serverError(String)
    case unknown

    var errorDescription: String? {
        switch self {
        case .serverError(let message):
            return message
        case .unknown:
            return "Image upload failed"
        }
    }
}
