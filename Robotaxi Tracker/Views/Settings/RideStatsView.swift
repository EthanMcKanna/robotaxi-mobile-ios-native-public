//
//  RideStatsView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct RideStatsView: View {
    @Environment(AuthService.self) private var authService

    @State private var trips: [RideStatsTrip] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var expandedMonths: Set<String> = []
    @State private var contentVisible = false

    private var distanceUnit: DistanceUnit {
        authService.currentUser?.preferredDistanceUnit ?? .miles
    }

    private var summary: RideStatsSummary? {
        guard !trips.isEmpty else { return nil }

        let totalMiles = trips.reduce(0.0) { $0 + max(0, $1.miles) }
        let uniqueVehicles = Set(trips.compactMap { $0.vehicle?.plateNumber }).count
        let tripDates = trips.compactMap(\.tripDate)

        let dateRange: (first: String, last: String)? = {
            guard let first = tripDates.min(), let last = tripDates.max() else { return nil }
            return (first, last)
        }()

        let avgMilesPerTrip = trips.isEmpty ? 0 : totalMiles / Double(trips.count)

        return RideStatsSummary(
            totalTrips: trips.count,
            totalMiles: totalMiles,
            uniqueVehicles: uniqueVehicles,
            dateRange: dateRange,
            avgMilesPerTrip: avgMilesPerTrip
        )
    }

    private var monthSections: [RideStatsMonthSection] {
        let grouped = Dictionary(grouping: trips, by: \.monthKey)
        let keys = Self.sortedMonthKeys(from: trips)

        return keys.map { key in
            let monthTrips = (grouped[key] ?? []).sorted { $0.sortDate > $1.sortDate }
            let totalMiles = monthTrips.reduce(0.0) { $0 + max(0, $1.miles) }
            return RideStatsMonthSection(monthKey: key, trips: monthTrips, totalMiles: totalMiles)
        }
    }

    private let greyGradient = LinearGradient(
        colors: [Color.white, Color(hex: "a1a1aa")],
        startPoint: .leading,
        endPoint: .trailing
    )

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                VStack(spacing: Theme.Spacing.xl) {
                    if !authService.isAuthenticated {
                        signedOutView
                    } else if isLoading && trips.isEmpty {
                        loadingView
                    } else if let errorMessage, trips.isEmpty {
                        errorView(errorMessage)
                    } else if trips.isEmpty {
                        emptyView
                    } else if let summary {
                        heroHeader(summary)
                        statsGrid(summary)
                        historySection
                    }

                    Spacer(minLength: Theme.Spacing.xxxl)
                }
                .padding(.top, Theme.Spacing.sm)
            }
        }
        .background {
            ZStack {
                Color.black.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.teslaRed.opacity(0.12),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 500
                )
                .ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.goldPrimary.opacity(0.04),
                        Color.clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 0,
                    endRadius: 400
                )
                .ignoresSafeArea()
            }
        }
        .navigationTitle("Ride Stats")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .refreshable {
            await loadTrips(force: true)
        }
        .task {
            await loadTrips()
        }
    }

    // MARK: - Hero Header

    private func heroHeader(_ summary: RideStatsSummary) -> some View {
        VStack(spacing: Theme.Spacing.sm) {
            Text(formatDistance(summary.totalMiles))
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(greyGradient)
                .monospacedDigit()
                .contentTransition(.numericText())
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 12)

            Text("total \(distanceUnit.displayName.lowercased()) traveled")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 8)

            if summary.totalTrips > 1 {
                Text("across \(summary.totalTrips) rides")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .opacity(contentVisible ? 1 : 0)
                    .offset(y: contentVisible ? 0 : 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.xl)
        .padding(.horizontal)
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8).delay(0.1)) {
                contentVisible = true
            }
        }
    }

    // MARK: - Content

    private var signedOutView: some View {
        statusCard(
            title: "Sign in to view ride stats",
            message: "Track your trip totals, distance, and monthly history."
        ) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 30))
                .foregroundStyle(Theme.Colors.textMuted)
        }
    }

    private var loadingView: some View {
        VStack(spacing: Theme.Spacing.xl) {
            // Skeleton hero
            VStack(spacing: Theme.Spacing.sm) {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 180, height: 48)
                    .skeleton()

                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(Color.white.opacity(0.04))
                    .frame(width: 140, height: 16)
                    .skeleton()
            }
            .padding(.vertical, Theme.Spacing.xl)

            // Skeleton grid
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: Theme.Spacing.md),
                    GridItem(.flexible(), spacing: Theme.Spacing.md)
                ],
                spacing: Theme.Spacing.md
            ) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.large)
                        .fill(Color.white.opacity(0.04))
                        .frame(height: 110)
                        .skeleton()
                }
            }
            .padding(.horizontal)
        }
    }

    private func errorView(_ message: String) -> some View {
        statusCard(
            title: "Could not load ride stats",
            message: message
        ) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28))
                .foregroundStyle(Color.orange.opacity(0.9))
        }
        .overlay(alignment: .bottom) {
            Button {
                Haptics.selection()
                Task { await loadTrips(force: true) }
            } label: {
                Text("Try Again")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, Theme.Spacing.lg)
                    .padding(.vertical, Theme.Spacing.sm)
                    .background(Color.white)
                    .clipShape(Capsule())
            }
            .padding(.bottom, Theme.Spacing.md)
        }
    }

    private var emptyView: some View {
        statusCard(
            title: "No Trips Yet",
            message: "Import Tesla trips or log rides to see your stats here."
        ) {
            Image(systemName: "road.lanes")
                .font(.system(size: 28))
                .foregroundStyle(Theme.Colors.textMuted)
        }
    }

    private func statusCard(
        title: String,
        message: String,
        @ViewBuilder icon: () -> some View
    ) -> some View {
        VStack(spacing: Theme.Spacing.md) {
            icon()
            Text(title)
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.Colors.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.Spacing.xxl)
        .frame(maxWidth: .infinity)
        .liquidGlass(cornerRadius: Theme.CornerRadius.large)
        .padding(.horizontal)
    }

    private func statsGrid(_ summary: RideStatsSummary) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: Theme.Spacing.md),
                GridItem(.flexible(), spacing: Theme.Spacing.md)
            ],
            spacing: Theme.Spacing.md
        ) {
            RideStatsMetricCard(
                icon: "road.lanes",
                label: "Total Trips",
                value: "\(summary.totalTrips)",
                accentColor: Theme.Colors.teslaRed,
                delay: 0.0
            )

            RideStatsMetricCard(
                icon: "gauge.with.dots.needle.33percent",
                label: "Avg \(distanceUnit.displayName)",
                value: "\(formatDistance(summary.avgMilesPerTrip)) \(distanceUnit.abbreviation)",
                subtext: "per trip",
                accentColor: Theme.Colors.teslaAmber,
                delay: 0.05
            )

            RideStatsMetricCard(
                icon: "car.fill",
                label: "Unique Vehicles",
                value: "\(summary.uniqueVehicles)",
                accentColor: Theme.Colors.waymoTeal,
                delay: 0.10
            )

            RideStatsMetricCard(
                icon: "calendar",
                label: "Date Range",
                value: summary.dateRange.map { formatDayMonth($0.first) } ?? "-",
                subtext: summary.dateRange.map { "to \(formatDayMonth($0.last))" },
                accentColor: Theme.Colors.waymoBlue,
                delay: 0.15
            )
        }
        .padding(.horizontal)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
                Text("Trip History")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            .padding(.horizontal)
            .opacity(contentVisible ? 1 : 0)
            .offset(y: contentVisible ? 0 : 8)
            .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.25), value: contentVisible)

            ForEach(Array(monthSections.enumerated()), id: \.element.id) { index, section in
                let isExpanded = expandedMonths.contains(section.monthKey)

                VStack(spacing: 0) {
                    Button {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            toggleMonth(section.monthKey)
                        }
                    } label: {
                        HStack(spacing: Theme.Spacing.md) {
                            // Month icon
                            ZStack {
                                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                                    .fill(Color.white.opacity(0.12))
                                    .frame(width: 36, height: 36)

                                Text(monthAbbrev(for: section.monthKey))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.9))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(monthLabel(for: section.monthKey))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.Colors.textPrimary)

                                Text("\(section.trips.count) trips · \(formatDistance(section.totalMiles)) \(distanceUnit.abbreviation)")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textMuted)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        }
                        .padding(Theme.Spacing.md)
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        Divider()
                            .overlay(Color.white.opacity(0.08))

                        VStack(spacing: 0) {
                            ForEach(Array(section.trips.enumerated()), id: \.element.id) { tripIndex, trip in
                                RideStatsTripRow(
                                    trip: trip,
                                    distanceUnit: distanceUnit
                                )
                                .padding(.horizontal, Theme.Spacing.md)
                                .padding(.vertical, 10)
                                .transition(.opacity.combined(with: .move(edge: .top)))

                                if tripIndex < section.trips.count - 1 {
                                    Divider()
                                        .overlay(Color.white.opacity(0.05))
                                        .padding(.leading, 52)
                                }
                            }
                        }
                    }
                }
                .liquidGlass(cornerRadius: Theme.CornerRadius.large)
                .padding(.horizontal)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 12)
                .animation(
                    .spring(response: 0.6, dampingFraction: 0.8).delay(0.3 + Double(index) * 0.06),
                    value: contentVisible
                )
            }
        }
    }

    // MARK: - Data

    private func loadTrips(force: Bool = false) async {
        guard authService.isAuthenticated else {
            await MainActor.run {
                trips = []
                isLoading = false
                errorMessage = nil
                expandedMonths = []
            }
            return
        }

        if !force && !trips.isEmpty {
            return
        }

        await MainActor.run {
            isLoading = true
            if force {
                errorMessage = nil
                contentVisible = false
            }
        }

        do {
            let response: RideStatsResponse = try await APIClient.shared.get("/api/stats/trips")
            let sortedTrips = response.trips.sorted { $0.sortDate > $1.sortDate }
            let initialExpanded = Self.sortedMonthKeys(from: sortedTrips).first

            await MainActor.run {
                trips = sortedTrips
                isLoading = false
                errorMessage = nil
                expandedMonths = initialExpanded.map { [$0] } ?? []
            }
        } catch {
            await MainActor.run {
                isLoading = false
                if trips.isEmpty {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func toggleMonth(_ key: String) {
        if expandedMonths.contains(key) {
            expandedMonths.remove(key)
        } else {
            expandedMonths.insert(key)
        }
    }

    // MARK: - Formatting

    private func formatDistance(_ miles: Double) -> String {
        distanceUnit.convert(miles).formatted(.number.precision(.fractionLength(0...1)))
    }

    private func formatDayMonth(_ rawDate: String) -> String {
        guard let date = RideStatsTrip.localDate(from: rawDate) else { return "Unknown" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    private func monthLabel(for key: String) -> String {
        guard key != "unknown" else { return "Unknown Date" }

        let parts = key.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]) else {
            return key
        }

        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.year = year
        components.month = month
        components.day = 1
        components.hour = 12

        guard let date = components.date else { return key }
        return date.formatted(.dateTime.month(.wide).year())
    }

    private func monthAbbrev(for key: String) -> String {
        guard key != "unknown" else { return "?" }

        let parts = key.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]) else {
            return "?"
        }

        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.year = year
        components.month = month
        components.day = 1
        components.hour = 12

        guard let date = components.date else { return "?" }
        return date.formatted(.dateTime.month(.narrow)).uppercased()
    }

    private static func sortedMonthKeys(from trips: [RideStatsTrip]) -> [String] {
        Array(Set(trips.map(\.monthKey))).sorted { lhs, rhs in
            if lhs == "unknown" { return false }
            if rhs == "unknown" { return true }
            return lhs > rhs
        }
    }
}

// MARK: - Metric Card

private struct RideStatsMetricCard: View {
    let icon: String
    let label: String
    let value: String
    var subtext: String?
    var accentColor: Color = Theme.Colors.textMuted
    var delay: Double = 0

    @State private var isVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Icon badge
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

                if let subtext {
                    Text(subtext)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .lineLimit(1)
                } else {
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.md)
        .frame(minHeight: 110)
        .liquidGlass(cornerRadius: Theme.CornerRadius.large)
        .opacity(isVisible ? 1 : 0)
        .offset(y: isVisible ? 0 : 16)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(delay + 0.15)) {
                isVisible = true
            }
        }
    }
}

