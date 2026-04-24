//
//  CredentialStore.swift
//  Robotaxi Tracker
//

import Foundation
import Security
import OSLog

/// Secure credential storage using iOS Keychain
/// Follows Apple best practices for Keychain access
actor CredentialStore {
    static let shared = CredentialStore()

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "CredentialStore")
    private let service = "com.example.RobotaxiTracker.auth"
    private let credentialsKey = "session_credentials"

    // Legacy keys from old KeychainService (for migration)
    private let legacyAccessTokenKey = "access_token"
    private let legacyRefreshTokenKey = "refresh_token"
    private let legacyUserIdKey = "user_id"

    private init() {}

    // MARK: - Public API

    /// Save session credentials to Keychain
    func save(_ credentials: SessionCredentials) throws {
        let data = try JSONEncoder().encode(credentials)
        try saveToKeychain(data: data, account: credentialsKey)
        logger.debug("Credentials saved successfully")
    }

    /// Load session credentials from Keychain
    /// Automatically migrates from legacy format if needed
    func load() -> SessionCredentials? {
        // Try new format first
        if let data = loadFromKeychain(account: credentialsKey) {
            do {
                let credentials = try JSONDecoder().decode(SessionCredentials.self, from: data)
                logger.debug("Credentials loaded successfully")
                return credentials
            } catch {
                logger.error("Failed to decode credentials: \(error.localizedDescription)")
            }
        }

        // Try migrating from legacy format
        if let legacyCredentials = migrateLegacyCredentials() {
            return legacyCredentials
        }

        logger.debug("No credentials found in Keychain")
        return nil
    }

    /// Migrate credentials from legacy KeychainService format
    private func migrateLegacyCredentials() -> SessionCredentials? {
        guard let accessTokenData = loadFromKeychain(account: legacyAccessTokenKey),
              let accessToken = String(data: accessTokenData, encoding: .utf8),
              !accessToken.isEmpty else {
            return nil
        }

        logger.info("Migrating legacy credentials to new format")

        let refreshToken: String?
        if let refreshData = loadFromKeychain(account: legacyRefreshTokenKey) {
            refreshToken = String(data: refreshData, encoding: .utf8)
        } else {
            refreshToken = nil
        }

        let userId: String?
        if let userIdData = loadFromKeychain(account: legacyUserIdKey) {
            userId = String(data: userIdData, encoding: .utf8)
        } else {
            userId = nil
        }

        let credentials = SessionCredentials(
            accessToken: accessToken,
            refreshToken: refreshToken,
            userId: userId
        )

        // Save in new format and clean up legacy keys
        do {
            try saveToKeychain(data: try JSONEncoder().encode(credentials), account: credentialsKey)
            deleteFromKeychain(account: legacyAccessTokenKey)
            deleteFromKeychain(account: legacyRefreshTokenKey)
            deleteFromKeychain(account: legacyUserIdKey)
            logger.info("Legacy credentials migrated successfully")
        } catch {
            logger.error("Failed to save migrated credentials: \(error.localizedDescription)")
        }

        return credentials
    }

    /// Delete all stored credentials (including legacy format)
    func clear() {
        deleteFromKeychain(account: credentialsKey)
        // Also clear any legacy keys
        deleteFromKeychain(account: legacyAccessTokenKey)
        deleteFromKeychain(account: legacyRefreshTokenKey)
        deleteFromKeychain(account: legacyUserIdKey)
        logger.debug("Credentials cleared")
    }

    /// Check if credentials exist without loading them
    func hasCredentials() -> Bool {
        loadFromKeychain(account: credentialsKey) != nil
    }

    // MARK: - Keychain Operations

    private func saveToKeychain(data: Data, account: String) throws {
        // Delete existing item first (update pattern)
        deleteFromKeychain(account: account)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(query as CFDictionary, nil)

        guard status == errSecSuccess else {
            logger.error("Keychain save failed: \(self.statusMessage(status))")
            throw CredentialStoreError.saveFailed(status)
        }
    }

    private func loadFromKeychain(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess else {
            if status != errSecItemNotFound {
                logger.warning("Keychain load failed: \(self.statusMessage(status))")
            }
            return nil
        }

        return result as? Data
    }

    private func deleteFromKeychain(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)

        if status != errSecSuccess && status != errSecItemNotFound {
            logger.warning("Keychain delete failed: \(self.statusMessage(status))")
        }
    }

    private func statusMessage(_ status: OSStatus) -> String {
        switch status {
        case errSecSuccess: return "Success"
        case errSecItemNotFound: return "Item not found"
        case errSecDuplicateItem: return "Duplicate item"
        case errSecAuthFailed: return "Authentication failed"
        case errSecInteractionNotAllowed: return "Interaction not allowed (device locked)"
        case -34018: return "Missing Keychain entitlement"
        default: return "Error \(status)"
        }
    }
}

// MARK: - Errors

enum CredentialStoreError: Error, LocalizedError {
    case saveFailed(OSStatus)
    case loadFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let status):
            return "Failed to save credentials (error \(status))"
        case .loadFailed(let status):
            return "Failed to load credentials (error \(status))"
        }
    }
}
