//
//  ProfileView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// Full profile page displaying user info, stats, badges, and contributions
struct ProfileView: View {
    let username: String

    @State private var viewModel = ProfileViewModel()
    @State private var selectedBadge: UserBadgeWithDetails?
    @Environment(\.appLayoutContext) private var layout

    /// Get the current user's preferred distance unit
    private var distanceUnit: DistanceUnit {
        AuthService.shared.currentUser?.distanceUnits ?? .miles
    }

    private var vehiclesGridColumns: [GridItem] {
        layout.adaptiveGridColumns(
            minCardWidth: 220,
            spacing: Theme.Spacing.md,
            minColumns: 2,
            maxColumns: 3
        )
    }

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                if viewModel.isLoading && viewModel.profile == nil {
                    loadingView
                } else if let error = viewModel.error, viewModel.profile == nil {
                    errorView(error)
                } else if let profile = viewModel.profile {
                    profileContent(profile)
                }
            }
        }
        .background {
            ZStack {
                Color.black.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.goldPrimary.opacity(0.10),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 500
                )
                .ignoresSafeArea()
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .refreshable {
            await viewModel.refresh()
        }
        .task {
            await viewModel.loadProfile(username: username)
        }
        .sheet(item: $selectedBadge) { badge in
            BadgeDetailSheet(badge: badge)
        }
    }

    // MARK: - Loading View

    private var loadingView: some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer(minLength: 100)
            ProgressView()
                .tint(Theme.Colors.textSecondary)
                .scaleEffect(1.5)
            Text("Loading profile...")
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Error View

    private func errorView(_ message: String) -> some View {
        VStack(spacing: Theme.Spacing.lg) {
            Spacer(minLength: 100)
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 50))
                .foregroundStyle(Theme.Colors.textMuted)

            Text("Could not load profile")
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.Colors.textPrimary)

            Text(message)
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)

            Button("Try Again") {
                Task { await viewModel.loadProfile(username: username) }
            }
            .foregroundStyle(Theme.Colors.textSecondary)

            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity)
    }

    // MARK: - Profile Content

    private func profileContent(_ profile: UserProfile) -> some View {
        LazyVStack(spacing: Theme.Spacing.xl) {
            // Header
            profileHeader(profile.user)

            // Stats Grid
            statsGrid(profile.stats, badgeCount: profile.badges.count)

            // Bio
            if let bio = profile.user.bio, !bio.isEmpty {
                bioSection(bio)
            }

            // Badges
            if !profile.badges.isEmpty {
                badgesSection(profile.badges)
            }

            // Service Areas
            if !profile.serviceAreas.isEmpty {
                serviceAreasSection(profile.serviceAreas)
            }

            // Vehicles Discovered
            if !profile.vehiclesDiscovered.isEmpty {
                vehiclesSection(profile.vehiclesDiscovered)
            }

            Spacer(minLength: Theme.Spacing.xxxl)
        }
        .padding(.top, Theme.Spacing.lg)
    }

    // MARK: - Profile Header

    private func profileHeader(_ user: ProfileUser) -> some View {
        let shareURL: URL? = {
            guard let username = user.username else { return nil }
            return URL(string: "\(AppConfig.apiURL)/u/\(username)")
        }()

        return VStack(spacing: Theme.Spacing.md) {
            // Avatar
            AvatarView(profileUser: user, size: 100, showBadge: true)

            // Name
            VStack(spacing: Theme.Spacing.xs) {
                HStack(spacing: Theme.Spacing.sm) {
                    Text(user.displayNameOrUsername)
                        .font(Theme.Typography.title)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    if user.isAdmin {
                        Text("Admin")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                            }
                    }
                }

                if let username = user.username {
                    Text("@\(username)")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }

            // Join date and Twitter link
            HStack(spacing: Theme.Spacing.lg) {
                if let createdAt = user.createdAt {
                    HStack(spacing: Theme.Spacing.xs) {
                        Image(systemName: "calendar")
                            .font(.caption)
                        Text("Joined \(createdAt.formatted(.dateTime.month().year()))")
                            .font(Theme.Typography.caption)
                    }
                    .foregroundStyle(Theme.Colors.textMuted)
                }

                if let twitterUsername = user.twitterUsername {
                    Link(destination: URL(string: "https://x.com/\(twitterUsername)")!) {
                        HStack(spacing: Theme.Spacing.xs) {
                            Text("𝕏")
                                .font(.system(size: 12, weight: .black))
                            Text("@\(twitterUsername)")
                                .font(Theme.Typography.caption)
                        }
                        .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
            }
        }
        .padding(.horizontal)
        .contextMenu {
            if let username = user.username {
                Button {
                    UIPasteboard.general.string = "@\(username)"
                } label: {
                    Label("Copy Username", systemImage: "at")
                }
            }

            Button {
                UIPasteboard.general.string = user.displayNameOrUsername
            } label: {
                Label("Copy Display Name", systemImage: "doc.on.doc")
            }

            if let twitterUsername = user.twitterUsername {
                Button {
                    UIPasteboard.general.string = "@\(twitterUsername)"
                } label: {
                    Label("Copy X Handle", systemImage: "at.badge.plus")
                }
            }

            Divider()

            if let shareURL = shareURL {
                ShareLink(item: shareURL) {
                    Label("Share Profile", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    // MARK: - Stats Grid

    private func statsGrid(_ stats: UserStats, badgeCount: Int) -> some View {
        VStack(spacing: Theme.Spacing.md) {
            // Hero stat
            HStack(spacing: Theme.Spacing.sm) {
                Text("\(stats.tripsApproved)")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white, Color(hex: "a1a1aa")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("trips logged")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.sm)

            // Metric grid
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: Theme.Spacing.md),
                    GridItem(.flexible(), spacing: Theme.Spacing.md)
                ],
                spacing: Theme.Spacing.md
            ) {
                ProfileMetricCard(
                    icon: "car.fill",
                    label: "Added First",
                    value: "\(stats.vehiclesAddedSyncedFirst)",
                    accentColor: Theme.Colors.teslaRed
                )
                ProfileMetricCard(
                    icon: "flag.fill",
                    label: "Rode First",
                    value: "\(stats.vehiclesRodeFirst)",
                    accentColor: Theme.Colors.teslaAmber
                )
                ProfileMetricCard(
                    icon: "location.fill",
                    label: distanceUnit.displayName,
                    value: String(format: "%.1f", distanceUnit.convert(stats.milesContributed)),
                    accentColor: Theme.Colors.waymoTeal
                )
                ProfileMetricCard(
                    icon: "trophy.fill",
                    label: "Badges",
                    value: "\(badgeCount)",
                    accentColor: Theme.Colors.waymoBlue
                )
            }
        }
        .padding(.horizontal)
    }

    // MARK: - Bio Section

    private func bioSection(_ bio: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text("About")
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.Colors.textPrimary)

            Text(bio)
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .liquidGlass()
        .padding(.horizontal)
    }

    // MARK: - Badges Section

    private func badgesSection(_ badges: [UserBadgeWithDetails]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Badges")
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.Colors.textPrimary)
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: Theme.Spacing.md) {
                    ForEach(badges) { userBadge in
                        Button {
                            selectedBadge = userBadge
                        } label: {
                            BadgeCard(userBadge: userBadge)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    // MARK: - Service Areas Section

    /// Groups service areas by city name, combining providers under each city
    private var groupedServiceAreas: [GroupedServiceArea] {
        let profile = viewModel.profile
        guard let areas = profile?.serviceAreas, !areas.isEmpty else { return [] }

        // Group by normalized city name
        var cityGroups: [String: [ContributedServiceArea]] = [:]
        for area in areas {
            // Normalize name (e.g., "San Francisco" stays "San Francisco")
            let normalizedName = area.name
            cityGroups[normalizedName, default: []].append(area)
        }

        // Convert to grouped model
        return cityGroups.map { cityName, cityAreas in
            let totalCount = cityAreas.reduce(0) { $0 + $1.count }
            let providers = cityAreas.compactMap { area -> ProviderContribution? in
                guard let provider = area.provider else { return nil }
                return ProviderContribution(provider: provider, count: area.count)
            }.sorted { $0.count > $1.count }

            return GroupedServiceArea(
                name: cityName,
                totalCount: totalCount,
                providers: providers
            )
        }.sorted { $0.totalCount > $1.totalCount }
    }

    private func serviceAreasSection(_ areas: [ContributedServiceArea]) -> some View {
        let grouped = groupedServiceAreas

        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Text("Service Areas")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer()

                Text("\(grouped.count) \(grouped.count == 1 ? "city" : "cities")")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            VStack(spacing: Theme.Spacing.sm) {
                ForEach(grouped) { city in
                    ServiceAreaCityCard(city: city)
                }
            }
        }
        .padding(.horizontal)
    }

    // MARK: - Vehicles Section

    private func vehiclesSection(_ vehicles: [DiscoveredVehicle]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text("Vehicles Discovered")
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.Colors.textPrimary)

            LazyVGrid(columns: vehiclesGridColumns, spacing: Theme.Spacing.md) {
                ForEach(vehicles) { discoveredVehicle in
                    let vehicleId = discoveredVehicle.createdVehicleId
                    let plateNumber = discoveredVehicle.plateNumber

                    if vehicleId != nil || plateNumber != nil {
                        NavigationLink {
                            VehicleLoaderView(
                                vehicleId: vehicleId,
                                plateNumber: plateNumber,
                                provider: discoveredVehicle.provider
                            )
                        } label: {
                            VehicleRankingCardView(vehicle: discoveredVehicle.toVehicle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        VehicleRankingCardView(vehicle: discoveredVehicle.toVehicle())
                    }
                }
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - Profile Metric Card

struct ProfileMetricCard: View {
    let icon: String
    let label: String
    let value: String
    var accentColor: Color = Theme.Colors.textMuted

    private var shareText: String {
        "\(value) \(label) on Robotaxi Tracker!"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(accentColor.opacity(0.1))
                    .frame(width: 32, height: 32)

                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor.opacity(0.8))
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())

                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.md)
        .frame(minHeight: 110)
        .liquidGlass(cornerRadius: Theme.CornerRadius.large)
        .contextMenu {
            Button {
                UIPasteboard.general.string = value
            } label: {
                Label("Copy Value", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = "\(value) \(label)"
            } label: {
                Label("Copy with Label", systemImage: "text.quote")
            }

            Divider()

            ShareLink(item: shareText) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}

// MARK: - Badge Card

struct BadgeCard: View {
    let userBadge: UserBadgeWithDetails

    private var sfSymbolName: String {
        switch userBadge.icon {
        case "car": return "car.fill"
        case "map": return "map.fill"
        case "route": return "point.topleft.down.to.point.bottomright.curvepath.fill"
        case "navigation": return "location.fill"
        case "medal": return "medal.fill"
        case "rocket": return "airplane.departure"
        case "globe": return "globe"
        case "trophy": return "trophy.fill"
        case "star": return "star.fill"
        case "zap": return "bolt.fill"
        case "target": return "target"
        case "award": return "rosette"
        default: return "seal.fill"
        }
    }

    private var shareText: String {
        let dateStr = userBadge.earnedAt.formatted(.dateTime.month(.abbreviated).day().year())
        return "I earned the \"\(userBadge.name)\" badge on Robotaxi Tracker! (\(dateStr))"
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.sm) {
            Image(systemName: sfSymbolName)
                .font(.system(size: 32))
                .foregroundStyle(Theme.Colors.textSecondary)

            Text(userBadge.name)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(1)

            Text(userBadge.earnedAt.formatted(.dateTime.month(.abbreviated).day()))
                .font(.caption2)
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .frame(width: 100)
        .padding()
        .liquidGlass()
        .contextMenu {
            Button {
                UIPasteboard.general.string = userBadge.name
            } label: {
                Label("Copy Badge Name", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = userBadge.description
            } label: {
                Label("Copy Description", systemImage: "text.quote")
            }

            Divider()

            ShareLink(item: shareText) {
                Label("Share Badge", systemImage: "square.and.arrow.up")
            }
        }
    }
}

// MARK: - Badge Detail Sheet

struct BadgeDetailSheet: View {
    let badge: UserBadgeWithDetails
    @Environment(\.dismiss) private var dismiss

    private var sfSymbolName: String {
        switch badge.icon {
        case "car": return "car.fill"
        case "map": return "map.fill"
        case "route": return "point.topleft.down.to.point.bottomright.curvepath.fill"
        case "navigation": return "location.fill"
        case "medal": return "medal.fill"
        case "rocket": return "airplane.departure"
        case "globe": return "globe"
        case "trophy": return "trophy.fill"
        case "star": return "star.fill"
        case "zap": return "bolt.fill"
        case "target": return "target"
        case "award": return "rosette"
        default: return "seal.fill"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Spacing.lg) {
                    Image(systemName: sfSymbolName)
                        .font(.system(size: 56))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.top, Theme.Spacing.lg)

                    VStack(spacing: Theme.Spacing.xs) {
                        Text(badge.name)
                            .font(Theme.Typography.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(badge.category.displayName)
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textMuted)
                            .padding(.horizontal, Theme.Spacing.sm)
                            .padding(.vertical, Theme.Spacing.xs)
                            .background(Color.white.opacity(0.06))
                            .clipShape(Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                            }
                    }

                    Text(badge.description)
                        .font(Theme.Typography.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center)

                    Text("Earned \(badge.earnedAt.formatted(.dateTime.month(.abbreviated).day().year()))")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textMuted)

                    Spacer(minLength: Theme.Spacing.xl)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.Spacing.lg)
            }
            .background {
                ZStack {
                    Color.black.ignoresSafeArea()

                    RadialGradient(
                        colors: [
                            Theme.Colors.goldPrimary.opacity(0.08),
                            Color.clear
                        ],
                        center: .top,
                        startRadius: 0,
                        endRadius: 400
                    )
                    .ignoresSafeArea()
                }
            }
            .navigationTitle("Badge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Vehicle Loader View

struct VehicleLoaderView: View {
    let vehicleId: String?
    let plateNumber: String?
    let provider: VehicleProvider?

    @Environment(\.dismiss) private var dismiss
    @State private var vehicle: Vehicle?
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        Group {
            if isLoading {
                VStack {
                    ProgressView()
                        .tint(Theme.Colors.textSecondary)
                        .scaleEffect(1.5)
                    Text("Loading vehicle...")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.top)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if error != nil {
                VStack(spacing: Theme.Spacing.lg) {
                    Image(systemName: "car.fill")
                        .font(.system(size: 50))
                        .foregroundStyle(Theme.Colors.textMuted)
                    Text("Vehicle Not Available")
                        .font(Theme.Typography.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("This vehicle's details could not be loaded.")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                    Button {
                        dismiss()
                    } label: {
                        Text("Go Back")
                            .font(Theme.Typography.headline)
                            .foregroundStyle(.black)
                            .padding(.horizontal, Theme.Spacing.xl)
                            .padding(.vertical, Theme.Spacing.md)
                            .background(Color.white)
                            .clipShape(Capsule())
                    }
                    .padding(.top, Theme.Spacing.sm)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let vehicle = vehicle {
                VehicleDetailView(vehicle: vehicle)
            }
        }
        .background(Color.black)
        .task {
            await loadVehicle()
        }
    }

    private func loadVehicle() async {
        isLoading = true
        error = nil

        do {
            if let vehicleId {
                print("🚗 Loading vehicle with ID: \(vehicleId)")
                if let loadedVehicle = try await ConvexService.shared.fetchVehicle(id: vehicleId) {
                    print("✅ Vehicle loaded successfully: \(loadedVehicle.plateNumber)")
                    vehicle = loadedVehicle
                    isLoading = false
                    return
                }
                print("❌ Vehicle not found by ID: \(vehicleId)")
            }

            if let plateNumber {
                let providerLabel = provider?.rawValue ?? "any"
                print("🚗 Loading vehicle by plate: \(plateNumber) (\(providerLabel))")
                if let loadedVehicle = try await ConvexService.shared.fetchVehicleByPlate(
                    plateNumber: plateNumber,
                    provider: provider
                ) {
                    print("✅ Vehicle loaded successfully: \(loadedVehicle.plateNumber)")
                    vehicle = loadedVehicle
                    isLoading = false
                    return
                }
                print("❌ Vehicle not found by plate: \(plateNumber)")
            }

            self.error = "Vehicle not found"
        } catch {
            print("❌ Failed to load vehicle \(vehicleId ?? "unknown"): \(error)")
            self.error = error.localizedDescription
        }

        isLoading = false
    }
}

// MARK: - Grouped Service Area Models

struct ProviderContribution: Identifiable {
    let provider: VehicleProvider
    let count: Int

    var id: String { provider.rawValue }
}

struct GroupedServiceArea: Identifiable {
    let name: String
    let totalCount: Int
    let providers: [ProviderContribution]

    var id: String { name }
}

// MARK: - Service Area City Card

struct ServiceAreaCityCard: View {
    let city: GroupedServiceArea

    private var shareText: String {
        let providerBreakdown = city.providers.map { "\($0.provider.displayName): \($0.count)" }.joined(separator: ", ")
        return "\(city.totalCount) contributions in \(city.name) on Robotaxi Tracker! (\(providerBreakdown))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // City header
            HStack {
                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.Colors.textSecondary)

                Text(city.name)
                    .font(Theme.Typography.body)
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer()

                Text("\(city.totalCount)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.Colors.textPrimary)
            }

            // Provider breakdown
            if !city.providers.isEmpty {
                HStack(spacing: Theme.Spacing.sm) {
                    ForEach(city.providers) { contribution in
                        ProviderContributionPill(contribution: contribution)
                    }

                    Spacer()
                }
            }
        }
        .padding()
        .liquidGlass()
        .contextMenu {
            Button {
                UIPasteboard.general.string = city.name
            } label: {
                Label("Copy City Name", systemImage: "doc.on.doc")
            }

            Button {
                UIPasteboard.general.string = "\(city.totalCount)"
            } label: {
                Label("Copy Total Contributions", systemImage: "number")
            }

            if city.providers.count > 1 {
                Divider()

                ForEach(city.providers) { contribution in
                    Button {
                        UIPasteboard.general.string = "\(contribution.count)"
                    } label: {
                        Label("Copy \(contribution.provider.displayName) Count", systemImage: contribution.provider.iconName)
                    }
                }
            }

            Divider()

            ShareLink(item: shareText) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }
}

// MARK: - Provider Contribution Pill

struct ProviderContributionPill: View {
    let contribution: ProviderContribution

    var body: some View {
        HStack(spacing: 6) {
            // Use real provider logos
            Group {
                if contribution.provider == .tesla {
                    TeslaLogo(
                        size: 10,
                        color: contribution.provider.primaryColor
                    )
                } else {
                    WaymoLogo(
                        size: 12,
                        isSelected: true
                    )
                }
            }
            .frame(width: 12, height: 12)

            Text("\(contribution.count)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(contribution.provider.primaryColor)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(contribution.provider.primaryColor.opacity(0.15))
        )
        .overlay {
            Capsule()
                .strokeBorder(contribution.provider.primaryColor.opacity(0.3), lineWidth: 1)
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView(username: "testuser")
    }
}
