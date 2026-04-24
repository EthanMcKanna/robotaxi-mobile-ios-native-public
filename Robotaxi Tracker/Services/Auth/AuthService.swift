//
//  AuthService.swift
//  Robotaxi Tracker
//

import SwiftUI
import AuthenticationServices
import CommonCrypto
import OSLog

/// Main authentication service managing app-wide auth state
@Observable
final class AuthService {
    static let shared = AuthService()

    // MARK: - Published State

    private(set) var state: AuthState = .unknown
    private(set) var isLoading = false
    private(set) var error: AuthError?

    // MARK: - Dependencies

    private let session = SessionManager.shared
    private let apiClient = APIClient.shared
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "AuthService")

    private init() {}

    // MARK: - Current User

    var currentUser: User? {
        state.currentUser
    }

    var isAuthenticated: Bool {
        state.isAuthenticated
    }

    // MARK: - Session Initialization

    /// Initialize auth service and restore existing session
    @MainActor
    func initialize() async {
        state = .loading
        logger.debug("Initializing auth service...")

        do {
            guard try await session.restoreSession() != nil else {
                state = .signedOut
                return
            }

            // Session restored, fetch user data
            let user = try await fetchCurrentUser()
            updateStateWithUser(user)
            logger.info("Session initialized successfully")

        } catch SessionError.invalidToken {
            logger.info("Stored token is invalid, signing out")
            await session.endSession()
            state = .signedOut

        } catch {
            logger.warning("Session restore failed: \(error.localizedDescription)")
            // Try to fetch user anyway if we have a token
            if await session.hasSession {
                await restoreSessionOptimistically()
            } else {
                state = .signedOut
            }
        }
    }

    /// Attempt to use existing token without validation (network issues)
    @MainActor
    private func restoreSessionOptimistically() async {
        do {
            let user = try await fetchCurrentUser()
            updateStateWithUser(user)
            logger.info("Session restored optimistically")
        } catch {
            logger.error("Optimistic restore failed: \(error.localizedDescription)")
            self.error = AuthError.networkError("Unable to verify session. Check your internet connection.")
            state = .signedOut
        }
    }

    @MainActor
    private func updateStateWithUser(_ user: User) {
        if user.username == nil || user.username?.isEmpty == true {
            state = .needsUsername(user)
        } else {
            state = .signedIn(user)
        }
        error = nil
    }

    // MARK: - OAuth Sign In

    /// Sign in with Twitter/X OAuth
    @MainActor
    func signInWithTwitter() async throws {
        isLoading = true
        error = nil
        defer { isLoading = false }

        let (verifier, challenge) = generatePKCE()
        let state = UUID().uuidString
        let redirectUri = "\(AppConfig.oauthCallbackScheme)://auth/callback"

        var components = URLComponents(string: "https://twitter.com/i/oauth2/authorize")!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: AppConfig.twitterClientId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "scope", value: "users.read tweet.read offline.access"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]

        guard let authURL = components.url else {
            throw AuthError.oauthFailed("Failed to build auth URL")
        }

        let callbackURL = try await performWebAuth(url: authURL, callbackScheme: AppConfig.oauthCallbackScheme)
        let code = try extractAuthCode(from: callbackURL)
        let accessToken = try await exchangeTwitterCode(code: code, verifier: verifier, redirectUri: redirectUri)
        let response = try await authenticateWithBackend(provider: "twitter", token: accessToken)

        await handleAuthResponse(response)
    }

    /// Sign in with Google OAuth
    @MainActor
    func signInWithGoogle() async throws {
        isLoading = true
        error = nil
        defer { isLoading = false }

        let (verifier, challenge) = generatePKCE()
        let state = UUID().uuidString
        let redirectUri = "\(AppConfig.googleCallbackScheme):/"

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: AppConfig.googleClientId),
            URLQueryItem(name: "redirect_uri", value: redirectUri),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]

        guard let authURL = components.url else {
            throw AuthError.oauthFailed("Failed to build Google auth URL")
        }

        let callbackURL = try await performWebAuth(url: authURL, callbackScheme: AppConfig.googleCallbackScheme)
        let code = try extractAuthCode(from: callbackURL)
        let idToken = try await exchangeGoogleCode(code: code, verifier: verifier, redirectUri: redirectUri)
        let response = try await authenticateWithBackend(provider: "google", token: idToken)

        await handleAuthResponse(response)
    }

    /// Sign in with Apple
    @MainActor
    func signInWithApple(credential: ASAuthorizationAppleIDCredential) async throws {
        isLoading = true
        error = nil
        defer { isLoading = false }

        guard let identityToken = credential.identityToken,
              let tokenString = String(data: identityToken, encoding: .utf8) else {
            throw AuthError.appleSignInFailed("No identity token received")
        }

        var userInfo: [String: String] = [:]
        if let email = credential.email {
            userInfo["email"] = email
        }
        if let fullName = credential.fullName {
            let name = [fullName.givenName, fullName.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            if !name.isEmpty {
                userInfo["displayName"] = name
            }
        }

        let response = try await authenticateWithBackend(
            provider: "apple",
            token: tokenString,
            userInfo: userInfo.isEmpty ? nil : userInfo
        )

        await handleAuthResponse(response)
    }

    // MARK: - Sign Out

    @MainActor
    func signOut() async throws {
        isLoading = true
        defer { isLoading = false }

        await session.endSession()
        CacheService.shared.clearAll()
        state = .signedOut
        error = nil
        logger.info("User signed out")
    }

    // MARK: - Account Deletion

    @MainActor
    func deleteAccount() async throws {
        guard isAuthenticated else {
            throw AuthError.notAuthenticated
        }

        isLoading = true
        defer { isLoading = false }

        do {
            // Call the account deletion API
            let _: AccountDeleteResponse = try await apiClient.request(
                endpoint: AppConfig.Endpoints.accountDelete,
                method: .delete
            )

            // Clear local session and cache
            await session.endSession()
            CacheService.shared.clearAll()
            state = .signedOut
            error = nil
            logger.info("Account deleted successfully")
        } catch let apiError as APIError {
            logger.error("Account deletion failed: \(apiError.localizedDescription)")
            throw AuthError.accountDeletionFailed(apiError.localizedDescription)
        } catch {
            logger.error("Account deletion failed: \(error.localizedDescription)")
            throw AuthError.accountDeletionFailed(error.localizedDescription)
        }
    }

    // MARK: - Username Setup

    @MainActor
    func setUsername(_ username: String, displayName: String? = nil) async throws {
        guard case .needsUsername(let user) = state else {
            throw AuthError.invalidState("Not in username setup state")
        }

        isLoading = true
        defer { isLoading = false }

        let validation = UsernameValidator.validate(username)
        guard validation.isValid else {
            throw AuthError.validationFailed(validation.reason ?? "Invalid username")
        }

        let availability: UsernameAvailability = try await apiClient.get(
            AppConfig.Endpoints.usernameCheck,
            queryItems: [URLQueryItem(name: "username", value: username)]
        )

        guard availability.available else {
            throw AuthError.usernameTaken(availability.reason ?? "Username is not available")
        }

        var updates = UserSettingsUpdate()
        updates.username = UsernameValidator.normalize(username)
        if let displayName = displayName, !displayName.isEmpty {
            updates.displayName = displayName
        }

        let response: UserSettingsResponse = try await apiClient.request(
            endpoint: AppConfig.Endpoints.settings,
            method: .patch,
            body: updates
        )

        let updatedUser = user.withSettings(response.user)
        state = .signedIn(updatedUser)
        error = nil
    }

    // MARK: - Settings Update

    @MainActor
    func updateSettings(_ updates: UserSettingsUpdate) async throws -> User {
        guard let currentUser = currentUser else {
            throw AuthError.notAuthenticated
        }

        isLoading = true
        defer { isLoading = false }

        let response: UserSettingsResponse = try await apiClient.request(
            endpoint: AppConfig.Endpoints.settings,
            method: .patch,
            body: updates
        )

        let updatedUser = currentUser.withSettings(response.user)
        state = .signedIn(updatedUser)
        error = nil

        return updatedUser
    }

    // MARK: - Deep Link Handling

    @MainActor
    func handleDeepLink(_ url: URL) async {
        logger.debug("Received deep link for scheme: \(url.scheme ?? "unknown")")
    }

    // MARK: - Private Helpers

    private func fetchCurrentUser() async throws -> User {
        // Get userId from session credentials
        guard let credentials = await session.credentials,
              let userId = credentials.userId else {
            // Fall back to API if no userId in session
            let response: UserSettingsResponse = try await apiClient.get(AppConfig.Endpoints.settings)
            return User(from: response.user)
        }

        // Fetch directly from Convex (public read access)
        let settings = try await ConvexUserService.shared.fetchUserSettings(userId: userId)
        return User(from: settings)
    }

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

    @MainActor
    private func performWebAuth(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackScheme
            ) { callbackURL, error in
                if let error = error {
                    if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                        continuation.resume(throwing: AuthError.oauthFailed("Sign in was cancelled"))
                    } else {
                        continuation.resume(throwing: AuthError.oauthFailed(error.localizedDescription))
                    }
                    return
                }

                guard let callbackURL = callbackURL else {
                    continuation.resume(throwing: AuthError.oauthFailed("No callback URL received"))
                    return
                }

                continuation.resume(returning: callbackURL)
            }

            session.presentationContextProvider = WebAuthContextProvider.shared
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }
    }

    private func extractAuthCode(from url: URL) throws -> String {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            if let error = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "error" })?.value {
                throw AuthError.oauthFailed("Auth failed: \(error)")
            }
            throw AuthError.oauthFailed("Failed to get authorization code")
        }
        return code
    }

    private func exchangeTwitterCode(code: String, verifier: String, redirectUri: String) async throws -> String {
        var request = URLRequest(url: URL(string: "\(AppConfig.apiURL)/api/auth/mobile/twitter")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "code": code,
            "codeVerifier": verifier,
            "redirectUri": redirectUri
        ])

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            let errorMessage = extractErrorMessage(from: data) ?? "Twitter auth failed"
            throw AuthError.oauthFailed(errorMessage)
        }

        let tokenResponse = try JSONDecoder().decode(TwitterTokenResponse.self, from: data)
        return tokenResponse.accessToken
    }

    private func exchangeGoogleCode(code: String, verifier: String, redirectUri: String) async throws -> String {
        var request = URLRequest(url: URL(string: "\(AppConfig.apiURL)/api/auth/mobile/google")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "code": code,
            "codeVerifier": verifier,
            "redirectUri": redirectUri
        ])

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            let errorMessage = extractErrorMessage(from: data) ?? "Google auth failed"
            throw AuthError.oauthFailed(errorMessage)
        }

        let tokenResponse = try JSONDecoder().decode(GoogleTokenResponse.self, from: data)
        return tokenResponse.idToken
    }

    private func authenticateWithBackend(
        provider: String,
        token: String,
        userInfo: [String: String]? = nil
    ) async throws -> MobileAuthResponse {
        var body: [String: Any] = [
            "provider": provider,
            "idToken": token,
        ]

        if let userInfo = userInfo {
            body["userInfo"] = userInfo
        }

        var request = URLRequest(url: URL(string: "\(AppConfig.apiURL)/api/auth/mobile")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            if let errorResponse = try? JSONDecoder().decode(MobileAuthResponse.self, from: data) {
                throw AuthError.oauthFailed(errorResponse.error ?? "Authentication failed")
            }
            throw AuthError.networkError("Authentication failed")
        }

        return try JSONDecoder().decode(MobileAuthResponse.self, from: data)
    }

    @MainActor
    private func handleAuthResponse(_ response: MobileAuthResponse) async {
        guard response.success, let token = response.token, let userData = response.user else {
            error = AuthError.oauthFailed(response.error ?? "Authentication failed")
            state = .signedOut
            return
        }

        do {
            try await session.createSession(
                accessToken: token,
                refreshToken: response.refreshToken,
                userId: userData.id
            )
        } catch {
            logger.error("Failed to save session: \(error.localizedDescription)")
            self.error = AuthError.networkError("Failed to save credentials. You may need to sign in again after restarting the app.")
        }

        let user = User(from: userData)

        if userData.needsUsername {
            state = .needsUsername(user)
        } else {
            state = .signedIn(user)
        }

        error = nil
    }

    private func extractErrorMessage(from data: Data) -> String? {
        struct ErrorResponse: Codable {
            let error: String?
            let details: String?
        }
        if let response = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
            return response.details ?? response.error
        }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Response Types

