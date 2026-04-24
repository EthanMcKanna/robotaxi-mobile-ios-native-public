//
//  TeslaAuthService.swift
//  Robotaxi Tracker
//

import Foundation
import CommonCrypto
import OSLog
import Security

// MARK: - Tesla Auth Error

enum TeslaAuthError: Error, LocalizedError {
    case authFailed(String)
    case tokenExchangeFailed(String)
    case cancelled
    case networkError(String)
    case invalidCallbackURL
    case noCodeInCallback

    var errorDescription: String? {
        switch self {
        case .authFailed(let message):
            return "Tesla authentication failed: \(message)"
        case .tokenExchangeFailed(let message):
            return "Token exchange failed: \(message)"
        case .cancelled:
            return "Authentication was cancelled"
        case .networkError(let message):
            return "Network error: \(message)"
        case .invalidCallbackURL:
            return "Invalid callback URL received"
        case .noCodeInCallback:
            return "No authorization code found in callback URL"
        }
    }
}

// MARK: - Tesla Auth Service

@Observable
final class TeslaAuthService {
    static let shared = TeslaAuthService()

    // Tesla OAuth constants
    static let authBaseURL = "https://auth.tesla.com/oauth2/v3"
    static let clientId = "ownerapi"
    static let redirectUri = "https://auth.tesla.com/void/callback"
    static let scopes = "openid email offline_access phone"

    // Token state
    private(set) var accessToken: String?
    private(set) var refreshToken: String?
    private var hasLoadedStoredCredentials = false

    // PKCE state for the current auth flow
    private(set) var currentVerifier: String?

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "TeslaAuth")
    private let credentialStore = TeslaCredentialStore.shared

    private init() {}

    // MARK: - Public Methods

    /// Generate PKCE and build the auth URL
    /// Returns the URL to open and stores the verifier internally
    func buildAuthURL() -> URL? {
        let (verifier, challenge) = generatePKCE()
        currentVerifier = verifier

        let state = UUID().uuidString

        var components = URLComponents(string: "\(Self.authBaseURL)/authorize")!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: Self.clientId),
            URLQueryItem(name: "redirect_uri", value: Self.redirectUri),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]

        return components.url
    }

    /// Extract the authorization code from a callback URL
    func extractCode(from url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            return nil
        }
        return code
    }

    /// Check if a URL is the Tesla void callback
    func isCallbackURL(_ url: URL) -> Bool {
        return url.absoluteString.hasPrefix(Self.redirectUri)
    }

    /// Returns a persisted access token if one exists.
    func currentAccessToken() async -> String? {
        await loadStoredTokensIfNeeded()
        return accessToken
    }

    /// Returns whether a persisted Tesla session is available.
    func hasStoredCredentials() async -> Bool {
        await loadStoredTokensIfNeeded()
        return accessToken != nil
    }

    /// Exchange the authorization code for tokens
    func exchangeCodeForToken(code: String) async throws -> String {
        guard let verifier = currentVerifier else {
            throw TeslaAuthError.authFailed("No PKCE verifier found. Please start the auth flow again.")
        }

        let tokens = try await performTokenExchange(code: code, verifier: verifier)

        accessToken = tokens.accessToken
        refreshToken = tokens.refreshToken
        hasLoadedStoredCredentials = true
        currentVerifier = nil // Clear after successful exchange
        await persistTokens()

        logger.info("Tesla token exchange successful")
        return tokens.accessToken
    }

    /// Refresh the access token using the refresh token
    func refreshAccessToken() async throws -> String {
        await loadStoredTokensIfNeeded()

        guard let refreshToken = refreshToken else {
            throw TeslaAuthError.authFailed("No refresh token available")
        }

        let url = URL(string: "\(AppConfig.apiURL)/api/tesla/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParams = [
            "grant_type": "refresh_token",
            "client_id": Self.clientId,
            "refresh_token": refreshToken
        ]

        request.httpBody = bodyParams
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw TeslaAuthError.tokenExchangeFailed("Token refresh failed")
        }

        let tokenResponse = try JSONDecoder().decode(TeslaTokenResponse.self, from: data)
        self.accessToken = tokenResponse.accessToken
        if let newRefreshToken = tokenResponse.refreshToken {
            self.refreshToken = newRefreshToken
        }
        await persistTokens()

        return tokenResponse.accessToken
    }

    /// Cancel only the current OAuth flow, preserving stored credentials.
    func cancelAuthFlow() {
        currentVerifier = nil
    }

    /// Clear stored tokens and PKCE state
    func clearTokens() async {
        accessToken = nil
        refreshToken = nil
        currentVerifier = nil
        hasLoadedStoredCredentials = true
        await credentialStore.clear()
        logger.debug("Tesla tokens cleared")
    }

    // MARK: - Private Methods

    private func generatePKCE() -> (verifier: String, challenge: String) {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)

        let verifier = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        guard let data = verifier.data(using: .utf8) else {
            return (verifier, verifier)
        }

        var hash = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_SHA256(buffer.baseAddress, CC_LONG(buffer.count), &hash)
        }

        let challenge = Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        return (verifier, challenge)
    }

    private func performTokenExchange(code: String, verifier: String) async throws -> TeslaTokenResponse {
        let url = URL(string: "\(AppConfig.apiURL)/api/tesla/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParams = [
            "grant_type": "authorization_code",
            "client_id": Self.clientId,
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": Self.redirectUri
        ]

        request.httpBody = bodyParams
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw TeslaAuthError.networkError("Invalid response")
        }

        guard httpResponse.statusCode == 200 else {
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            logger.error("Token exchange failed: \(errorMessage)")
            throw TeslaAuthError.tokenExchangeFailed("HTTP \(httpResponse.statusCode): \(errorMessage)")
        }

        return try JSONDecoder().decode(TeslaTokenResponse.self, from: data)
    }

    private func loadStoredTokensIfNeeded() async {
        guard !hasLoadedStoredCredentials else { return }
        hasLoadedStoredCredentials = true

        guard let stored = await credentialStore.load() else { return }
        accessToken = stored.accessToken
        refreshToken = stored.refreshToken
        logger.info("Loaded persisted Tesla credentials")
    }

    private func persistTokens() async {
        guard let accessToken else { return }
        let credentials = TeslaOAuthCredentials(
            accessToken: accessToken,
            refreshToken: refreshToken
        )

        do {
            try await credentialStore.save(credentials)
        } catch {
            logger.error("Failed to save Tesla credentials: \(error.localizedDescription)")
        }
    }
}

