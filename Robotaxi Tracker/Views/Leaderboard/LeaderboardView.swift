//
//  LeaderboardView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// Main leaderboard view displaying top contributors
struct LeaderboardView: View {
    @Environment(AuthService.self) private var authService
    @State private var viewModel = LeaderboardViewModel()

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                VStack(spacing: Theme.Spacing.lg) {
                    // Header + Filters combined
                    headerAndFilters

                    // Content
                    if viewModel.isLoading && viewModel.entries.isEmpty {
                        loadingContent
                    } else if let error = viewModel.error {
                        errorContent(error)
                    } else if viewModel.entries.isEmpty {
                        emptyContent
                    } else {
                        leaderboardContent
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
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                EmptyView()
            }

            ToolbarItem(placement: .topBarTrailing) {
                toolbarFilterMenu
            }
        }
        .toolbarColorScheme(.dark, for: .navigationBar)
        .refreshable {
            await viewModel.refresh()
        }
        .task {
            await viewModel.loadData()
        }
        .onChange(of: viewModel.selectedCategory) { _, _ in
            Task { await viewModel.loadData() }
        }
        .onChange(of: viewModel.selectedTimeframe) { _, _ in
            Task { await viewModel.loadData() }
        }
        .onChange(of: viewModel.selectedVehicleMode) { _, _ in
            guard viewModel.selectedCategory == .vehicles else { return }
            Task { await viewModel.loadData() }
        }
    }

    // MARK: - Filter Section

    private var selectedCategoryTint: Color {
        Theme.Colors.textSecondary
    }

    private var headerAndFilters: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.goldPrimary)
                    .frame(width: 24, height: 24)
                    .background(Theme.Colors.goldPrimary.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 7))

                Text("Leaderboards")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer()

                if viewModel.isLoading && !viewModel.entries.isEmpty {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            SegmentedPicker(
                selection: $viewModel.selectedCategory,
                options: LeaderboardCategory.allCases,
                selectedTint: selectedCategoryTint
            ) { category in
                Label(category.displayName, systemImage: category.icon)
            }
        }
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.md)
        .liquidGlass()
    }

    private var toolbarFilterMenu: some View {
        Menu {
            Picker("Timeframe", selection: $viewModel.selectedTimeframe) {
                ForEach(LeaderboardTimeframe.allCases) { timeframe in
                    Text(timeframe.displayName).tag(timeframe)
                }
            }

            if viewModel.selectedCategory == .vehicles {
                Picker("Vehicle Attribution", selection: $viewModel.selectedVehicleMode) {
                    ForEach(LeaderboardVehicleMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel("Leaderboard Filters")
    }

    // MARK: - Leaderboard Content

    private var distanceUnit: DistanceUnit {
        authService.currentUser?.distanceUnits ?? .miles
    }

    private var leaderboardContent: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: 6) {
                Image(systemName: "medal.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.Colors.goldPrimary)

                Text("Top \(viewModel.entries.count) contributors")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .padding(.leading, Theme.Spacing.xs)

            VStack(spacing: Theme.Spacing.sm) {
                ForEach(viewModel.entries) { entry in
                    NavigationLink {
                        ProfileView(username: entry.username ?? entry.twitterUsername ?? "")
                    } label: {
                        LeaderboardRowView(
                            entry: entry,
                            category: viewModel.selectedCategory,
                            valueText: viewModel.getValue(for: entry, distanceUnit: distanceUnit),
                            categoryLabel: viewModel.categoryLabel(for: distanceUnit)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Loading Content

    private var loadingContent: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.Colors.textMuted)

                Text("Loading contributors")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .padding(.leading, Theme.Spacing.xs)

            VStack(spacing: Theme.Spacing.sm) {
                ForEach(0..<8, id: \.self) { _ in
                    loadingRow
                }
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: Theme.Spacing.md) {
            Circle()
                .fill(Theme.Colors.mutedBackground)
                .frame(width: 32, height: 32)
                .skeleton()

            Circle()
                .fill(Theme.Colors.mutedBackground)
                .frame(width: 44, height: 44)
                .skeleton()

            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(width: 120, height: 16)
                    .skeleton()

                RoundedRectangle(cornerRadius: 4)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(width: 80, height: 12)
                    .skeleton()
            }

            Spacer()

            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.Colors.mutedBackground)
                .frame(width: 50, height: 24)
                .skeleton()
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .liquidGlass()
    }

    // MARK: - Error Content

    private func errorContent(_ error: Error) -> some View {
        VStack(spacing: Theme.Spacing.lg) {
            Spacer()
                .frame(height: 40)

            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.Colors.textMuted)

            Text("Could not load leaderboard")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.Colors.textPrimary)

            Text(error.localizedDescription)
                .font(.system(size: 14))
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                Task { await viewModel.loadData() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))

                    Text("Try Again")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.sm)
                .background(Color.white.opacity(0.1))
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)

            Spacer()
                .frame(height: 40)
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.xl)
        .liquidGlass()
    }

    // MARK: - Empty Content

    private var emptyContent: some View {
        VStack(spacing: Theme.Spacing.lg) {
            Spacer()
                .frame(height: 40)

            Image(systemName: "trophy.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.Colors.textMuted)

            Text("No contributors yet")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.Colors.textPrimary)

            Text("Be the first to contribute!")
                .font(.system(size: 14))
                .foregroundStyle(Theme.Colors.textSecondary)

            Spacer()
                .frame(height: 40)
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.xl)
        .liquidGlass()
    }
}

// MARK: - Segmented Picker

/// A custom segmented control with sliding indicator and haptic feedback
struct SegmentedPicker<Option: Identifiable & Equatable, Content: View>: View {
    @Binding var selection: Option
    let options: [Option]
    var selectedTint: Color = Theme.Colors.goldPrimary
    @ViewBuilder let content: (Option) -> Content

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                segmentButton(for: option)
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.large))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.large)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        }
    }

    private func segmentButton(for option: Option) -> some View {
        let isSelected = selection == option

        return Button {
            guard selection != option else { return }
            Haptics.impact(.light)
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                selection = option
            }
        } label: {
            content(option)
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                            .fill(selectedTint.opacity(0.22))
                            .overlay {
                                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                            }
                            .matchedGeometryEffect(id: "segment", in: namespace)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack {
        LeaderboardView()
    }
}
