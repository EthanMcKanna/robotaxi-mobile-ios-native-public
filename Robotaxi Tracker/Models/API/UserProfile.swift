//
//  UserProfile.swift
//  Robotaxi Tracker
//

import Foundation

/// Full user profile response from the API
struct UserProfile: Codable {
    let user: ProfileUser
    let stats: UserStats
    let badges: [UserBadgeWithDetails]
    let vehiclesDiscovered: [DiscoveredVehicle]
    let serviceAreas: [ContributedServiceArea]

    enum CodingKeys: String, CodingKey {
        case user
        case stats
        case badges
        case vehiclesDiscovered = "vehicles_discovered"
        case serviceAreas = "service_areas"
    }

    /// Memberwise initializer for creating enriched instances
    init(
        user: ProfileUser,
        stats: UserStats,
        badges: [UserBadgeWithDetails],
        vehiclesDiscovered: [DiscoveredVehicle],
        serviceAreas: [ContributedServiceArea]
    ) {
        self.user = user
        self.stats = stats
        self.badges = badges
        self.vehiclesDiscovered = vehiclesDiscovered
        self.serviceAreas = serviceAreas
    }
}

/// User data within profile response
struct ProfileUser: Codable {
    let id: String
    let username: String?
    let displayName: String?
    let avatarUrl: String?
    let bio: String?
    let twitterUsername: String?
    let role: String?
    let profileVisible: Bool?
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case bio
        case twitterUsername = "twitter_username"
        case role
        case profileVisible = "profile_visible"
        case createdAt = "created_at"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case username
        case displayName
        case avatarUrl
        case bio
        case twitterUsername
        case role
        case profileVisible
        case createdAt
        case joinedAt = "joined_at"
        case isAdmin = "is_admin"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        username = try container.decodeIfPresent(String.self, forKey: .username)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .username)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try container.decodeIfPresent(String.self, forKey: .avatarUrl)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .avatarUrl)
        bio = try container.decodeIfPresent(String.self, forKey: .bio)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .bio)
        twitterUsername = try container.decodeIfPresent(String.self, forKey: .twitterUsername)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .twitterUsername)
        role = try container.decodeIfPresent(String.self, forKey: .role)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .role)
            ?? (convexContainer.decodeIfPresent(Bool.self, forKey: .isAdmin) == true ? "admin" : nil)
        profileVisible = try container.decodeIfPresent(Bool.self, forKey: .profileVisible)
            ?? convexContainer.decodeIfPresent(Bool.self, forKey: .profileVisible)

        createdAt = ProfileUser.decodeDate(from: container, fallback: convexContainer)
    }

    private static func decodeDate(
        from container: KeyedDecodingContainer<CodingKeys>,
        fallback convexContainer: KeyedDecodingContainer<ConvexCodingKeys>
    ) -> Date? {
        if let createdString = (try? container.decodeIfPresent(String.self, forKey: .createdAt))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .createdAt))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .joinedAt)),
           let date = WaitTimeDateParser.parse(createdString) {
            return date
        }

        if let createdDouble = (try? container.decodeIfPresent(Double.self, forKey: .createdAt))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .createdAt))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .joinedAt)) {
            return WaitTimeDateParser.parse(createdDouble)
        }

        return nil
    }

    var isAdmin: Bool {
        role == "admin"
    }

    var displayNameOrUsername: String {
        displayName ?? username ?? "Anonymous"
    }
}

/// User statistics
struct UserStats: Codable {
    let vehiclesApproved: Int
    let vehiclesAddedSyncedFirst: Int
    let vehiclesRodeFirst: Int
    let tripsApproved: Int
    let milesContributed: Double
    let badgesEarned: Int?
    let totalContributions: Int
    let approvalRate: Double?

