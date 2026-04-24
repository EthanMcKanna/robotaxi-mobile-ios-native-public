//
//  CacheService.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - Cache Entry

struct CacheEntry<T: Codable>: Codable {
    let data: T
    let timestamp: Date
    let ttlSeconds: TimeInterval

    var isExpired: Bool {
        Date().timeIntervalSince(timestamp) > ttlSeconds
    }

    var isStale: Bool {
        // Consider stale at 80% of TTL for background refresh
        Date().timeIntervalSince(timestamp) > (ttlSeconds * 0.8)
    }
}

// MARK: - Cache Keys

enum CacheKey: String {
    case vehicles = "cache_vehicles"
    case serviceAreas = "cache_service_areas"
    case trips = "cache_trips"
    case waitTimesUnified = "cache_wait_times_unified"

    // Parameterized keys
    static func vehicles(provider: String) -> String {
        "cache_vehicles_\(provider)"
    }

    static func waitTimesUnified(provider: String? = nil) -> String {
        if let provider {
            return "cache_wait_times_unified_\(provider)"
        }
        return waitTimesUnified.rawValue
    }

    static func waitTimeHistory(area: String, hours: Int, provider: String? = nil) -> String {
        if let provider {
            return "cache_wait_time_history_\(provider)_\(area)_\(hours)"
        }
        return "cache_wait_time_history_\(area)_\(hours)"
    }

    static func waitTimePoints(area: String, provider: String? = nil) -> String {
        if let provider {
            return "cache_wait_time_points_\(provider)_\(area)"
        }
        return "cache_wait_time_points_\(area)"
    }

    static func leaderboard(category: String, timeframe: String, vehiclesMode: String? = nil) -> String {
        if let vehiclesMode, category == "vehicles" {
            return "cache_leaderboard_\(category)_\(timeframe)_\(vehiclesMode)"
        }
        return "cache_leaderboard_\(category)_\(timeframe)"
    }

    static func profile(username: String) -> String {
        "cache_profile_\(username)"
    }
}

// MARK: - Cache Configuration

struct CacheConfiguration {
    let vehiclesTTL: TimeInterval = 180        // 3 minutes
    let serviceAreasTTL: TimeInterval = 300    // 5 minutes
    let tripsTTL: TimeInterval = 120           // 2 minutes
    let waitTimesUnifiedTTL: TimeInterval = 60 // 1 minute
    let waitTimeHistoryTTL: TimeInterval = 120 // 2 minutes
    let waitTimePointsTTL: TimeInterval = 60   // 1 minute
    let leaderboardsTTL: TimeInterval = 180    // 3 minutes
    let profileTTL: TimeInterval = 300         // 5 minutes
}

// MARK: - Cache Service

@Observable
final class CacheService: @unchecked Sendable {
    static let shared = CacheService()

    let config = CacheConfiguration()

    // In-memory cache
    private var memoryCache: [String: Any] = [:]
    private let memoryCacheLock = NSLock()

    // File cache directory
    private let cacheDirectory: URL

