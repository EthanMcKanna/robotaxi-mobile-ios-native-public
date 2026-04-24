//
//  User.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - User
struct User: Codable, Identifiable, Equatable {
    let id: String
    let username: String?
    let displayName: String?
    let email: String?
    let avatarUrl: String?
    let avatarSource: AvatarSource?
    let bio: String?
    let twitterId: String?
    let twitterUsername: String?
    let googleId: String?
    let appleId: String?
    let distanceUnits: DistanceUnit?
    let authProvider: AuthProvider?
    let role: String?
    let profileVisible: Bool?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case email
        case avatarUrl = "avatar_url"
        case avatarSource = "avatar_source"
        case bio
        case twitterId = "twitter_id"
        case twitterUsername = "twitter_username"
        case googleId = "google_id"
        case appleId = "apple_id"
        case distanceUnits = "distance_units"
        case authProvider = "auth_provider"
        case role
        case profileVisible = "profile_visible"
        case createdAt = "created_at"
    }

    var isAdmin: Bool {
        role == "admin"
    }

    var displayNameOrUsername: String {
        displayName ?? username ?? "Anonymous"
    }

    var preferredDistanceUnit: DistanceUnit {
        distanceUnits ?? .miles
    }

    /// Whether this user needs to set a username (Google/Apple users without username)
    var needsUsername: Bool {
        authProvider != .twitter && (username == nil || username?.isEmpty == true)
    }

    /// Whether the user can edit their username (only Google/Apple users)
    var canEditUsername: Bool {
        authProvider != .twitter
    }

    /// Whether the user can edit their display name (only Google/Apple users)
    var canEditDisplayName: Bool {
        authProvider != .twitter
    }

    /// Whether avatar should be displayed based on avatar source
    var shouldShowAvatar: Bool {
        guard avatarUrl != nil else { return false }
        if let avatarSource {
            return avatarSource != .none
        }
        return true
    }

    /// Get initials for avatar fallback
    var initials: String {
        let name = displayName ?? username ?? ""
        let components = name.split(separator: " ")
        if components.count >= 2 {
            return String(components[0].prefix(1) + components[1].prefix(1)).uppercased()
        } else if let first = name.first {
            return String(first).uppercased()
        }
        return "?"
    }
}

// MARK: - Leaderboard Entry
struct LeaderboardEntry: Codable, Identifiable {
    var id: String { userId ?? String(rank) }
    let userId: String?
    let username: String?
    let twitterUsername: String?
    let displayName: String?
    let avatarUrl: String?
    let avatarSource: AvatarSource?
    let vehiclesApproved: Int
    let tripsApproved: Int
    let milesContributed: Double
    let totalContributions: Int
    let rank: Int

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username
        case twitterUsername = "twitter_username"
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case avatarSource = "avatar_source"
        case vehiclesApproved = "vehicles_approved"
        case tripsApproved = "trips_approved"
        case milesContributed = "miles_contributed"
        case totalContributions = "total_contributions"
        case rank
    }

    enum ConvexCodingKeys: String, CodingKey {
        case userId
        case username
        case twitterUsername
        case displayName
        case avatarUrl
        case avatarSource
        case vehiclesApproved
        case tripsApproved
        case milesContributed
        case totalMiles
        case totalContributions
        case rank
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        userId = try container.decodeIfPresent(String.self, forKey: .userId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .userId)
        username = try container.decodeIfPresent(String.self, forKey: .username)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .username)
        twitterUsername = try container.decodeIfPresent(String.self, forKey: .twitterUsername)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .twitterUsername)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try container.decodeIfPresent(String.self, forKey: .avatarUrl)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .avatarUrl)
        avatarSource = try container.decodeIfPresent(AvatarSource.self, forKey: .avatarSource)
            ?? convexContainer.decodeIfPresent(AvatarSource.self, forKey: .avatarSource)
            ?? (avatarUrl != nil ? .auth : nil)
        vehiclesApproved = try container.decodeIfPresent(Int.self, forKey: .vehiclesApproved)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .vehiclesApproved)
            ?? 0
        tripsApproved = try container.decodeIfPresent(Int.self, forKey: .tripsApproved)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .tripsApproved)
            ?? 0
        milesContributed = try container.decodeIfPresent(Double.self, forKey: .milesContributed)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .milesContributed)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .totalMiles)
            ?? 0
        totalContributions = try container.decodeIfPresent(Int.self, forKey: .totalContributions)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .totalContributions)
            ?? 0
        rank = try container.decodeIfPresent(Int.self, forKey: .rank)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .rank)
            ?? 0
    }

    init(
        userId: String?,
        username: String?,
        twitterUsername: String?,
        displayName: String?,
        avatarUrl: String?,
        avatarSource: AvatarSource?,
        vehiclesApproved: Int,
        tripsApproved: Int,
        milesContributed: Double,
        totalContributions: Int,
        rank: Int
    ) {
        self.userId = userId
        self.username = username
        self.twitterUsername = twitterUsername
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.avatarSource = avatarSource
        self.vehiclesApproved = vehiclesApproved
        self.tripsApproved = tripsApproved
        self.milesContributed = milesContributed
        self.totalContributions = totalContributions
        self.rank = rank
    }

    var displayNameOrUsername: String {
        displayName ?? username ?? "Anonymous"
    }

    /// Whether avatar should be displayed based on avatar source
    var shouldShowAvatar: Bool {
        guard avatarUrl != nil else { return false }
        if let avatarSource {
            return avatarSource != .none
        }
        return true
    }

    /// Get initials for avatar fallback
    var initials: String {
        let name = displayName ?? username ?? ""
        let components = name.split(separator: " ")
        if components.count >= 2 {
            return String(components[0].prefix(1) + components[1].prefix(1)).uppercased()
        } else if let first = name.first {
            return String(first).uppercased()
        }
        return "?"
    }
}

