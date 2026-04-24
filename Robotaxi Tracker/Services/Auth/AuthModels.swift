//
//  AuthModels.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - Mobile Auth Response

/// Response from POST/PUT /api/auth/mobile endpoints
struct MobileAuthResponse: Codable, Sendable {
    let success: Bool
    let token: String?
    let refreshToken: String?
    let user: MobileAuthUser?
    let error: String?
}

/// User data returned from mobile auth endpoint
struct MobileAuthUser: Codable, Sendable {
    let id: String
    let username: String?
    let displayName: String?
    let email: String?
    let avatarUrl: String?
    let avatarSource: String
    let twitterUsername: String?
    let authProvider: String
    let role: String?
    let needsUsername: Bool
    let distanceUnits: String?
    let profileVisible: Bool
}