private struct TwitterTokenResponse: Codable {
    let accessToken: String
    let refreshToken: String?
}

private struct GoogleTokenResponse: Codable {
    let idToken: String
}

private struct AccountDeleteResponse: Codable {
    let success: Bool
    let message: String?
}

// MARK: - Auth Error

enum AuthError: Error, LocalizedError {
    case oauthFailed(String)
    case appleSignInFailed(String)
    case signOutFailed(String)
    case notAuthenticated
    case invalidState(String)
    case validationFailed(String)
    case usernameTaken(String)
    case networkError(String)
    case accountDeletionFailed(String)

    var errorDescription: String? {
        switch self {
        case .oauthFailed(let message):
            return "Sign in failed: \(message)"
        case .appleSignInFailed(let message):
            return "Apple Sign In failed: \(message)"
        case .signOutFailed(let message):
            return "Sign out failed: \(message)"
        case .notAuthenticated:
            return "You must be signed in to perform this action"
        case .invalidState(let message):
            return "Invalid auth state: \(message)"
        case .validationFailed(let message):
            return message
        case .usernameTaken(let message):
            return message
        case .networkError(let message):
            return "Network error: \(message)"
        case .accountDeletionFailed(let message):
            return "Account deletion failed: \(message)"
        }
    }
}

