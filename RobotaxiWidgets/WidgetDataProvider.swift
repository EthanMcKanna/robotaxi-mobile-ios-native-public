//
//  WidgetDataProvider.swift
//  RobotaxiWidgetsExtension
//
//  Data provider for fetching and caching widget data
//

import Foundation
import WidgetKit

// MARK: - App Group Configuration
enum WidgetConfig {
    static let appGroupId = stringValue(
        for: "RT_APP_GROUP_ID",
        defaultValue: "group.com.example.RobotaxiTracker"
    )
    static let apiURL = stringValue(for: "RT_API_BASE_URL", defaultValue: "https://example.com")

    enum UserDefaultsKeys {
        static let cachedDataPrefix = "widget_cached_data_"
        static let lastFetchPrefix = "widget_last_fetch_"
    }

    enum Endpoints {
        static let waitTimeUnified = "/api/wait-time/unified"
        static let fleet = "/api/fleet"
    }

    private static func stringValue(for key: String, defaultValue: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty,
              !value.hasPrefix("$(") else {
            return defaultValue
        }
        return value
    }
}

// MARK: - Widget Data Provider
actor WidgetDataProvider {
    static let shared = WidgetDataProvider()

    private let userDefaults: UserDefaults?
    private let jsonDecoder: JSONDecoder
    private let urlSession: URLSession

    private init() {
        self.userDefaults = UserDefaults(suiteName: WidgetConfig.appGroupId)
        self.jsonDecoder = JSONDecoder()
        self.jsonDecoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateString = try container.decode(String.self)

            // Try ISO8601 with fractional seconds
            let formatterWithFraction = ISO8601DateFormatter()
            formatterWithFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatterWithFraction.date(from: dateString) {
                return date
            }

            // Try ISO8601 without fractional seconds
            let formatterWithoutFraction = ISO8601DateFormatter()
            formatterWithoutFraction.formatOptions = [.withInternetDateTime]
            if let date = formatterWithoutFraction.date(from: dateString) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode date: \(dateString)"
            )
        }

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        self.urlSession = URLSession(configuration: config)
    }

    // MARK: - Data Fetching
    func fetchWidgetData(for serviceArea: ServiceAreaConfig) async -> WidgetData {
        let provider = serviceArea.provider

        // Check cache first (valid for 5 minutes, per service area)
        if let cached = getCachedData(for: serviceArea.slug),
           let lastFetch = userDefaults?.object(forKey: cacheKeyLastFetch(for: serviceArea.slug)) as? Date,
           Date().timeIntervalSince(lastFetch) < 300 {
            return cached
        }

        do {
            async let waitTimeData = fetchWaitTimes()
            async let fleetData = fetchFleet(provider: provider)

            let (waitTimes, fleet) = try await (waitTimeData, fleetData)

            // Find wait time for selected area
            let waitTime = waitTimes.data[serviceArea.slug] ?? waitTimes.data[serviceArea.name.lowercased()]

            // Get vehicle count from service area stats
            let vehicleCount = fleet.serviceAreas.first { area in
                area.serviceAreaSlug == serviceArea.slug
            }?.totalVehicles ?? 0

            let widgetData = WidgetData(
                waitTime: waitTime,
                vehicleCount: vehicleCount,
                serviceAreaName: serviceArea.name,
                providerName: provider.displayName,
                lastUpdated: Date()
            )

            // Cache the data for this service area
            cacheData(widgetData, for: serviceArea.slug)

            return widgetData
        } catch {
            print("Widget fetch error: \(error)")
            // Return cached data or placeholder
            return getCachedData(for: serviceArea.slug) ?? WidgetData.placeholder
        }
    }

    private func fetchWaitTimes() async throws -> WaitTimeUnifiedResponseWidget {
        guard let url = URL(string: WidgetConfig.apiURL + WidgetConfig.Endpoints.waitTimeUnified) else {
            throw URLError(.badURL)
        }

        let (data, response) = try await urlSession.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        return try jsonDecoder.decode(WaitTimeUnifiedResponseWidget.self, from: data)
    }

    private func fetchFleet(provider: VehicleProviderWidget) async throws -> FleetResponseWidget {
        var components = URLComponents(string: WidgetConfig.apiURL + WidgetConfig.Endpoints.fleet)
        components?.queryItems = [URLQueryItem(name: "provider", value: provider.rawValue)]

        guard let url = components?.url else {
            throw URLError(.badURL)
        }

        let (data, response) = try await urlSession.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        return try jsonDecoder.decode(FleetResponseWidget.self, from: data)
    }

    // MARK: - Caching (per service area)
    private func cacheKeyData(for slug: String) -> String {
        WidgetConfig.UserDefaultsKeys.cachedDataPrefix + slug
    }

    private func cacheKeyLastFetch(for slug: String) -> String {
        WidgetConfig.UserDefaultsKeys.lastFetchPrefix + slug
    }

    private func getCachedData(for slug: String) -> WidgetData? {
        guard let defaults = userDefaults,
              let data = defaults.data(forKey: cacheKeyData(for: slug)) else {
            return nil
        }
        return try? JSONDecoder().decode(WidgetData.self, from: data)
    }

    private func cacheData(_ data: WidgetData, for slug: String) {
        guard let defaults = userDefaults,
              let encoded = try? JSONEncoder().encode(data) else {
            return
        }
        defaults.set(encoded, forKey: cacheKeyData(for: slug))
        defaults.set(Date(), forKey: cacheKeyLastFetch(for: slug))
    }
}

// MARK: - Timeline Provider
struct RobotaxiTimelineProvider: AppIntentTimelineProvider {
    typealias Entry = RobotaxiWidgetEntry
    typealias Intent = RobotaxiWidgetIntent

    func placeholder(in context: Context) -> RobotaxiWidgetEntry {
        RobotaxiWidgetEntry(date: Date(), data: .placeholder, configuration: RobotaxiWidgetIntent())
    }

    func snapshot(for configuration: RobotaxiWidgetIntent, in context: Context) async -> RobotaxiWidgetEntry {
        let serviceAreaConfig = configuration.resolvedServiceArea.toServiceAreaConfig
        let data = await WidgetDataProvider.shared.fetchWidgetData(for: serviceAreaConfig)
        return RobotaxiWidgetEntry(date: Date(), data: data, configuration: configuration)
    }

    func timeline(for configuration: RobotaxiWidgetIntent, in context: Context) async -> Timeline<RobotaxiWidgetEntry> {
        let serviceAreaConfig = configuration.resolvedServiceArea.toServiceAreaConfig
        let data = await WidgetDataProvider.shared.fetchWidgetData(for: serviceAreaConfig)
        let entry = RobotaxiWidgetEntry(date: Date(), data: data, configuration: configuration)

        // Refresh every 15 minutes (iOS minimum)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()

        return Timeline(entries: [entry], policy: .after(nextUpdate))
    }
}

// MARK: - Widget Entry
struct RobotaxiWidgetEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
    let configuration: RobotaxiWidgetIntent
}
