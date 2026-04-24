//
//  UserSettings.swift
//  Robotaxi Tracker
//

import Foundation

/// User settings response from the API
struct UserSettings: Codable {
    let id: String
    let username: String?
    let displayName: String?
    let bio: String?
    let profileVisible: Bool
    let authProvider: AuthProvider
    let twitterUsername: String?
    let avatarUrl: String?
    let avatarSource: AvatarSource
    let role: String?
    let distanceUnits: DistanceUnit?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case bio
        case profileVisible = "profile_visible"
        case authProvider = "auth_provider"
        case twitterUsername = "twitter_username"
        case avatarUrl = "avatar_url"
        case avatarSource = "avatar_source"
        case role
        case distanceUnits = "distance_units"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case username
        case displayName
        case bio
        case profileVisible
        case authProvider
        case twitterUsername
        case avatarUrl
        case avatarSource
        case role
        case distanceUnits
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        username = try container.decodeIfPresent(String.self, forKey: .username)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .username)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .displayName)
        bio = try container.decodeIfPresent(String.self, forKey: .bio)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .bio)
        profileVisible = try container.decodeIfPresent(Bool.self, forKey: .profileVisible)
            ?? convexContainer.decodeIfPresent(Bool.self, forKey: .profileVisible)
            ?? true
        authProvider = try container.decodeIfPresent(AuthProvider.self, forKey: .authProvider)
            ?? convexContainer.decodeIfPresent(AuthProvider.self, forKey: .authProvider)
            ?? .twitter
        twitterUsername = try container.decodeIfPresent(String.self, forKey: .twitterUsername)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .twitterUsername)
        avatarUrl = try container.decodeIfPresent(String.self, forKey: .avatarUrl)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .avatarUrl)
        avatarSource = try container.decodeIfPresent(AvatarSource.self, forKey: .avatarSource)
            ?? convexContainer.decodeIfPresent(AvatarSource.self, forKey: .avatarSource)
            ?? .auth
        role = try container.decodeIfPresent(String.self, forKey: .role)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .role)
        distanceUnits = try container.decodeIfPresent(DistanceUnit.self, forKey: .distanceUnits)
            ?? convexContainer.decodeIfPresent(DistanceUnit.self, forKey: .distanceUnits)
    }
}

/// User settings response envelope from the API
struct UserSettingsResponse: Codable {
    let user: UserSettings
    let success: Bool?
}

/// User settings update request
struct UserSettingsUpdate: Encodable {
    var username: String?
    var displayName: String?
    var bio: String?
    var profileVisible: Bool?
    var avatarSource: AvatarSource?
    var distanceUnits: DistanceUnit?

    enum CodingKeys: String, CodingKey {
        case username
        case displayName = "display_name"
        case bio
        case profileVisible = "profile_visible"
        case avatarSource = "avatar_source"
        case distanceUnits = "distance_units"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        // Only encode non-nil values
        if let username = username {
            try container.encode(username, forKey: .username)
        }
        if let displayName = displayName {
            try container.encode(displayName, forKey: .displayName)
        }
        if let bio = bio {
            try container.encode(bio, forKey: .bio)
        }
        if let profileVisible = profileVisible {
            try container.encode(profileVisible, forKey: .profileVisible)
        }
        if let avatarSource = avatarSource {
            try container.encode(avatarSource, forKey: .avatarSource)
        }
        if let distanceUnits = distanceUnits {
            try container.encode(distanceUnits, forKey: .distanceUnits)
        }
    }
}

/// Username availability check response
struct UsernameAvailability: Codable {
    let available: Bool
    let reason: String?
}
