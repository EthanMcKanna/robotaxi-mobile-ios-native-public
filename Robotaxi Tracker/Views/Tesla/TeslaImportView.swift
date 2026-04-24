//
//  TeslaImportView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct TeslaImportView: View {
    @State private var viewModel = TeslaImportViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var hasConnectedTeslaAccount = false
    @State private var showingDisconnectConfirmation = false

    var body: some View {
        Group {
            switch viewModel.step {
            case .intro:
                NavigationStack {
                    TeslaImportIntroView(
                        isConnected: hasConnectedTeslaAccount,
                        onConnect: {
                            Task { await viewModel.startSync() }
                        },
                        onDisconnect: {
                            showingDisconnectConfirmation = true
                        }
                    )
                    .navigationTitle("Tesla Sync")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                        }
                    }
                }

            case .webAuth(let authURL):
                TeslaAuthWebView(
                    authURL: authURL,
                    onSuccess: { code in
                        Task { await viewModel.handleAuthCode(code) }
                    },
                    onCancel: {
                        viewModel.cancelAuth()
                    }
                )

            case .exchangingToken:
                NavigationStack {
                    TeslaImportLoadingView(message: "Signing in to Tesla...")
                        .navigationTitle("Tesla Sync")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(.hidden, for: .navigationBar)
                        .toolbarColorScheme(.dark, for: .navigationBar)
                }

            case .fetchingRides:
                NavigationStack {
                    TeslaImportLoadingView(message: "Loading your trips...")
                        .navigationTitle("Tesla Sync")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(.hidden, for: .navigationBar)
                        .toolbarColorScheme(.dark, for: .navigationBar)
                }

            case .preview:
                NavigationStack {
                    TeslaImportPreviewView(
                        rides: viewModel.rides,
                        stats: viewModel.stats,
                        onImport: { Task { await viewModel.confirmImport() } },
                        onCancel: { viewModel.reset() }
                    )
                    .navigationTitle("Review Trips")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(Theme.Colors.background, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
                }

            case .importing:
                NavigationStack {
                    TeslaImportLoadingView(message: "Syncing trips...")
                        .navigationTitle("Tesla Sync")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(.hidden, for: .navigationBar)
                        .toolbarColorScheme(.dark, for: .navigationBar)
                }

            case .success(let result):
                NavigationStack {
                    TeslaImportSuccessView(result: result) { dismiss() }
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(.hidden, for: .navigationBar)
                        .toolbarColorScheme(.dark, for: .navigationBar)
                }

            case .error(let message):
                NavigationStack {
                    TeslaImportErrorView(message: message) { viewModel.reset() }
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarBackground(.hidden, for: .navigationBar)
                        .toolbarColorScheme(.dark, for: .navigationBar)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button {
                                    dismiss()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 22))
                                        .foregroundStyle(Theme.Colors.textMuted)
                                }
                            }
                        }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            await refreshConnectionState()
        }
        .task(id: viewModel.step) {
            await refreshConnectionState()
            if case .success(let result) = viewModel.step, result.importedCount > 0 {
                await MainActor.run {
                    let reviewWeight = min(3, max(1, (result.importedCount / 10) + 1))
                    AppReviewService.trackPositiveContribution(weight: reviewWeight)
                }
            }
        }
        .alert("Disconnect Tesla Account?", isPresented: $showingDisconnectConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Disconnect", role: .destructive) {
                Task {
                    await viewModel.disconnectTeslaAccount()
                    await refreshConnectionState()
                }
            }
        } message: {
            Text("This will remove your saved Tesla credentials from Keychain and stop automatic Tesla ride syncing.")
        }
    }

    @MainActor
    private func refreshConnectionState() async {
        hasConnectedTeslaAccount = await viewModel.hasConnectedTeslaAccount()
    }
}

// MARK: - Intro View

private struct TeslaImportIntroView: View {
    let isConnected: Bool
    let onConnect: () -> Void
    let onDisconnect: () -> Void

    @State private var animateIn = false

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
                VStack(spacing: Theme.Spacing.xxl) {
                    Spacer()
                        .frame(height: Theme.Spacing.lg)

                    // Hero icon
                    ZStack {
                        Circle()
                            .fill(Theme.Colors.teslaRed.opacity(0.08))
                            .frame(width: 120, height: 120)

                        Circle()
                            .fill(Theme.Colors.teslaRed.opacity(0.12))
                            .frame(width: 88, height: 88)

                        TeslaLogo(size: 44, color: Theme.Colors.teslaRed)
                    }
                    .opacity(animateIn ? 1 : 0)
                    .scaleEffect(animateIn ? 1 : 0.8)

                    VStack(spacing: Theme.Spacing.sm) {
                        Text(isConnected ? "Sync Tesla Rides" : "Connect Tesla")
                            .font(Theme.Typography.title)
                            .foregroundStyle(Theme.Colors.textPrimary)

                        Text("Import your robotaxi ride history and contribute to community tracking.")
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Theme.Spacing.xl)
                    }
                    .opacity(animateIn ? 1 : 0)
                    .offset(y: animateIn ? 0 : 10)

