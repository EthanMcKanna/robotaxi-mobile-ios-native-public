//
//  WaymoRidesService.swift
//  Robotaxi Tracker
//

import Foundation

enum WaymoRidesError: Error, LocalizedError {
    case unavailable
    case invalidResponse
    case fetchFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "Waymo ride sync is not included in the public source distribution."
        case .invalidResponse:
            return "Invalid response from Waymo trip service."
        case .fetchFailed(let message):
            return "Failed to fetch Waymo rides: \(message)"
        }
    }
}

final class WaymoRidesService {
    static let shared = WaymoRidesService()

    private init() {}

    func fetchTripHistory(accessToken: String) async throws -> WaymoRideFetchResult {
        throw WaymoRidesError.unavailable
    }
}