// MARK: - Leaderboard Response
struct LeaderboardResponse: Decodable {
    let data: [LeaderboardEntry]
    let category: String?
    let timeframe: String?
    let vehiclesMode: String?

    enum CodingKeys: String, CodingKey {
        case data
        case entries
        case category
        case timeframe
        case vehiclesMode = "vehicles_mode"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case vehiclesMode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)
        if let data = try container.decodeIfPresent([LeaderboardEntry].self, forKey: .data) {
            self.data = data
        } else if let entries = try container.decodeIfPresent([LeaderboardEntry].self, forKey: .entries) {
            self.data = entries
        } else {
            self.data = []
        }
        category = try container.decodeIfPresent(String.self, forKey: .category)
        timeframe = try container.decodeIfPresent(String.self, forKey: .timeframe)
        vehiclesMode = try container.decodeIfPresent(String.self, forKey: .vehiclesMode)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .vehiclesMode)
    }
}

// MARK: - Badge
struct Badge: Codable, Identifiable {
    let id: String
    let slug: String
    let name: String
    let description: String
    let icon: String
    let category: BadgeCategory
    let thresholdType: String?
    let thresholdValue: Int?
    let displayOrder: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case slug
        case name
        case description
        case icon
        case category
        case thresholdType = "threshold_type"
        case thresholdValue = "threshold_value"
        case displayOrder = "display_order"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case thresholdType
        case thresholdValue
        case displayOrder
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        slug = try container.decode(String.self, forKey: .slug)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decode(String.self, forKey: .description)
        icon = try container.decode(String.self, forKey: .icon)
        category = try container.decode(BadgeCategory.self, forKey: .category)
        thresholdType = try container.decodeIfPresent(String.self, forKey: .thresholdType)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .thresholdType)
        thresholdValue = try container.decodeIfPresent(Int.self, forKey: .thresholdValue)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .thresholdValue)
        displayOrder = try container.decodeIfPresent(Int.self, forKey: .displayOrder)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .displayOrder)
    }

    init(
        id: String,
        slug: String,
        name: String,
        description: String,
        icon: String,
        category: BadgeCategory,
        thresholdType: String?,
        thresholdValue: Int?,
        displayOrder: Int?
    ) {
        self.id = id
        self.slug = slug
        self.name = name
        self.description = description
        self.icon = icon
        self.category = category
        self.thresholdType = thresholdType
        self.thresholdValue = thresholdValue
        self.displayOrder = displayOrder
    }
}

enum BadgeCategory: String, Codable, CaseIterable {
    case vehicles
    case trips
    case miles
    case special

    var displayName: String {
        rawValue.capitalized
    }

    var iconName: String {
        switch self {
        case .vehicles: return "car.fill"
        case .trips: return "road.lanes"
        case .miles: return "speedometer"
        case .special: return "star.fill"
        }
    }
}

// MARK: - User Badge
struct UserBadge: Codable, Identifiable {
    var id: String { "\(userId)-\(badgeId)" }
    let userId: String
    let badgeId: String
    let earnedAt: Date

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case badgeId = "badge_id"
        case earnedAt = "earned_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userId = try container.decode(String.self, forKey: .userId)
        badgeId = try container.decode(String.self, forKey: .badgeId)
        if let earnedString = try container.decodeIfPresent(String.self, forKey: .earnedAt),
           let date = WaitTimeDateParser.parse(earnedString) {
            earnedAt = date
        } else if let earnedDouble = try container.decodeIfPresent(Double.self, forKey: .earnedAt) {
            earnedAt = WaitTimeDateParser.parse(earnedDouble)
        } else {
            earnedAt = Date()
        }
    }

    init(userId: String, badgeId: String, earnedAt: Date) {
        self.userId = userId
        self.badgeId = badgeId
        self.earnedAt = earnedAt
    }
}