                    // Feature cards
                    VStack(spacing: Theme.Spacing.sm) {
                        TeslaSecurityDisclosureView()

                        FeatureRow(
                            icon: "arrow.triangle.2.circlepath",
                            iconColor: Theme.Colors.waymoBlue,
                            title: "Continuous Sync",
                            description: "Reconnect anytime for new rides"
                        )

                        FeatureRow(
                            icon: "chart.line.uptrend.xyaxis",
                            iconColor: Theme.Colors.teslaAmber,
                            title: "Track Progress",
                            description: "Miles, trips, and community stats"
                        )
                    }
                    .padding(.horizontal)
                    .opacity(animateIn ? 1 : 0)
                    .offset(y: animateIn ? 0 : 15)

                    Spacer(minLength: Theme.Spacing.xl)

                    // CTA
                    VStack(spacing: Theme.Spacing.md) {
                        Button(action: onConnect) {
                            HStack(spacing: Theme.Spacing.sm) {
                                Image(systemName: isConnected ? "arrow.triangle.2.circlepath" : "link")
                                    .font(.system(size: 16, weight: .semibold))
                                Text(isConnected ? "Sync Rides Now" : "Connect Tesla Account")
                                    .font(.system(size: 17, weight: .semibold))
                            }
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                        }
                        .buttonStyle(.plain)

                        if isConnected {
                            Button(action: onDisconnect) {
                                Text("Disconnect Tesla Account")
                                    .font(Theme.Typography.subheadline)
                                    .foregroundStyle(Theme.Colors.highDemand.opacity(0.8))
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, Theme.Spacing.xl)
                    .opacity(animateIn ? 1 : 0)
                }
            }
        }
        .background {
            ZStack {
                Theme.Colors.background.ignoresSafeArea()

                // Ambient Tesla red glow
                RadialGradient(
                    colors: [
                        Theme.Colors.teslaRed.opacity(0.06),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 400
                )
                .ignoresSafeArea()
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.15)) {
                animateIn = true
            }
        }
    }
}

private struct TeslaSecurityDisclosureView: View {
    private let privacyURL = URL(string: "\(AppConfig.apiURL)/privacy")!
    private let exporterURL = URL(string: "https://github.com/example/robotaxi-history-exporter")!
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Button {
                withAnimation(Theme.Animation.fast) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: Theme.Spacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                            .fill(Theme.Colors.available.opacity(0.12))
                            .frame(width: 40, height: 40)

                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(Theme.Colors.available)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Secure & Private")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Text("OAuth tokens stored in iPhone Keychain")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    Text("How Tesla sync works")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textSecondary)

                    DisclosureRow(text: "You sign in on Tesla's official login page. Your Tesla password is never entered into Robotaxi Tracker.")
                    DisclosureRow(text: "Tesla OAuth tokens are returned after login and stored in your iPhone Keychain.")
                    DisclosureRow(text: "You can remove stored tokens any time using Disconnect Tesla Account.")

                    Text("Exactly what ride data is uploaded")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .padding(.top, Theme.Spacing.xs)

                    DisclosureRow(text: "Ride identifiers and times: ride ID, start time, completion time.")
                    DisclosureRow(text: "Trip details: distance, duration, fare amount, currency, and ride status.")
                    DisclosureRow(text: "Vehicle details from Tesla ride history: VIN, license plate, vehicle model.")
                    DisclosureRow(text: "Pickup/dropoff coordinates (latitude/longitude) are used for service-area matching.")
                    DisclosureRow(text: "Pickup/dropoff location names and timezones are not persisted by the import backend.")

                    HStack(spacing: Theme.Spacing.md) {
                        Link(destination: privacyURL) {
                            Label("Privacy Policy", systemImage: "hand.raised")
                                .font(.system(size: 13, weight: .semibold))
                        }

                        Link(destination: exporterURL) {
                            Label("Open-Source Exporter", systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                        }
                    }
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.top, Theme.Spacing.xs)
                }
            }
        }
        .padding(Theme.Spacing.md)
        .liquidGlass(cornerRadius: Theme.CornerRadius.large)
    }
}