    private init() {
        let fileManager = FileManager.default
        let cachesDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
        cacheDirectory = cachesDir.appendingPathComponent("DataCache", isDirectory: true)

        // Create cache directory if needed
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Generic Cache Operations

    /// Get cached data if valid, returns nil if expired or not found
    func get<T: Codable>(_ key: String) -> T? {
        // Check memory cache first
        memoryCacheLock.lock()
        if let entry = memoryCache[key] as? CacheEntry<T>, !entry.isExpired {
            memoryCacheLock.unlock()
            return entry.data
        }
        memoryCacheLock.unlock()

        // Fall back to disk cache
        guard let entry: CacheEntry<T> = readFromDisk(key: key), !entry.isExpired else {
            return nil
        }

        // Restore to memory cache
        memoryCacheLock.lock()
        memoryCache[key] = entry
        memoryCacheLock.unlock()

        return entry.data
    }

    /// Get cached data even if stale (for immediate display)
    func getStale<T: Codable>(_ key: String) -> (data: T, isStale: Bool)? {
        // Check memory cache first
        memoryCacheLock.lock()
        if let entry = memoryCache[key] as? CacheEntry<T> {
            memoryCacheLock.unlock()
            return (entry.data, entry.isStale || entry.isExpired)
        }
        memoryCacheLock.unlock()

        // Fall back to disk cache
        guard let entry: CacheEntry<T> = readFromDisk(key: key) else {
            return nil
        }

        // Restore to memory cache
        memoryCacheLock.lock()
        memoryCache[key] = entry
        memoryCacheLock.unlock()

        return (entry.data, entry.isStale || entry.isExpired)
    }

    /// Save data to cache with specified TTL
    func set<T: Codable>(_ key: String, data: T, ttl: TimeInterval) {
        let entry = CacheEntry(data: data, timestamp: Date(), ttlSeconds: ttl)

        // Save to memory
        memoryCacheLock.lock()
        memoryCache[key] = entry
        memoryCacheLock.unlock()

        // Save to disk asynchronously
        Task.detached(priority: .utility) { [weak self] in
            self?.writeToDisk(key: key, entry: entry)
        }
    }

    /// Check if valid (non-expired) cache exists
    func hasValidCache(_ key: String) -> Bool {
        memoryCacheLock.lock()
        if let entry = memoryCache[key] {
            memoryCacheLock.unlock()
            // Use reflection to check isExpired since we don't know the type
            let mirror = Mirror(reflecting: entry)
            if let isExpired = mirror.children.first(where: { $0.label == "isExpired" })?.value as? Bool {
                return !isExpired
            }
            return true
        }
        memoryCacheLock.unlock()

        // Check disk - if file exists, we have some cache (may be stale)
        let fileURL = cacheDirectory.appendingPathComponent("\(key).json")
        return FileManager.default.fileExists(atPath: fileURL.path)
    }

    /// Invalidate specific cache
    func invalidate(_ key: String) {
        memoryCacheLock.lock()
        memoryCache.removeValue(forKey: key)
        memoryCacheLock.unlock()

        let fileURL = cacheDirectory.appendingPathComponent("\(key).json")
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Clear all caches
    func clearAll() {
        memoryCacheLock.lock()
        memoryCache.removeAll()
        memoryCacheLock.unlock()

        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    /// Clear in-memory cache only (for memory warnings)
    func clearMemoryCache() {
        memoryCacheLock.lock()
        memoryCache.removeAll()
        memoryCacheLock.unlock()
    }

    // MARK: - Disk Operations

    private func readFromDisk<T: Codable>(key: String) -> CacheEntry<T>? {
        let fileURL = cacheDirectory.appendingPathComponent("\(key).json")
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(CacheEntry<T>.self, from: data)
    }

    private func writeToDisk<T: Codable>(key: String, entry: CacheEntry<T>) {
        let fileURL = cacheDirectory.appendingPathComponent("\(key).json")
        guard let data = try? JSONEncoder().encode(entry) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

// MARK: - Convenience Methods for Specific Data Types

extension CacheService {
    // MARK: - Vehicles

    func getVehicles(provider: String) -> [Vehicle]? {
        get(CacheKey.vehicles(provider: provider))
    }

    func setVehicles(_ vehicles: [Vehicle], provider: String) {
        set(CacheKey.vehicles(provider: provider), data: vehicles, ttl: config.vehiclesTTL)
    }

    func getVehiclesStale(provider: String) -> (data: [Vehicle], isStale: Bool)? {
        getStale(CacheKey.vehicles(provider: provider))
    }

    // MARK: - Service Areas

    func getServiceAreas() -> [ServiceArea]? {
        get(CacheKey.serviceAreas.rawValue)
    }

    func setServiceAreas(_ areas: [ServiceArea]) {
        set(CacheKey.serviceAreas.rawValue, data: areas, ttl: config.serviceAreasTTL)
    }

    func getServiceAreasStale() -> (data: [ServiceArea], isStale: Bool)? {
        getStale(CacheKey.serviceAreas.rawValue)
    }

    // MARK: - Trips

    func getTrips() -> [Trip]? {
        get(CacheKey.trips.rawValue)
    }

    func setTrips(_ trips: [Trip]) {
        set(CacheKey.trips.rawValue, data: trips, ttl: config.tripsTTL)
    }

    func getTripsStale() -> (data: [Trip], isStale: Bool)? {
        getStale(CacheKey.trips.rawValue)
    }

    // MARK: - Wait Times Unified

    func getWaitTimesUnified(provider: String? = nil) -> [String: ServiceAreaWaitTime]? {
        get(CacheKey.waitTimesUnified(provider: provider))
    }

    func setWaitTimesUnified(_ data: [String: ServiceAreaWaitTime], provider: String? = nil) {
        set(CacheKey.waitTimesUnified(provider: provider), data: data, ttl: config.waitTimesUnifiedTTL)
    }

    func getWaitTimesUnifiedStale(provider: String? = nil) -> (data: [String: ServiceAreaWaitTime], isStale: Bool)? {
        getStale(CacheKey.waitTimesUnified(provider: provider))
    }

    // MARK: - Wait Time History

    func getWaitTimeHistory(area: String, hours: Int, provider: String? = nil) -> [WaitTimeHistoryPoint]? {
        get(CacheKey.waitTimeHistory(area: area, hours: hours, provider: provider))
    }

    func setWaitTimeHistory(_ data: [WaitTimeHistoryPoint], area: String, hours: Int, provider: String? = nil) {
        set(CacheKey.waitTimeHistory(area: area, hours: hours, provider: provider), data: data, ttl: config.waitTimeHistoryTTL)
    }

    // MARK: - Wait Time Points

    func getWaitTimePoints(area: String, provider: String? = nil) -> WaitTimePointsResponse? {
        get(CacheKey.waitTimePoints(area: area, provider: provider))
    }

    func setWaitTimePoints(_ data: WaitTimePointsResponse, area: String, provider: String? = nil) {
        set(CacheKey.waitTimePoints(area: area, provider: provider), data: data, ttl: config.waitTimePointsTTL)
    }

    // MARK: - Leaderboards

    func getLeaderboard(category: String, timeframe: String, vehiclesMode: String? = nil) -> [LeaderboardEntry]? {
        get(CacheKey.leaderboard(category: category, timeframe: timeframe, vehiclesMode: vehiclesMode))
    }

    func setLeaderboard(_ data: [LeaderboardEntry], category: String, timeframe: String, vehiclesMode: String? = nil) {
        set(
            CacheKey.leaderboard(category: category, timeframe: timeframe, vehiclesMode: vehiclesMode),
            data: data,
            ttl: config.leaderboardsTTL
        )
    }

    // MARK: - User Profiles

    func getProfile(username: String) -> UserProfile? {
        get(CacheKey.profile(username: username))
    }

    func setProfile(_ profile: UserProfile, username: String) {
        set(CacheKey.profile(username: username), data: profile, ttl: config.profileTTL)
    }

    func getProfileStale(username: String) -> (data: UserProfile, isStale: Bool)? {
        getStale(CacheKey.profile(username: username))
    }
}
