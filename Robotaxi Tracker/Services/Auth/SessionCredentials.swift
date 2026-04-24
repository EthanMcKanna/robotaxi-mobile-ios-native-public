//
//  SessionCredentials.swift
//  Robotaxi Tracker
//

import Foundation

/// Represents stored authentication credentials
/// Stored atomically in Keychain as a single JSON blob
struct SessionCredentials: Codable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let userId: String?
    let expiresAt: Date?

    init(
        accessToken: String,
        refreshToken: String? = nil,
        userId: String? = nil,
        expiresAt: Date? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.userId = userId
        self.expiresAt = expiresAt
    }

    /// Check if credentials appear valid (have a token)
    var isValid: Bool {
        !accessToken.isEmpty
    }

    /// Check if credentials are expired (if expiry is known)
    var isExpired: Bool {
        guard let expiresAt else { return false }
        return Date() >= expiresAt
    }

    /// Create updated credentials preserving existing refresh token if new one not provided
    func updated(
        accessToken: String? = nil,
        refreshToken: String? = nil,
        userId: String? = nil,
        expiresAt: Date? = nil
    ) -> SessionCredentials {
        SessionCredentials(
            accessToken: accessToken ?? self.accessToken,
            refreshToken: refreshToken ?? self.refreshToken,
            userId: userId ?? self.userId,
            expiresAt: expiresAt ?? self.expiresAt
        )
    }
}