// MARK: - Web Auth Context Provider

final class WebAuthContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WebAuthContextProvider()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        guard let windowScene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            preconditionFailure("No UIWindowScene available for web authentication presentation")
        }
        return windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first ?? UIWindow(windowScene: windowScene)
    }
}

// MARK: - User Extensions

private extension User {
    init(from settings: UserSettings) {
        self.init(
            id: settings.id,
            username: settings.username,
            displayName: settings.displayName,
            email: nil,
            avatarUrl: settings.avatarUrl,
            avatarSource: settings.avatarSource,
            bio: settings.bio,
            twitterId: settings.authProvider == .twitter ? settings.id : nil,
            twitterUsername: settings.twitterUsername,
            googleId: settings.authProvider == .google ? settings.id : nil,
            appleId: settings.authProvider == .apple ? settings.id : nil,
            distanceUnits: settings.distanceUnits,
            authProvider: settings.authProvider,
            role: settings.role,
            profileVisible: settings.profileVisible,
            createdAt: nil
        )
    }

    init(from userData: MobileAuthUser) {
        self.init(
            id: userData.id,
            username: userData.username,
            displayName: userData.displayName,
            email: userData.email,
            avatarUrl: userData.avatarUrl,
            avatarSource: userData.avatarSource == "auth" ? .auth : AvatarSource.none,
            bio: nil,
            twitterId: userData.authProvider == "twitter" ? userData.id : nil,
            twitterUsername: userData.twitterUsername,
            googleId: userData.authProvider == "google" ? userData.id : nil,
            appleId: userData.authProvider == "apple" ? userData.id : nil,
            distanceUnits: userData.distanceUnits.flatMap { DistanceUnit(rawValue: $0) },
            authProvider: AuthProvider(rawValue: userData.authProvider),
            role: userData.role,
            profileVisible: userData.profileVisible,
            createdAt: nil
        )
    }

    func withSettings(_ settings: UserSettings) -> User {
        User(
            id: id,
            username: settings.username,
            displayName: settings.displayName,
            email: email,
            avatarUrl: settings.avatarUrl,
            avatarSource: settings.avatarSource,
            bio: settings.bio,
            twitterId: twitterId,
            twitterUsername: settings.twitterUsername,
            googleId: googleId,
            appleId: appleId,
            distanceUnits: settings.distanceUnits,
            authProvider: authProvider,
            role: settings.role,
            profileVisible: settings.profileVisible,
            createdAt: createdAt
        )
    }
}