// MARK: - Tesla Credential Storage

private struct TeslaOAuthCredentials: Codable {
    let accessToken: String
    let refreshToken: String?
}

private actor TeslaCredentialStore {
    static let shared = TeslaCredentialStore()

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "TeslaCredentialStore")
    private let service = "com.example.RobotaxiTracker.tesla.auth"
    private let credentialsKey = "oauth_credentials"

    private init() {}

    func save(_ credentials: TeslaOAuthCredentials) throws {
        let data = try JSONEncoder().encode(credentials)
        try saveToKeychain(data: data, account: credentialsKey)
    }

    func load() -> TeslaOAuthCredentials? {
        guard let data = loadFromKeychain(account: credentialsKey) else {
            return nil
        }

        do {
            return try JSONDecoder().decode(TeslaOAuthCredentials.self, from: data)
        } catch {
            logger.error("Failed to decode stored Tesla credentials: \(error.localizedDescription)")
            deleteFromKeychain(account: credentialsKey)
            return nil
        }
    }

    func clear() {
        deleteFromKeychain(account: credentialsKey)
    }

    private func saveToKeychain(data: Data, account: String) throws {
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
            throw TeslaCredentialStoreError.saveFailed(status)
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
                logger.warning("Keychain load failed with status \(status)")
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
            logger.warning("Keychain delete failed with status \(status)")
        }
    }
}

private enum TeslaCredentialStoreError: Error, LocalizedError {
    case saveFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let status):
            return "Failed to save Tesla credentials (error \(status))"
        }
    }
}

// MARK: - Tesla Auto Sync

@MainActor
final class TeslaAutoSyncService {
    static let shared = TeslaAutoSyncService()

    enum SyncOutcome {
        case synced(imported: Int, skipped: Int)
        case noRides
        case skipped(String)
        case failed(String)
    }