    enum CodingKeys: String, CodingKey {
        case vehiclesApproved = "vehicles_approved"
        case vehiclesAddedSyncedFirst = "vehicles_added_synced_first"
        case vehiclesRodeFirst = "vehicles_rode_first"
        case tripsApproved = "trips_approved"
        case milesContributed = "miles_contributed"
        case badgesEarned = "badges_earned"
        case totalContributions = "total_contributions"
        case approvalRate = "approval_rate"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case vehiclesApproved
        case vehiclesAddedSyncedFirst
        case vehiclesRodeFirst
        case tripsApproved
        case milesContributed
        case totalMiles
        case badgesEarned
        case totalContributions
        case approvalRate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        vehiclesApproved = try container.decodeIfPresent(Int.self, forKey: .vehiclesApproved)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .vehiclesApproved)
            ?? 0
        vehiclesAddedSyncedFirst = try container.decodeIfPresent(Int.self, forKey: .vehiclesAddedSyncedFirst)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .vehiclesAddedSyncedFirst)
            ?? vehiclesApproved
        vehiclesRodeFirst = try container.decodeIfPresent(Int.self, forKey: .vehiclesRodeFirst)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .vehiclesRodeFirst)
            ?? 0
        tripsApproved = try container.decodeIfPresent(Int.self, forKey: .tripsApproved)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .tripsApproved)
            ?? 0
        milesContributed = try container.decodeIfPresent(Double.self, forKey: .milesContributed)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .milesContributed)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .totalMiles)
            ?? 0
        badgesEarned = try container.decodeIfPresent(Int.self, forKey: .badgesEarned)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .badgesEarned)
        totalContributions = try container.decodeIfPresent(Int.self, forKey: .totalContributions)
            ?? convexContainer.decodeIfPresent(Int.self, forKey: .totalContributions)
            ?? 0
        approvalRate = try container.decodeIfPresent(Double.self, forKey: .approvalRate)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .approvalRate)
    }

    init(
        vehiclesApproved: Int,
        vehiclesAddedSyncedFirst: Int,
        vehiclesRodeFirst: Int,
        tripsApproved: Int,
        milesContributed: Double,
        badgesEarned: Int?,
        totalContributions: Int,
        approvalRate: Double?
    ) {
        self.vehiclesApproved = vehiclesApproved
        self.vehiclesAddedSyncedFirst = vehiclesAddedSyncedFirst
        self.vehiclesRodeFirst = vehiclesRodeFirst
        self.tripsApproved = tripsApproved
        self.milesContributed = milesContributed
        self.badgesEarned = badgesEarned
        self.totalContributions = totalContributions
        self.approvalRate = approvalRate
    }
}

/// User badge with full badge details (flattened from API)
struct UserBadgeWithDetails: Codable, Identifiable {
    let id: String
    let earnedAt: Date
    let slug: String
    let name: String
    let description: String
    let icon: String
    let category: BadgeCategory

    enum CodingKeys: String, CodingKey {
        case id
        case earnedAt = "earned_at"
        case slug
        case name
        case description
        case icon
        case category
    }

    enum ConvexCodingKeys: String, CodingKey {
        case id
        case earnedAt
        case badge
    }

    private struct BadgeDetails: Decodable {
        let slug: String
        let name: String
        let description: String
        let icon: String
        let category: String
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        if let badgeDetails = try? convexContainer.decode(BadgeDetails.self, forKey: .badge) {
            id = try convexContainer.decode(String.self, forKey: .id)
            if let earnedString = (try? convexContainer.decodeIfPresent(String.self, forKey: .earnedAt)),
               let date = WaitTimeDateParser.parse(earnedString) {
                earnedAt = date
            } else if let earnedDouble = (try? convexContainer.decodeIfPresent(Double.self, forKey: .earnedAt)) {
                earnedAt = WaitTimeDateParser.parse(earnedDouble)
            } else {
                earnedAt = Date()
            }
            slug = badgeDetails.slug
            name = badgeDetails.name
            description = badgeDetails.description
            icon = badgeDetails.icon
            category = BadgeCategory(rawValue: badgeDetails.category) ?? .special
            return
        }