private struct FeatureRow: View {
    let icon: String
    var iconColor: Color = Theme.Colors.textSecondary
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.small)
                    .fill(iconColor.opacity(0.12))
                    .frame(width: 40, height: 40)

                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(iconColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(description)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer()
        }
        .padding(Theme.Spacing.md)
        .liquidGlass(cornerRadius: Theme.CornerRadius.large)
    }
}

private struct DisclosureRow: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.sm) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Colors.available)
                .padding(.top, 2)

            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(Theme.Colors.textMuted)
        }
    }
}

// MARK: - Loading View

private struct TeslaImportLoadingView: View {
    let message: String

    @State private var pulseAnimation = false

    var body: some View {
        AdaptiveContentContainer(
            maxWidth: AppLayoutContext.ContentWidth.readable,
            alignment: .center
        ) {
            VStack(spacing: Theme.Spacing.xl) {
                ZStack {
                    Circle()
                        .fill(Theme.Colors.teslaRed.opacity(0.06))
                        .frame(width: 100, height: 100)
                        .scaleEffect(pulseAnimation ? 1.15 : 1)
                        .opacity(pulseAnimation ? 0.3 : 0.6)

                    Circle()
                        .fill(Theme.Colors.teslaRed.opacity(0.1))
                        .frame(width: 70, height: 70)

                    ProgressView()
                        .scaleEffect(1.3)
                        .tint(Theme.Colors.teslaRed.opacity(0.8))
                }

                VStack(spacing: Theme.Spacing.sm) {
                    Text(message)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text("This may take a moment")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Theme.Colors.background.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.teslaRed.opacity(0.04),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 300
                )
                .ignoresSafeArea()
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                pulseAnimation = true
            }
        }
    }
}

// MARK: - Preview View

private struct TeslaImportPreviewView: View {
    let rides: [TeslaRide]
    let stats: TeslaImportStats?
    let onImport: () -> Void
    let onCancel: () -> Void
    @Environment(\.appLayoutContext) private var layout

    var body: some View {
        Group {
            if layout.isExpanded {
                HStack(spacing: 0) {
                    VStack(spacing: Theme.Spacing.md) {
                        if let stats = stats {
                            StatsHeaderView(stats: stats)
                        }
                        actionButtons
                    }
                    .frame(width: 360, alignment: .top)
                    .padding(Theme.Spacing.md)

                    ridesList
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    // Stats header
                    if let stats = stats {
                        StatsHeaderView(stats: stats)
                    }

                    ridesList
                    actionButtons
                }
            }
        }
        .background(Theme.Colors.background)
    }

