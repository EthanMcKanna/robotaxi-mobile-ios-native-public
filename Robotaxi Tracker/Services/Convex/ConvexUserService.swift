//
//  ConvexUserService.swift
//  Robotaxi Tracker
//
//  Convex-based user data service for direct database access.
//  Uses Convex for reads (public access) and falls back to API for writes.
//

import Foundation

/// Service for fetching user data directly from Convex
final class ConvexUserService {
    static let shared = ConvexUserService()

    private init() {}

    /// Fetch user settings directly from Convex by user ID
    /// This bypasses the API and queries the database directly (public read access)
    func fetchUserSettings(userId: String) async throws -> UserSettings {
        try await ConvexService.shared.fetchUserSettings(userId: userId)
    }

}
