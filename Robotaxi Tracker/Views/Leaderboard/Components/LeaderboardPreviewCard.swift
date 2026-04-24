//
//  LeaderboardPreviewCard.swift
//  Robotaxi Tracker
//

import SwiftUI

/// A card displayed on the home page linking to the full leaderboard
struct LeaderboardPreviewCard: View {
    @State private var viewModel = LeaderboardViewModel()
    private let maxPreviewRows = 3

    private var topTripEntries: [LeaderboardEntry] {
        Array(viewModel.entries.prefix(maxPreviewRows))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            HStack(spacing: Theme.Spacing.md) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.Colors.goldPrimary)
                    .frame(width: 40, height: 40)
                    .background(Theme.Colors.goldPrimary.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Leaderboards")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text("Riders with most trips")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .padding(8)
                    .background(Theme.Colors.glass)
                    .clipShape(Circle())
            }

            Group {
                if viewModel.isLoading && topTripEntries.isEmpty {
                    loadingRows
                } else if topTripEntries.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: Theme.Spacing.sm) {
                        ForEach(topTripEntries) { entry in
                            TopTripsPreviewRow(entry: entry)
                        }
                    }
                }
            }

            HStack(spacing: Theme.Spacing.xs) {
                Text("Open full leaderboard")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass()
        .task {
            guard viewModel.entries.isEmpty, !viewModel.isLoading else { return }
            viewModel.selectedTimeframe = .allTime
            await viewModel.selectCategory(.trips)
        }
    }

    private var loadingRows: some View {
        VStack(spacing: Theme.Spacing.sm) {
            ForEach(0..<maxPreviewRows, id: \.self) { _ in
                HStack(spacing: Theme.Spacing.sm) {
                    Circle()
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 32, height: 32)
                        .skeleton()

                    Circle()
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 30, height: 30)
                        .skeleton()

                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Theme.Colors.mutedBackground)
                            .frame(width: 110, height: 12)
                            .skeleton()
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Theme.Colors.mutedBackground)
                            .frame(width: 70, height: 10)
                            .skeleton()
                    }

                    Spacer()

                    RoundedRectangle(cornerRadius: 4)
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 34, height: 14)
                        .skeleton()
                }
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, Theme.Spacing.sm)
                .background(Color.white.opacity(0.03))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var emptyState: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 14))
                .foregroundStyle(Theme.Colors.textMuted)
            Text("Trips leaderboard preview unavailable")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.md)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

private struct TopTripsPreviewRow: View {
    let entry: LeaderboardEntry

    private var usernameHandle: String? {
        entry.username ?? entry.twitterUsername
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.sm) {
            RankBadgeView(rank: entry.rank)

            AvatarView(
                avatarUrl: entry.shouldShowAvatar ? entry.avatarUrl : nil,
                displayName: entry.displayName,
                username: usernameHandle,
                size: 30
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayNameOrUsername)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)

                if let handle = usernameHandle, entry.displayName != nil {
                    Text("@\(handle)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text("\(entry.tripsApproved)")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.Colors.textPrimary)
        }
        .padding(.horizontal, Theme.Spacing.sm)
        .padding(.vertical, Theme.Spacing.sm)
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
        }
    }
}

#Preview {
    VStack {
        LeaderboardPreviewCard()
    }
    .padding()
    .background(Theme.Colors.background)
}
