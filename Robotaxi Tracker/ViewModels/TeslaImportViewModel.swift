//
//  TeslaImportViewModel.swift
//  Robotaxi Tracker
//

import Foundation
import OSLog

// MARK: - Tesla Import Step

enum TeslaImportStep: Equatable {
    case intro
    case webAuth(URL)  // Show web view with the auth URL
    case exchangingToken
    case fetchingRides
    case preview
    case importing
    case success(TeslaImportResult)
    case error(String)

    static func == (lhs: TeslaImportStep, rhs: TeslaImportStep) -> Bool {
        switch (lhs, rhs) {
        case (.intro, .intro),
             (.exchangingToken, .exchangingToken),
             (.fetchingRides, .fetchingRides),
             (.preview, .preview),
             (.importing, .importing):
            return true
        case (.webAuth(let lhsURL), .webAuth(let rhsURL)):
            return lhsURL == rhsURL
        case (.success(let lhsResult), .success(let rhsResult)):
            return lhsResult.importedCount == rhsResult.importedCount
        case (.error(let lhsMsg), .error(let rhsMsg)):
            return lhsMsg == rhsMsg
        default:
            return false
        }
    }
}

// MARK: - Tesla Import View Model

@Observable
final class TeslaImportViewModel {
    // State
    private(set) var step: TeslaImportStep = .intro
    private(set) var rides: [TeslaRide] = []
    private(set) var stats: TeslaImportStats?
    private(set) var importResult: TeslaImportResult?

    // Services
    private let authService = TeslaAuthService.shared
    private let ridesService = TeslaRidesService.shared
    private let apiClient = APIClient.shared
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "TeslaImport")

    // MARK: - Actions

    /// Start sync using persisted credentials when available, otherwise prompt auth.
    @MainActor
    func startSync() async {
        if let storedAccessToken = await authService.currentAccessToken() {
            logger.debug("Using stored Tesla credentials for ride sync")
            await fetchRides(accessToken: storedAccessToken)
        } else {
            presentAuthFlow()
        }
    }

    @MainActor
    private func presentAuthFlow() {
        guard let authURL = authService.buildAuthURL() else {
            step = .error("Failed to build Tesla authentication URL")
            return
        }
        logger.debug("Starting Tesla auth flow")
        step = .webAuth(authURL)
    }

    /// Called when the web view captures the callback with an auth code
    @MainActor
    func handleAuthCode(_ code: String) async {
        step = .exchangingToken

        do {
            let accessToken = try await authService.exchangeCodeForToken(code: code)
            await fetchRides(accessToken: accessToken)
        } catch {
            logger.error("Token exchange failed: \(error.localizedDescription)")
            step = .error(error.localizedDescription)
        }
    }

    /// Called when user cancels the web auth
    @MainActor
    func cancelAuth() {
        logger.info("Tesla auth cancelled by user")
        authService.cancelAuthFlow()
        step = .intro
    }

    @MainActor
    private func fetchRides(accessToken: String) async {
        step = .fetchingRides

        do {
            let fetchedRides = try await ridesService.fetchAllRides(accessToken: accessToken)

            if fetchedRides.isEmpty {
                step = .error("No robotaxi rides found in your Tesla account.")
                return
            }

            rides = fetchedRides
            stats = ridesService.calculateStats(from: fetchedRides)
            step = .preview

            logger.info("Fetched \(fetchedRides.count) Tesla rides")
        } catch TeslaRidesError.tokenExpired {
            // Try to refresh token
            logger.info("Token expired, attempting refresh")
            do {
                let newToken = try await authService.refreshAccessToken()
                await fetchRides(accessToken: newToken)
                return
            } catch {
                logger.error("Token refresh failed: \(error.localizedDescription)")
                await authService.clearTokens()
                presentAuthFlow()
            }
        } catch TeslaRidesError.noRidesFound {
            step = .error("No robotaxi rides found in your Tesla account. Make sure you've taken at least one ride with Tesla's robotaxi service.")
        } catch {
            logger.error("Fetch rides failed: \(error.localizedDescription)")
            step = .error("Failed to fetch ride history: \(error.localizedDescription)")
        }
    }

    @MainActor
    func confirmImport() async {
        let hasSession = await SessionManager.shared.hasSession
        guard hasSession else {
            step = .error("Please sign in to import trips.")
            return
        }

        step = .importing

        do {
            let result = try await apiClient.importTeslaTrips(rides)
            importResult = result

            if result.isSuccess {
                step = .success(result)
                logger.info("Imported \(result.importedCount) Tesla trips")
            } else {
                step = .error(result.error ?? "Import failed")
            }
        } catch let apiError as APIError {
            logger.error("Import failed: \(apiError.localizedDescription)")
            switch apiError {
            case .unauthorized:
                step = .error("Session expired. Please sign in again.")
            default:
                step = .error("Failed to import trips: \(apiError.localizedDescription)")
            }
        } catch {
            logger.error("Import failed: \(error.localizedDescription)")
            step = .error("Failed to import trips: \(error.localizedDescription)")
        }
    }

    func reset() {
        step = .intro
        rides = []
        stats = nil
        importResult = nil
    }

    @MainActor
    func hasConnectedTeslaAccount() async -> Bool {
        await authService.hasStoredCredentials()
    }

    @MainActor
    func disconnectTeslaAccount() async {
        await authService.clearTokens()
        LocalPreferences.setTeslaLastSyncDate(nil)
        reset()
    }
}
