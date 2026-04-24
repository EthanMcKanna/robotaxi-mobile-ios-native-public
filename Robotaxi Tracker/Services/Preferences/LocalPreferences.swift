//
//  LocalPreferences.swift
//  Robotaxi Tracker
//

import Foundation

enum LocalPreferences {
    private static let defaultProviderKey = "local_default_provider"
    private static let defaultServiceAreaPrefix = "local_default_service_area_slug_"
    private static let hapticsEnabledKey = "local_haptics_enabled"
    private static let teslaAutoSyncEnabledKey = "local_tesla_auto_sync_enabled"
    private static let teslaLastSyncDateKey = "local_tesla_last_sync_date"

    static func defaultProvider() -> VehicleProvider {
        if let raw = UserDefaults.standard.string(forKey: defaultProviderKey),
           let provider = VehicleProvider(rawValue: raw.lowercased()) {
            return provider
        }
        return .tesla
    }

    static func setDefaultProvider(_ provider: VehicleProvider) {
        UserDefaults.standard.set(provider.rawValue, forKey: defaultProviderKey)
    }

    static func defaultServiceAreaSlug(for provider: VehicleProvider) -> String? {
        let key = defaultServiceAreaPrefix + provider.rawValue
        return UserDefaults.standard.string(forKey: key)
    }

    static func setDefaultServiceAreaSlug(_ slug: String?, for provider: VehicleProvider) {
        let key = defaultServiceAreaPrefix + provider.rawValue
        if let slug, !slug.isEmpty {
            UserDefaults.standard.set(slug, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static func hapticsEnabled() -> Bool {
        if UserDefaults.standard.object(forKey: hapticsEnabledKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: hapticsEnabledKey)
    }

    static func setHapticsEnabled(_ isEnabled: Bool) {
        UserDefaults.standard.set(isEnabled, forKey: hapticsEnabledKey)
    }

    static func teslaAutoSyncEnabled() -> Bool {
        if UserDefaults.standard.object(forKey: teslaAutoSyncEnabledKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: teslaAutoSyncEnabledKey)
    }

    static func setTeslaAutoSyncEnabled(_ isEnabled: Bool) {
        UserDefaults.standard.set(isEnabled, forKey: teslaAutoSyncEnabledKey)
    }

    static func teslaLastSyncDate() -> Date? {
        UserDefaults.standard.object(forKey: teslaLastSyncDateKey) as? Date
    }

    static func setTeslaLastSyncDate(_ date: Date?) {
        if let date {
            UserDefaults.standard.set(date, forKey: teslaLastSyncDateKey)
        } else {
            UserDefaults.standard.removeObject(forKey: teslaLastSyncDateKey)
        }
    }
}
