//
//  AuthState.swift
//  Robotaxi Tracker
//

import Foundation

/// Represents the current authentication state of the app
enum AuthState: Equatable {
    /// Initial state before session check
    case unknown

    /// Actively checking for existing session
    case loading

    /// No valid session exists
    case signedOut

    /// User authenticated but needs to set username (Google/Apple users)
    case needsUsername(User)

    /// Fully authenticated with valid session
    case signedIn(User)

    var isAuthenticated: Bool {
        switch self {
        case .signedIn, .needsUsername:
            return true
        default:
            return false
        }
    }

    var currentUser: User? {
        switch self {
        case .signedIn(let user), .needsUsername(let user):
            return user
        default:
            return nil
        }
    }
}
