//
//  WaymoSyncViewModel.swift
//  Robotaxi Tracker
//

import Foundation
import OSLog

enum WaymoSyncStep: Equatable {
    case intro
    case authorizing
    case fetchingRides
    case preview
    case error(String)
}

@Observable
@MainActor
final class WaymoSyncViewModel {
    private(set) var step: WaymoSyncStep = .intro
    private(set) var rides: [WaymoRidePreview] = []
    private(set) var attempts: [WaymoFetchAttempt] = []
    private(set) var fetchedWithMethod: String?
    private(set) var fetchedWithPath: String?
    private(set) var accountEmail: String?
    private(set) var rawDebugDump: String = ""

    private let authService = WaymoAuthService.shared
    private let ridesService = WaymoRidesService.shared
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.RobotaxiTracker", category: "WaymoSync")

    func startSync() async {
        step = .authorizing

        do {
            let authSession = try await authService.authenticate()
            accountEmail = authSession.user?.email

            step = .fetchingRides
            let result = try await ridesService.fetchTripHistory(accessToken: authSession.accessToken)

            rides = result.rides
            attempts = result.attempts
            fetchedWithMethod = result.method
            fetchedWithPath = result.path
            rawDebugDump = result.debugDump

            if rides.isEmpty {
                step = .error("Authenticated, but no rides were parsed from the Waymo response.")
            } else {
                step = .preview
            }
        } catch {
            logger.error("Waymo sync failed: \(error.localizedDescription, privacy: .public)")
            step = .error(error.localizedDescription)
        }
    }

    func reset() {
        step = .intro
        rides = []
        attempts = []
        fetchedWithMethod = nil
        fetchedWithPath = nil
        accountEmail = nil
        rawDebugDump = ""
    }
}
