//
//  ProfileViewModel.swift
//  Robotaxi Tracker
//

import Foundation

@Observable
final class ProfileViewModel {
    // MARK: - State
    var profile: UserProfile?
    var isLoading = false
    var isRefreshing = false
    var error: String?

    // MARK: - Private Properties
    private let cache = CacheService.shared
    private let convex = ConvexService.shared
    private var hasLoadedOnce = false
    private var currentUsername: String?

    // MARK: - Load Profile

    func loadProfile(username: String) async {
        currentUsername = username
        error = nil

        // Check cache first and show immediately
        if let cached = cache.getProfileStale(username: username) {
            profile = cached.data
            print("[ProfileViewModel] Using cached profile (stale: \(cached.isStale))")

            // If cache is valid and we've loaded once, skip network
            if !cached.isStale && hasLoadedOnce {
                return
            }
        }

        // Show loading only if no cached data
        if profile == nil {
            isLoading = true
        }

        await fetchProfile(username: username)
    }

    func refresh() async {
        guard let username = currentUsername else { return }

        isRefreshing = true
        cache.invalidate(CacheKey.profile(username: username))
        hasLoadedOnce = false
        await fetchProfile(username: username)
        isRefreshing = false
    }

    // MARK: - Private Methods

    private func fetchProfile(username: String) async {
        do {
            var newProfile = try await convex.fetchUserProfile(username: username)

            // Enrich service areas with provider info from cached service areas
            newProfile = enrichServiceAreasWithProviders(newProfile)

            // Cache and update state
            cache.setProfile(newProfile, username: username)
            profile = newProfile
            hasLoadedOnce = true
        } catch let error as ConvexProfileError {
            if profile == nil {
                self.error = error.localizedDescription
            }
        } catch {
            print("❌ Failed to load profile: \(error)")
            // Only set error if we don't have cached data
            if profile == nil {
                self.error = error.localizedDescription
            }
        }

        isLoading = false
    }

    /// Enriches contributed service areas with provider information by looking up
    /// the service area ID in the cached service areas list
    private func enrichServiceAreasWithProviders(_ profile: UserProfile) -> UserProfile {
        // Get cached service areas to look up provider info
        guard let cachedAreas = cache.getServiceAreas(), !cachedAreas.isEmpty else {
            return profile
        }

        // Build lookup dictionary: service area ID -> provider
        let providerLookup = Dictionary(
            uniqueKeysWithValues: cachedAreas.map { ($0.id, $0.provider) }
        )

        // Enrich contributed service areas
        let enrichedAreas = profile.serviceAreas.map { area -> ContributedServiceArea in
            // If provider already set, use it
            if area.provider != nil {
                return area
            }

            // Look up provider from cached service areas
            let provider = providerLookup[area.id]
            return ContributedServiceArea(
                id: area.id,
                name: area.name,
                count: area.count,
                provider: provider
            )
        }

        return UserProfile(
            user: profile.user,
            stats: profile.stats,
            badges: profile.badges,
            vehiclesDiscovered: profile.vehiclesDiscovered,
            serviceAreas: enrichedAreas
        )
    }
}