// MARK: - Trip Row

private struct RideStatsTripRow: View {
    let trip: RideStatsTrip
    let distanceUnit: DistanceUnit

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Vehicle icon with subtle color
            ZStack {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 36, height: 36)

                Image(systemName: "car.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(trip.vehicleDisplayName)
                    .font(.system(size: 14, weight: trip.isFallbackVehicleIdentifier ? .regular : .semibold))
                    .foregroundStyle(trip.isFallbackVehicleIdentifier ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    .lineLimit(1)

                HStack(spacing: Theme.Spacing.xs) {
                    Text(trip.formattedDate)
                    if let serviceAreaName = trip.serviceArea?.name {
                        Text("·")
                        Text(serviceAreaName)
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.Colors.textMuted)
                .lineLimit(1)
            }

            Spacer()

            // Distance pill
            Text(
                "\(distanceUnit.convert(max(0, trip.miles)).formatted(.number.precision(.fractionLength(0...1)))) \(distanceUnit.abbreviation)"
            )
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.Colors.textPrimary)
            .monospacedDigit()
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.06))
            .clipShape(Capsule())
        }
    }
}

// MARK: - Models

private struct RideStatsSummary {
    let totalTrips: Int
    let totalMiles: Double
    let uniqueVehicles: Int
    let dateRange: (first: String, last: String)?
    let avgMilesPerTrip: Double
}