    private enum TriggerReason: String {
        case appActive = "app_active"
        case foregroundInterval = "foreground_interval"
        case manual = "manual"
    }

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker",
        category: "TeslaAutoSync"
    )
    private let authService = TeslaAuthService.shared
    private let ridesService = TeslaRidesService.shared
    private let apiClient = APIClient.shared
    private let sessionManager = SessionManager.shared

    private let minimumSyncInterval: TimeInterval = 60 * 60 // 1 hour
    private let foregroundSyncInterval: TimeInterval = 30 * 60 // 30 minutes

    private var periodicTask: Task<Void, Never>?
    private var isSyncInProgress = false

    private init() {}

    func handleAppDidBecomeActive() async {
        guard LocalPreferences.teslaAutoSyncEnabled() else {
            stopPeriodicSyncLoop()
            return
        }

        startPeriodicSyncLoopIfNeeded()
        _ = await performSyncIfNeeded(force: false, reason: .appActive)
    }

    func handleAppDidEnterBackground() {
        stopPeriodicSyncLoop()
    }

    func handleAutoSyncPreferenceChanged(isEnabled: Bool) async {
        if isEnabled {
            await handleAppDidBecomeActive()
        } else {
            stopPeriodicSyncLoop()
        }
    }

    func triggerManualSync() async -> SyncOutcome {
        await performSyncIfNeeded(force: true, reason: .manual)
    }

    private func startPeriodicSyncLoopIfNeeded() {
        guard periodicTask == nil else { return }

        periodicTask = Task { [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                let sleepNanos = UInt64(self.foregroundSyncInterval * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanos)

                if Task.isCancelled {
                    break
                }

                _ = await self.performSyncIfNeeded(force: false, reason: .foregroundInterval)
            }
        }
    }

    private func stopPeriodicSyncLoop() {
        periodicTask?.cancel()
        periodicTask = nil
    }

    private func performSyncIfNeeded(force: Bool, reason: TriggerReason) async -> SyncOutcome {
        if !force {
            guard LocalPreferences.teslaAutoSyncEnabled() else {
                return .skipped("Automatic sync disabled")
            }
        }

        let hasSession = await sessionManager.hasSession
        guard hasSession else {
            return .skipped("User is signed out")
        }

        let hasTeslaCredentials = await authService.hasStoredCredentials()
        guard hasTeslaCredentials else {
            return .skipped("Tesla account not connected")
        }

        if !force,
           let lastSync = LocalPreferences.teslaLastSyncDate(),
           Date().timeIntervalSince(lastSync) < minimumSyncInterval {
            return .skipped("Sync ran recently")
        }

        guard !isSyncInProgress else {
            return .skipped("Sync already in progress")
        }

        isSyncInProgress = true
        defer { isSyncInProgress = false }

        do {
            let result = try await syncTeslaRides()
            LocalPreferences.setTeslaLastSyncDate(Date())

            logger.info(
                "Tesla sync (\(reason.rawValue, privacy: .public)) imported \(result.importedCount) and skipped \(result.skippedCount)"
            )

            return .synced(imported: result.importedCount, skipped: result.skippedCount)
        } catch TeslaRidesError.noRidesFound {
            LocalPreferences.setTeslaLastSyncDate(Date())
            logger.info("Tesla sync (\(reason.rawValue, privacy: .public)) found no rides")
            return .noRides
        } catch {
            logger.error("Tesla sync failed: \(error.localizedDescription)")
            return .failed(error.localizedDescription)
        }
    }

    private func syncTeslaRides() async throws -> TeslaImportResult {
        guard let accessToken = await authService.currentAccessToken() else {
            throw TeslaAuthError.authFailed("No Tesla access token available")
        }

        do {
            let rides = try await ridesService.fetchAllRides(accessToken: accessToken)
            return try await apiClient.importTeslaTrips(rides)
        } catch TeslaRidesError.tokenExpired {
            do {
                let refreshedToken = try await authService.refreshAccessToken()
                let rides = try await ridesService.fetchAllRides(accessToken: refreshedToken)
                return try await apiClient.importTeslaTrips(rides)
            } catch {
                await authService.clearTokens()
                throw error
            }
        }
    }
}