    private var ridesList: some View {
        List {
            Section {
                ForEach(rides.prefix(50)) { ride in
                    TripRowView(ride: ride)
                }

                if rides.count > 50 {
                    HStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(Theme.Colors.textMuted)
                        Text("And \(rides.count - 50) more trips")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                    .listRowBackground(Color.white.opacity(0.03))
                }
            } header: {
                Text("Trips to Sync")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .textCase(nil)
            }
            .listRowBackground(Color.white.opacity(0.03))
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var actionButtons: some View {
        VStack(spacing: Theme.Spacing.md) {
            Button(action: onImport) {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Sync \(rides.count) Trips")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
            .buttonStyle(.plain)

            Button(action: onCancel) {
                Text("Cancel")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding()
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
        }
    }
}

private struct StatsHeaderView: View {
    let stats: TeslaImportStats

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            HStack(spacing: 0) {
                StatItem(value: "\(stats.totalTrips)", label: "Trips", icon: "road.lanes")
                StatItem(value: stats.formattedTotalMiles, label: "Miles", icon: "point.topleft.down.to.point.bottomright.curvepath")
                StatItem(value: stats.formattedTotalSpent, label: "Spent", icon: "dollarsign.circle")
                StatItem(value: "\(stats.uniqueVehicles)", label: "Vehicles", icon: "car.fill")
            }

            if stats.firstTripDate != nil {
                Text(stats.formattedDateRange)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.vertical, Theme.Spacing.xs)
                    .background(Color.white.opacity(0.04))
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, Theme.Spacing.lg)
        .background {
            ZStack {
                Theme.Colors.cardBackground

                LinearGradient(
                    colors: [
                        Theme.Colors.teslaRed.opacity(0.06),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }
}

private struct StatItem: View {
    let value: String
    let label: String
    var icon: String = ""

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.Colors.textPrimary)

            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TripRowView: View {
    let ride: TeslaRide

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(ride.formattedDate)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.Colors.textPrimary)

                HStack(spacing: Theme.Spacing.sm) {
                    if let plate = ride.licensePlate {
                        Text(plate)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }

                    if let model = ride.vehicleModel {
                        Text(model)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: Theme.Spacing.xs) {
                Text(ride.formattedDistance)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(ride.formattedCost)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}

// MARK: - Success View

private struct TeslaImportSuccessView: View {
    let result: TeslaImportResult
    let onDone: () -> Void

    @State private var animateIn = false

    var body: some View {
        AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
            VStack(spacing: Theme.Spacing.xl) {
            Spacer()

            // Animated success icon
            ZStack {
                Circle()
                    .fill(Theme.Colors.available.opacity(0.08))
                    .frame(width: 130, height: 130)

                Circle()
                    .fill(Theme.Colors.available.opacity(0.15))
                    .frame(width: 100, height: 100)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(Theme.Colors.available)
            }
            .scaleEffect(animateIn ? 1 : 0.5)
            .opacity(animateIn ? 1 : 0)

            VStack(spacing: Theme.Spacing.sm) {
                Text("Sync Complete!")
                    .font(Theme.Typography.title)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text("\(result.importedCount) new trip\(result.importedCount == 1 ? "" : "s") imported")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .opacity(animateIn ? 1 : 0)
            .offset(y: animateIn ? 0 : 10)

            // Results details
            VStack(spacing: Theme.Spacing.sm) {
                if result.skippedCount > 0 {
                    ResultRow(
                        icon: "arrow.uturn.right.circle",
                        iconColor: Theme.Colors.textMuted,
                        text: "Skipped \(result.skippedCount) already imported"
                    )
                }

                if result.deletedCount > 0 {
                    ResultRow(
                        icon: "arrow.triangle.2.circlepath.circle",
                        iconColor: Theme.Colors.waymoBlue,
                        text: "Replaced \(result.deletedCount) previous imports"
                    )
                }

                if !result.newVehicles.isEmpty {
                    ResultRow(
                        icon: "car.circle.fill",
                        iconColor: Theme.Colors.teslaRed,
                        text: "\(result.newVehicles.count) new vehicle\(result.newVehicles.count == 1 ? "" : "s") added"
                    )
                }

                if let unmatchedVins = result.unmatchedVins, unmatchedVins > 0 {
                    ResultRow(
                        icon: "exclamationmark.triangle",
                        iconColor: Theme.Colors.teslaAmber,
                        text: "\(unmatchedVins) trips with unknown vehicles"
                    )
                }
            }
            .padding(Theme.Spacing.lg)
            .liquidGlass(cornerRadius: Theme.CornerRadius.xl)
            .padding(.horizontal)
            .opacity(animateIn ? 1 : 0)
            .offset(y: animateIn ? 0 : 15)

                Spacer()

                Button(action: onDone) {
                    Text("Done")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .padding(.bottom, Theme.Spacing.xl)
            }
        }
        .background {
            ZStack {
                Theme.Colors.background.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.available.opacity(0.06),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 400
                )
                .ignoresSafeArea()
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.1)) {
                animateIn = true
            }
            Haptics.success()
        }
    }
}

private struct ResultRow: View {
    let icon: String
    var iconColor: Color = Theme.Colors.textSecondary
    let text: String

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(iconColor)
                .frame(width: 24)

            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.Colors.textSecondary)

            Spacer()
        }
    }
}

// MARK: - Error View

private struct TeslaImportErrorView: View {
    let message: String
    let onRetry: () -> Void

    @State private var animateIn = false

    var body: some View {
        AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
            VStack(spacing: Theme.Spacing.xl) {
            Spacer()

            // Error icon
            ZStack {
                Circle()
                    .fill(Theme.Colors.teslaAmber.opacity(0.08))
                    .frame(width: 120, height: 120)

                Circle()
                    .fill(Theme.Colors.teslaAmber.opacity(0.12))
                    .frame(width: 88, height: 88)

                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.Colors.teslaAmber)
            }
            .scaleEffect(animateIn ? 1 : 0.8)
            .opacity(animateIn ? 1 : 0)

            VStack(spacing: Theme.Spacing.sm) {
                Text("Sync Failed")
                    .font(Theme.Typography.title)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(message)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.Spacing.xl)
            }
            .opacity(animateIn ? 1 : 0)
            .offset(y: animateIn ? 0 : 10)

                Spacer()

                Button(action: onRetry) {
                    HStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Try Again")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .padding(.bottom, Theme.Spacing.xl)
            }
        }
        .background {
            ZStack {
                Theme.Colors.background.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.teslaAmber.opacity(0.05),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 400
                )
                .ignoresSafeArea()
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.1)) {
                animateIn = true
            }
            Haptics.error()
        }
    }
}

#Preview {
    TeslaImportView()
}