private struct RideStatsMonthSection: Identifiable {
    var id: String { monthKey }
    let monthKey: String
    let trips: [RideStatsTrip]
    let totalMiles: Double
}

private struct RideStatsResponse: Decodable {
    let trips: [RideStatsTrip]
}

private struct RideStatsTrip: Decodable, Identifiable {
    let id: String
    let miles: Double
    let tripDate: String?
    let notes: String?
    let createdAt: Date?
    let vehicle: RideStatsVehicle?
    let serviceArea: RideStatsServiceArea?

    enum CodingKeys: String, CodingKey {
        case id
        case miles
        case tripDate = "trip_date"
        case notes
        case createdAt = "created_at"
        case vehicle
        case serviceArea = "service_area"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        miles = try container.decodeIfPresent(Double.self, forKey: .miles) ?? 0
        tripDate = try container.decodeIfPresent(String.self, forKey: .tripDate)
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
        vehicle = try container.decodeIfPresent(RideStatsVehicle.self, forKey: .vehicle)
        serviceArea = try container.decodeIfPresent(RideStatsServiceArea.self, forKey: .serviceArea)

        if let timestampDouble = try container.decodeIfPresent(Double.self, forKey: .createdAt) {
            createdAt = WaitTimeDateParser.parse(timestampDouble)
        } else if let timestampInt = try container.decodeIfPresent(Int.self, forKey: .createdAt) {
            createdAt = WaitTimeDateParser.parse(Double(timestampInt))
        } else if let timestampString = try container.decodeIfPresent(String.self, forKey: .createdAt) {
            if let numericTimestamp = Double(timestampString) {
                createdAt = WaitTimeDateParser.parse(numericTimestamp)
            } else {
                createdAt = WaitTimeDateParser.parse(timestampString)
            }
        } else {
            createdAt = nil
        }
    }

