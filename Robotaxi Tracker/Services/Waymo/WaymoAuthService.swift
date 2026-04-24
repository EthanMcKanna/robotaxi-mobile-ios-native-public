//
//  WaymoAuthService.swift
//  Robotaxi Tracker
//

import Foundation

enum WaymoAuthError: Error, LocalizedError {
    case invalidAuthURL
    case cancelled
    case oauthFailed(String)
    case missingCode
    case stateMismatch
    case tokenExchangeFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidAuthURL:
            return "Failed to build Waymo auth URL."
        case .cancelled:
            return "Waymo sign-in was cancelled."
        case .oauthFailed(let message):
            return "Waymo sign-in failed: \(message)"
        case .missingCode:
            return "No authorization code received from Google."
        case .stateMismatch:
            return "OAuth state mismatch. Please try again."
        case .tokenExchangeFailed(let message):
            return "Waymo token exchange failed: \(message)"
        }
    }
}

@MainActor
final class WaymoAuthService {
    static let shared = WaymoAuthService()

    private init() {}

    func authenticate() async throws -> WaymoAuthSession {
        throw WaymoAuthError.oauthFailed(
            "Waymo ride sync is not included in the public source distribution."
        )
    }
}
