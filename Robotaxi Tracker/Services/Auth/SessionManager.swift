//
//  SessionManager.swift
//  Robotaxi Tracker
//

import Foundation
import OSLog

/// Thread-safe session management using Swift actors
/// Handles credential persistence and token refresh
actor SessionManager {
    static let shared = SessionManager()

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "SessionManager")
    private let credentialStore = CredentialStore.shared

    /// Current session credentials (in-memory cache)
    private var cachedCredentials: SessionCredentials?

    private init() {}

    // MARK: - Session Access

    /// Get current access token if available
    var accessToken: String? {
        get async {
            await loadCredentialsIfNeeded()?.accessToken
        }
    }

    /// Check if a session exists
    var hasSession: Bool {
        get async {
            await loadCredentialsIfNeeded() != nil
        }
    }

    /// Get current credentials
    var credentials: SessionCredentials? {
        get async {
            await loadCredentialsIfNeeded()
        }
    }

    // MARK: - Session Lifecycle

    /// Restore session from Keychain on app launch
    /// Returns the validated credentials if session is valid
    func restoreSession() async throws -> SessionCredentials? {
        logger.debug("Restoring session...")

        guard let credentials = await credentialStore.load() else {
            logger.info("No stored session found")
            cachedCredentials = nil
            return nil
        }

        cachedCredentials = credentials
        await setAPIToken(credentials.accessToken)

        // Validate with backend
        do {
            let validatedCredentials = try await validateSession(credentials)
            cachedCredentials = validatedCredentials
            logger.info("Session restored successfully")
            return validatedCredentials
        } catch {
            logger.warning("Session validation failed: \(error.localizedDescription)")
            throw error
        }
    }

    /// Create a new session after successful authentication
    func createSession(
        accessToken: String,
        refreshToken: String?,
        userId: String?
    ) async throws {
        let credentials = SessionCredentials(
            accessToken: accessToken,
            refreshToken: refreshToken,
            userId: userId
        )

        try await credentialStore.save(credentials)
        cachedCredentials = credentials
        await setAPIToken(accessToken)
        logger.info("New session created")
    }

    /// Update existing session with new tokens
    func updateSession(
        accessToken: String? = nil,
        refreshToken: String? = nil
    ) async throws {
        guard let existing = cachedCredentials else {
            throw SessionError.noActiveSession
        }

        let updated = existing.updated(
            accessToken: accessToken,
            refreshToken: refreshToken
        )

        try await credentialStore.save(updated)
        cachedCredentials = updated

        if let newToken = accessToken {
            await setAPIToken(newToken)
        }

        logger.debug("Session updated")
    }

    /// End the current session
    func endSession() async {
        await credentialStore.clear()
        cachedCredentials = nil
        await setAPIToken(nil)
        logger.info("Session ended")
    }

    // MARK: - Token Refresh

    /// Refresh the access token using the refresh token
    func refreshAccessToken() async throws -> String {
        guard let credentials = cachedCredentials,
              let refreshToken = credentials.refreshToken,
              !refreshToken.isEmpty else {
            throw SessionError.noRefreshToken
        }

        logger.debug("Refreshing access token...")

        let response = try await performTokenRefresh(refreshToken: refreshToken)

        guard response.success, let newToken = response.token else {
            throw SessionError.refreshFailed
        }

        // Update stored credentials
        let newRefreshToken = response.refreshToken ?? refreshToken
        try await updateSession(accessToken: newToken, refreshToken: newRefreshToken)

        logger.info("Access token refreshed")
        return newToken
    }

    // MARK: - Private Helpers

    @MainActor
    private func setAPIToken(_ token: String?) {
        APIClient.shared.setAuthToken(token)
    }

    private func loadCredentialsIfNeeded() async -> SessionCredentials? {
        if let cached = cachedCredentials {
            return cached
        }

        let loaded = await credentialStore.load()
        cachedCredentials = loaded
        return loaded
    }

    private func validateSession(_ credentials: SessionCredentials) async throws -> SessionCredentials {
        logger.debug("Validating stored session")

        var request = URLRequest(url: URL(string: "\(AppConfig.apiURL)/api/auth/mobile")!)
        request.httpMethod = "PUT"
        request.setValue("Bearer \(credentials.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Use delegate to preserve Authorization header across redirects
        let delegate = AuthPreservingDelegate(token: credentials.accessToken)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SessionError.invalidResponse
        }

        logger.debug("Session validation response: \(httpResponse.statusCode)")

        switch httpResponse.statusCode {
        case 200:
            let authResponse = try JSONDecoder().decode(MobileAuthResponse.self, from: data)

            if authResponse.success {
                // Update token if backend provided a new one
                if let newToken = authResponse.token {
                    logger.debug("Backend returned refreshed session credentials")
                    let newRefresh = authResponse.refreshToken ?? credentials.refreshToken
                    let updated = credentials.updated(
                        accessToken: newToken,
                        refreshToken: newRefresh
                    )
                    try await credentialStore.save(updated)
                    await setAPIToken(newToken)
                    return updated
                }
                return credentials
            } else {
                logger.warning("Session validation returned success=false")
                throw SessionError.validationFailed
            }

        case 401:
            logger.warning("Session validation returned unauthorized")
            throw SessionError.invalidToken

        default:
            if let errorBody = String(data: data, encoding: .utf8) {
                logger.warning("Session validation \(httpResponse.statusCode): \(errorBody)")
            }
            throw SessionError.validationFailed
        }
    }

    private func performTokenRefresh(refreshToken: String) async throws -> MobileAuthResponse {
        var request = URLRequest(url: URL(string: "\(AppConfig.apiURL)/api/auth/mobile/refresh")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["refreshToken": refreshToken])

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw SessionError.refreshFailed
        }

        return try JSONDecoder().decode(MobileAuthResponse.self, from: data)
    }
}

// MARK: - Auth Preserving Delegate

/// URLSession delegate that preserves Authorization header across redirects
private final class AuthPreservingDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let token: String

    init(token: String) {
        self.token = token
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        var newRequest = request
        newRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        completionHandler(newRequest)
    }
}

// MARK: - Session Errors

enum SessionError: Error, LocalizedError {
    case noActiveSession
    case noRefreshToken
    case refreshFailed
    case invalidToken
    case validationFailed
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .noActiveSession:
            return "No active session"
        case .noRefreshToken:
            return "No refresh token available"
        case .refreshFailed:
            return "Failed to refresh session"
        case .invalidToken:
            return "Session token is invalid"
        case .validationFailed:
            return "Session validation failed"
        case .invalidResponse:
            return "Invalid server response"
        }
    }
}
