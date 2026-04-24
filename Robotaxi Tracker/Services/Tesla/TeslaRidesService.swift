//
//  TeslaRidesService.swift
//  Robotaxi Tracker
//

import Foundation
import OSLog

// MARK: - Tesla Rides Error

enum TeslaRidesError: Error, LocalizedError {
    case tokenExpired
    case fetchFailed(String)
    case noRidesFound
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .tokenExpired:
            return "Your Tesla session has expired. Please sign in again."
        case .fetchFailed(let message):
            return "Failed to fetch rides: \(message)"
        case .noRidesFound:
            return "No robotaxi rides found in your Tesla account."
        case .networkError(let message):
            return "Network error: \(message)"
        }
    }
}

// MARK: - Tesla Rides Service

final class TeslaRidesService {
    static let shared = TeslaRidesService()

    private let ridesEndpoint = "/api/tesla/rides"
    private let pageSize = 100
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "TeslaRides")

    private init() {}

    // MARK: - Public Methods

    /// Fetch all rides with pagination
    func fetchAllRides(accessToken: String) async throws -> [TeslaRide] {
        var allRides: [TeslaRide] = []
        var page = 1

        logger.debug("Starting to fetch Tesla rides")

        while true {
            let rides = try await fetchRidePage(accessToken: accessToken, page: page)

            if rides.isEmpty {
                break
            }

            allRides.append(contentsOf: rides)
            logger.debug("Fetched page \(page) with \(rides.count) rides, total: \(allRides.count)")

            if rides.count < pageSize {
                break
            }

            page += 1
        }

        logger.info("Fetched \(allRides.count) total rides")

        if allRides.isEmpty {
            throw TeslaRidesError.noRidesFound
        }

        return allRides
    }

    /// Calculate statistics from rides
    func calculateStats(from rides: [TeslaRide]) -> TeslaImportStats {
        TeslaImportStats.calculate(from: rides)
    }

    // MARK: - Private Methods

    private func fetchRidePage(accessToken: String, page: Int) async throws -> [TeslaRide] {
        var components = URLComponents(string: "\(AppConfig.apiURL)\(ridesEndpoint)")!
        components.queryItems = [
            URLQueryItem(name: "pageNo", value: String(page)),
            URLQueryItem(name: "deviceLanguage", value: "en"),
            URLQueryItem(name: "deviceCountry", value: "US"),
            URLQueryItem(name: "ttpLocale", value: "en_US"),
        ]

        guard let url = components.url else {
            throw TeslaRidesError.fetchFailed("Invalid URL")
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw TeslaRidesError.networkError("Invalid response")
        }

        if httpResponse.statusCode == 401 {
            throw TeslaRidesError.tokenExpired
        }

        guard httpResponse.statusCode == 200 else {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            logger.error("Fetch rides failed: HTTP \(httpResponse.statusCode) - \(errorMessage)")
            throw TeslaRidesError.fetchFailed("HTTP \(httpResponse.statusCode)")
        }

        // Try to decode the response - Tesla API returns { data: { rides: [...] } } or { rides: [...] }
        do {
            // First try with nested data structure
            let ridesResponse = try JSONDecoder().decode(TeslaRidesResponse.self, from: data)
            if let rides = ridesResponse.data?.rides {
                return rides
            }
            if let rides = ridesResponse.rides {
                return rides
            }

            // If we got here, the response structure is unexpected but valid JSON
            logger.warning("Rides response decoded but no rides found in expected paths")
            return []
        } catch let decodingError as DecodingError {
            // Log more detailed error info
            switch decodingError {
            case .keyNotFound(let key, let context):
                logger.error("Key '\(key.stringValue)' not found: \(context.debugDescription)")
            case .typeMismatch(let type, let context):
                logger.error("Type mismatch for \(type): \(context.debugDescription), path: \(context.codingPath.map { $0.stringValue }.joined(separator: "."))")
            case .valueNotFound(let type, let context):
                logger.error("Value not found for \(type): \(context.debugDescription)")
            case .dataCorrupted(let context):
                logger.error("Data corrupted: \(context.debugDescription)")
            @unknown default:
                logger.error("Unknown decoding error: \(decodingError.localizedDescription)")
            }

            throw TeslaRidesError.fetchFailed("Failed to parse response: \(decodingError.localizedDescription)")
        } catch {
            logger.error("Failed to decode rides response: \(error.localizedDescription)")
            throw TeslaRidesError.fetchFailed("Failed to parse response")
        }
    }
}
