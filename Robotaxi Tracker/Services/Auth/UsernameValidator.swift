//
//  UsernameValidator.swift
//  Robotaxi Tracker
//

import Foundation

/// Validates usernames according to platform rules
struct UsernameValidator {
    static let minLength = 3
    static let maxLength = 30

    /// Pattern: lowercase letters, numbers, and underscores only
    static let pattern = "^[a-z][a-z0-9_]*$"

    /// Reserved usernames that cannot be used
    static let reservedUsernames: Set<String> = [
        "admin", "administrator", "root", "system", "moderator", "mod",
        "support", "help", "info", "contact", "api", "www", "mail",
        "settings", "profile", "account", "user", "users", "login",
        "logout", "signin", "signout", "signup", "register", "auth",
        "oauth", "callback", "webhook", "webhooks", "status", "health",
        "robotaxi", "robotaxitracker", "tesla", "waymo", "cruise",
        "uber", "lyft", "zoox", "autonomous", "self-driving",
        "test", "demo", "example", "null", "undefined", "anonymous"
    ]

    /// Validates a username and returns the result
    static func validate(_ username: String) -> ValidationResult {
        let trimmed = username.trimmingCharacters(in: .whitespaces)
        let lowercased = trimmed.lowercased()

        // Check if empty
        if trimmed.isEmpty {
            return ValidationResult(isValid: false, reason: "Username is required")
        }

        // Check minimum length
        if trimmed.count < minLength {
            return ValidationResult(
                isValid: false,
                reason: "Username must be at least \(minLength) characters"
            )
        }

        // Check maximum length
        if trimmed.count > maxLength {
            return ValidationResult(
                isValid: false,
                reason: "Username must be no more than \(maxLength) characters"
            )
        }

        // Check pattern (lowercase letters, numbers, underscores, must start with letter)
        let regex = try? NSRegularExpression(pattern: pattern)
        let range = NSRange(lowercased.startIndex..., in: lowercased)
        if regex?.firstMatch(in: lowercased, range: range) == nil {
            if lowercased.first?.isNumber == true || lowercased.first == "_" {
                return ValidationResult(
                    isValid: false,
                    reason: "Username must start with a letter"
                )
            }
            return ValidationResult(
                isValid: false,
                reason: "Username can only contain lowercase letters, numbers, and underscores"
            )
        }

        // Check reserved usernames
        if reservedUsernames.contains(lowercased) {
            return ValidationResult(
                isValid: false,
                reason: "This username is reserved"
            )
        }

        return ValidationResult(isValid: true, reason: nil)
    }

    /// Normalizes a username to lowercase
    static func normalize(_ username: String) -> String {
        username.trimmingCharacters(in: .whitespaces).lowercased()
    }
}

// MARK: - Validation Result

struct ValidationResult: Equatable {
    let isValid: Bool
    let reason: String?

    static let valid = ValidationResult(isValid: true, reason: nil)
}
