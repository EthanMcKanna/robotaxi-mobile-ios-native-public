//
//  Environment.swift
//  Robotaxi Tracker
//

import Foundation

enum AppConfig: Sendable {
    // MARK: - API Configuration
    //
    // Public builds should provide these values through Info.plist or an
    // xcconfig that sets the matching Info.plist keys. The defaults below are
    // non-production placeholders so the repository can be published safely.
    static let apiURL = stringValue(for: "RT_API_BASE_URL", defaultValue: "https://example.com")

    // MARK: - Convex Configuration (direct data queries)
    static let convexURL = stringValue(for: "RT_CONVEX_URL", defaultValue: "https://your-convex-deployment.convex.cloud")

    // MARK: - OAuth Configuration
    static let oauthCallbackScheme = stringValue(for: "RT_OAUTH_CALLBACK_SCHEME", defaultValue: "robotaxitracker")
    static let twitterClientId = stringValue(for: "RT_TWITTER_CLIENT_ID", defaultValue: "")
    static let googleClientId = stringValue(for: "RT_GOOGLE_CLIENT_ID", defaultValue: "")
    // Google requires the reversed client ID as the callback scheme for iOS
    static let googleCallbackScheme = stringValue(
        for: "RT_GOOGLE_CALLBACK_SCHEME",
        defaultValue: "com.googleusercontent.apps.example"
    )
    static let waymoGoogleClientId = stringValue(for: "RT_WAYMO_GOOGLE_CLIENT_ID", defaultValue: "")
    static let waymoGoogleCallbackScheme = stringValue(
        for: "RT_WAYMO_GOOGLE_CALLBACK_SCHEME",
        defaultValue: "com.googleusercontent.apps.example-waymo"
    )
    static let waymoGoogleRedirectURI = "\(waymoGoogleCallbackScheme):/oauth2redirect/google"
    static let waymoGoogleScope = stringValue(for: "RT_WAYMO_GOOGLE_SCOPE", defaultValue: "")

    static let appGroupId = stringValue(
        for: "RT_APP_GROUP_ID",
        defaultValue: "group.com.example.RobotaxiTracker"
    )

    // MARK: - API Endpoints
    enum Endpoints {
        // Data endpoints
        static let fleet = "/api/fleet"
        static let vehicles = "/api/vehicles"  // Append /{id} for specific vehicle
        static let trips = "/api/trips"
        static let waitTimeUnified = "/api/wait-time/unified"
        static let waitTimeHistory = "/api/wait-time/unified/history"
        static let waitTimePoints = "/api/wait-time/unified/points"
        static let waitTimeBoundary = "/api/wait-time/unified/boundary"
        static let waymoDetections = "/api/waymo-detections"
        static let cameras = "/api/cameras"
        static let serviceAreas = "/api/service-areas"
        static let leaderboards = "/api/leaderboards"
        static let badges = "/api/badges"
        static let news = "/api/news"
        static let nhtsa = "/api/nhtsa/search"

        // Auth/User endpoints
        static let mobileAuth = "/api/auth/mobile"
        static let settings = "/api/settings"
        static let usernameCheck = "/api/username/check"
        static let userProfile = "/api/users"  // Append /{username} for specific user

        // Submission endpoints
        static let submissions = "/api/submissions"  // POST for new vehicle spotting
        static let submissionsCheck = "/api/submissions/check"  // GET to check plate status
        static let spottings = "/api/spottings"      // POST for spotting of existing vehicle
        static let analyze = "/api/submissions/analyze"  // POST multipart for AI analysis
        static let upload = "/api/submissions/upload"    // POST multipart for image upload

        // Account management
        static let accountDelete = "/api/account/delete"  // DELETE to permanently delete account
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
