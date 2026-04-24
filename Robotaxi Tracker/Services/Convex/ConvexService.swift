//
//  ConvexService.swift
//  Robotaxi Tracker
//

import Combine
import ConvexMobile
import Foundation

enum ConvexProfileError: LocalizedError {
    case notFound
    case privateProfile

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "This profile is private or doesn't exist."
        case .privateProfile:
            return "This profile is private."
        }
    }
}

final class ConvexService: @unchecked Sendable {
    static let shared = ConvexService()

    private let client: ConvexClient
    private var cancellables = Set<AnyCancellable>()
    private let cancellablesLock = NSLock()

    private init() {
        client = ConvexClient(deploymentUrl: AppConfig.convexURL)
    }

    // MARK: - Core Query

    func query<T: Decodable>(
        _ name: String,
        args: [String: ConvexEncodable?]? = nil
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            var didResume = false
            var token: AnyCancellable?

            let resumeOnce: (Result<T, Error>) -> Void = { result in
                guard !didResume else { return }
                didResume = true
                continuation.resume(with: result)
            }

            token = client
                .subscribe(to: name, with: args, yielding: T.self)
                .first()
                .sink { [weak self] completion in
                    if let token {
                        self?.removeCancellable(token)
                    }
                    if case .failure(let error) = completion {
                        resumeOnce(.failure(error))
                    }
                } receiveValue: { [weak self] value in
                    if let token {
                        self?.removeCancellable(token)
                    }
                    resumeOnce(.success(value))
                }

            if let token {
                storeCancellable(token)
            }
        }
    }

    private func storeCancellable(_ cancellable: AnyCancellable) {
        cancellablesLock.lock()
        cancellables.insert(cancellable)
        cancellablesLock.unlock()
    }

    private func removeCancellable(_ cancellable: AnyCancellable) {
        cancellablesLock.lock()
        cancellables.remove(cancellable)
        cancellablesLock.unlock()
    }

    // MARK: - Data Fetchers

    func fetchServiceAreas(provider: VehicleProvider? = nil) async throws -> [ServiceArea] {
        let args = buildArgs([
            "provider": provider?.rawValue
        ])
        return try await query("queries/serviceAreas:list", args: args)
    }

    func fetchVehicles(
        provider: VehicleProvider? = nil,
        limit: Int? = nil,
        includeTestVehicles: Bool = true
    ) async throws -> [Vehicle] {
        let args = buildArgs([
            "provider": provider?.rawValue,
            "limit": convexNumber(limit),
            "includeTestVehicles": includeTestVehicles
        ])
        return try await query("queries/vehicles:list", args: args)
    }

    func fetchVehicle(id: String) async throws -> Vehicle? {
        let args = buildArgs([
            "id": id
        ])
        return try await query("queries/vehicles:getById", args: args)
    }

    func fetchVehicleByPlate(
        plateNumber: String,
        provider: VehicleProvider? = nil
    ) async throws -> Vehicle? {
        if let provider {
            let args = buildArgs([
                "plateNumber": plateNumber,
                "provider": provider.rawValue
            ])
            return try await query("queries/vehicles:getByPlate", args: args)
        }

        let args = buildArgs([
            "plateNumber": plateNumber
        ])
        return try await query("queries/vehicles:getByPlateExact", args: args)
    }

    func fetchVehicleTimeline(plateNumber: String) async throws -> VehicleTimelineResponse? {
        let args = buildArgs([
            "plateNumber": plateNumber
        ])
        return try await query("queries/vehicles:getVehicleTimeline", args: args)
    }

    func fetchCybercabsByRegion() async throws -> CybercabResponse {
        try await query("queries/vehicles:getCybercabsByRegion", args: nil)
    }

    func fetchTrips(
        limit: Int? = nil,
        offset: Int? = nil,
        serviceAreaId: String? = nil
    ) async throws -> [Trip] {
        let args = buildArgs([
            "limit": convexNumber(limit),
            "offset": convexNumber(offset),
            "serviceAreaId": serviceAreaId
        ])
        let response: ConvexTripsResponse = try await query("queries/trips:list", args: args)
        return response.trips
    }

    func fetchWaitTimesAggregated(areaSlug: String? = nil) async throws -> WaitTimeUnifiedResponse {
        let args = buildArgs([
            "area": areaSlug
        ])
        return try await query("queries/waitTimes:getAggregated", args: args)
    }

    func fetchWaitTimePoints(serviceAreaSlug: String) async throws -> WaitTimePointsResponse {
        let args = buildArgs([
            "serviceArea": serviceAreaSlug
        ])
        return try await query("queries/waitTimes:getLatestPoints", args: args)
    }

    func fetchWaitTimeRawData(
        serviceAreaSlug: String,
        startMs: Double,
        endMs: Double? = nil,
        limit: Int? = nil,
        pointLabel: String? = nil
    ) async throws -> [WaitTimeRawRow] {
        let args = buildArgs([
            "serviceArea": serviceAreaSlug,
            "start": startMs,
            "end": endMs,
            "limit": convexNumber(limit),
            "pointLabel": pointLabel
        ])
        return try await query("queries/waitTimes:getRawData", args: args)
    }

    func fetchLeaderboard(
        category: String,
        timeframe: String,
        limit: Int? = nil,
        provider: VehicleProvider? = nil,
        vehiclesMode: String? = nil
    ) async throws -> LeaderboardResponse {
        let args = buildArgs([
            "category": category,
            "timeframe": timeframe,
            "limit": convexNumber(limit),
            "provider": provider?.rawValue,
            "vehiclesMode": vehiclesMode
        ])
        return try await query("queries/leaderboards:getLeaderboard", args: args)
    }

    func fetchBadges(category: BadgeCategory? = nil) async throws -> [Badge] {
        let args = buildArgs([
            "category": category?.rawValue
        ])
        return try await query("queries/badges:list", args: args)
    }

    func fetchUserBadges(userId: String) async throws -> [UserBadgeWithDetails] {
        let args = buildArgs([
            "userId": userId
        ])
        return try await query("queries/badges:getUserBadges", args: args)
    }

    func fetchUserSettings(userId: String) async throws -> UserSettings {
        let args = buildArgs([
            "userId": userId
        ])
        return try await query("queries/users:getSettingsByUserId", args: args)
    }

    func fetchUserProfile(username: String) async throws -> UserProfile {
        let args = buildArgs([
            "username": username
        ])
        let payload: ConvexUserProfilePayload? = try await query("queries/users:getFullProfile", args: args)

        guard let payload,
              let user = payload.user else {
            throw ConvexProfileError.notFound
        }

        let stats = payload.stats ?? UserStats(
            vehiclesApproved: 0,
            vehiclesAddedSyncedFirst: 0,
            vehiclesRodeFirst: 0,
            tripsApproved: 0,
            milesContributed: 0,
            badgesEarned: nil,
            totalContributions: 0,
            approvalRate: nil
        )

        var profile = UserProfile(
            user: user,
            stats: stats,
            badges: payload.badges ?? [],
            vehiclesDiscovered: payload.vehiclesDiscovered ?? [],
            serviceAreas: payload.serviceAreas ?? []
        )

        if let userId = payload.user?.id,
           let earnedBadges = try? await fetchUserBadges(userId: userId),
           !earnedBadges.isEmpty {
            profile = UserProfile(
                user: profile.user,
                stats: profile.stats.withBadgesEarned(earnedBadges.count),
                badges: earnedBadges,
                vehiclesDiscovered: profile.vehiclesDiscovered,
                serviceAreas: profile.serviceAreas
            )
        }

        return profile
    }

    // MARK: - Helpers

    private func buildArgs(_ args: [String: ConvexEncodable?]) -> [String: ConvexEncodable?]? {
        let filtered = args.compactMapValues { $0 }
        return filtered.isEmpty ? nil : filtered
    }

    private func convexNumber(_ value: Int?) -> Double? {
        guard let value else { return nil }
        return Double(value)
    }
}

private struct ConvexTripsResponse: Decodable {
    let trips: [Trip]
    let total: Int?
    let hasMore: Bool?
}

private struct ConvexUserProfilePayload: Decodable {
    let user: ProfileUser?
    let stats: UserStats?
    let badges: [UserBadgeWithDetails]?
    let vehiclesDiscovered: [DiscoveredVehicle]?
    let serviceAreas: [ContributedServiceArea]?

    enum CodingKeys: String, CodingKey {
        case user
        case stats
        case badges
        case vehiclesDiscovered = "vehicles_discovered"
        case serviceAreas = "service_areas"
    }
}

private extension UserStats {
    func withBadgesEarned(_ count: Int) -> UserStats {
        UserStats(
            vehiclesApproved: vehiclesApproved,
            vehiclesAddedSyncedFirst: vehiclesAddedSyncedFirst,
            vehiclesRodeFirst: vehiclesRodeFirst,
            tripsApproved: tripsApproved,
            milesContributed: milesContributed,
            badgesEarned: count,
            totalContributions: totalContributions,
            approvalRate: approvalRate
        )
    }
}