    var sortDate: Date {
        if let tripDate, let parsed = Self.localDate(from: tripDate) {
            return parsed
        }
        return createdAt ?? .distantPast
    }

    var monthKey: String {
        guard let tripDate, tripDate.count >= 7 else { return "unknown" }
        return String(tripDate.prefix(7))
    }

    var formattedDate: String {
        guard let tripDate, let date = Self.localDate(from: tripDate) else {
            return "Unknown"
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var vehicleDisplayName: String {
        if let plate = vehicle?.plateNumber, !plate.isEmpty {
            return plate
        }

        if let vin = extractVin(from: notes) {
            let shortVin = vin.count > 6 ? "...\(vin.suffix(6))" : vin
            return "VIN: \(shortVin)"
        }

        if let rideId = extractRideId(from: notes) {
            let shortRideId = rideId.count > 8 ? "...\(rideId.suffix(8))" : rideId
            return "Trip \(shortRideId)"
        }

        return "Unknown Vehicle"
    }

    var isFallbackVehicleIdentifier: Bool {
        vehicle?.plateNumber == nil
    }

    static func localDate(from dateString: String) -> Date? {
        let parts = dateString.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }

        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return components.date
    }

    private func extractVin(from notes: String?) -> String? {
        extractMatch(pattern: #"vin:\s*([A-Z0-9]+)"#, in: notes)
    }

    private func extractRideId(from notes: String?) -> String? {
        extractMatch(pattern: #"rideId:\s*([a-zA-Z0-9-]+)"#, in: notes)
    }

    private func extractMatch(pattern: String, in notes: String?) -> String? {
        guard let notes else { return nil }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let range = NSRange(notes.startIndex..<notes.endIndex, in: notes)
        guard let match = regex.firstMatch(in: notes, options: [], range: range),
              match.numberOfRanges > 1,
              let resultRange = Range(match.range(at: 1), in: notes) else {
            return nil
        }

        return String(notes[resultRange])
    }
}

private struct RideStatsVehicle: Decodable {
    let plateNumber: String?

    enum CodingKeys: String, CodingKey {
        case plateNumber = "plate_number"
    }
}

private struct RideStatsServiceArea: Decodable {
    let name: String
}

#Preview {
    NavigationStack {
        RideStatsView()
            .environment(AuthService.shared)
    }
}