        id = try container.decode(String.self, forKey: .id)
        if let earnedString = (try? container.decodeIfPresent(String.self, forKey: .earnedAt)),
           let date = WaitTimeDateParser.parse(earnedString) {
            earnedAt = date
        } else if let earnedDouble = (try? container.decodeIfPresent(Double.self, forKey: .earnedAt)) {
            earnedAt = WaitTimeDateParser.parse(earnedDouble)
        } else {
            earnedAt = Date()
        }
        slug = try container.decode(String.self, forKey: .slug)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decode(String.self, forKey: .description)
        icon = try container.decode(String.self, forKey: .icon)
        category = try container.decode(BadgeCategory.self, forKey: .category)
    }
}

/// Vehicle discovered by user
struct DiscoveredVehicle: Codable, Identifiable {
    let id: String
    let plateNumber: String?
    let color: String?
    let serviceAreaId: String?
    let reviewedAt: Date?
    let createdVehicleId: String?
    let provider: VehicleProvider?
    let vehicleModel: String?

    enum CodingKeys: String, CodingKey {
        case id
        case plateNumber = "plate_number"
        case color
        case serviceAreaId = "service_area_id"
        case reviewedAt = "reviewed_at"
        case createdVehicleId = "created_vehicle_id"
        case provider
        case vehicleModel = "vehicle_model"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case plateNumber
        case color
        case serviceAreaId
        case reviewedAt
        case createdVehicleId
        case provider
        case vehicleModel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        plateNumber = try container.decodeIfPresent(String.self, forKey: .plateNumber)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .plateNumber)
        color = try container.decodeIfPresent(String.self, forKey: .color)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .color)
        serviceAreaId = try container.decodeIfPresent(String.self, forKey: .serviceAreaId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .serviceAreaId)
        createdVehicleId = try container.decodeIfPresent(String.self, forKey: .createdVehicleId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .createdVehicleId)

        if let reviewedString = try container.decodeIfPresent(String.self, forKey: .reviewedAt)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .reviewedAt),
           let date = WaitTimeDateParser.parse(reviewedString) {
            reviewedAt = date
        } else if let reviewedDouble = try container.decodeIfPresent(Double.self, forKey: .reviewedAt)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .reviewedAt) {
            reviewedAt = WaitTimeDateParser.parse(reviewedDouble)
        } else {
            reviewedAt = nil
        }

        if let providerString = try container.decodeIfPresent(String.self, forKey: .provider)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .provider) {
            provider = VehicleProvider(rawValue: providerString.lowercased())
        } else {
            provider = nil
        }

        vehicleModel = try container.decodeIfPresent(String.self, forKey: .vehicleModel)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .vehicleModel)
    }

    /// Convert to Vehicle model for use with VehicleRankingCardView
    func toVehicle() -> Vehicle {
        // Infer provider from vehicle model if not set
        let inferredProvider: VehicleProvider
        if let provider = provider {
            inferredProvider = provider
        } else if let model = vehicleModel?.lowercased(),
                  model.contains("jaguar") || model.contains("i-pace") || model == "waymo" {
            inferredProvider = .waymo
        } else {
            inferredProvider = .tesla
        }

        return Vehicle(
            id: createdVehicleId ?? id,
            plateNumber: plateNumber ?? "Unknown",
            color: color,
            interiorColor: nil,
            vehicleModel: vehicleModel,
            provider: inferredProvider,
            firstSpotted: reviewedAt,
            lastSpotted: nil,
            totalTrips: 0,
            serviceAreaId: serviceAreaId,
            isTestVehicle: vehicleModel?.lowercased() == "cybercab",
            isUnsupervisedPassenger: nil,
            spottedBy: nil
        )
    }
}

/// Service area where user contributed
struct ContributedServiceArea: Codable, Identifiable {
    let id: String
    let name: String
    let count: Int
    let provider: VehicleProvider?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case count
        case provider
    }

    /// Memberwise initializer for creating enriched instances
    init(id: String, name: String, count: Int, provider: VehicleProvider?) {
        self.id = id
        self.name = name
        self.count = count
        self.provider = provider
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        count = try container.decodeIfPresent(Int.self, forKey: .count) ?? 0

        // Try to decode provider, handling case-insensitive values
        if let providerString = try container.decodeIfPresent(String.self, forKey: .provider) {
            provider = VehicleProvider(rawValue: providerString.lowercased())
        } else {
            provider = nil
        }
    }
}
