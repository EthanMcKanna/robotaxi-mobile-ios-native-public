//
//  LeaderboardRowView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// A single row in the leaderboard displaying user info and stats
struct LeaderboardRowView: View {
    let entry: LeaderboardEntry
    let category: LeaderboardCategory
    let valueText: String
    let categoryLabel: String

    private var username: String? {
        entry.username ?? entry.twitterUsername
    }

    private var shareURL: URL? {
        guard let username = username else { return nil }
        return URL(string: "\(AppConfig.apiURL)/u/\(username)")
    }

    private var categoryTint: Color {
        switch category {
        case .vehicles:
            return Theme.Colors.teslaAmber
        case .trips:
            return Theme.Colors.waymoBlue
        case .miles:
            return Theme.Colors.goldPrimary
        }
    }

    private var rowTint: Color {
        entry.rank <= 3 ? categoryTint : Theme.Colors.goldPrimary
    }

    private var isTopRank: Bool {
        entry.rank <= 3
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Rank Badge
            RankBadgeView(rank: entry.rank)

            // Avatar
            AvatarView(
                avatarUrl: entry.shouldShowAvatar ? entry.avatarUrl : nil,
                displayName: entry.displayName,
                username: entry.username,
                size: 44
            )

            // Name and Username
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayNameOrUsername)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)

                if let username = entry.username, entry.displayName != nil {
                    Text("@\(username)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Colors.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Stats Value
            VStack(alignment: .trailing, spacing: 2) {
                Text(valueText)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(categoryLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            // Chevron
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.06))
                .clipShape(Circle())
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .overlay(alignment: .topTrailing) {
            if isTopRank {
                Capsule()
                    .fill(rowTint.opacity(0.85))
                    .frame(width: 8, height: 8)
                    .padding(Theme.Spacing.md)
            }
        }
        .liquidGlass()
        .contextMenu {
            // Copy Username
            if let username = username {
                Button {
                    UIPasteboard.general.string = "@\(username)"
                } label: {
                    Label("Copy Username", systemImage: "at")
                }
            }

            // Copy Stats
            Button {
                UIPasteboard.general.string = "\(valueText) \(categoryLabel)"
            } label: {
                Label("Copy Stats", systemImage: "doc.on.doc")
            }

            Divider()

            // Share
            if let shareURL = shareURL {
                ShareLink(item: shareURL) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
        }
    }
}

#Preview {
    VStack(spacing: Theme.Spacing.sm) {
        LeaderboardRowView(
            entry: LeaderboardEntry(
                userId: "1",
                username: "johndoe",
                twitterUsername: nil,
                displayName: "John Doe",
                avatarUrl: nil,
                avatarSource: nil,
                vehiclesApproved: 125,
                tripsApproved: 45,
                milesContributed: 1234.5,
                totalContributions: 170,
                rank: 1
            ),
            category: .vehicles,
            valueText: "125",
            categoryLabel: "vehicles"
        )

        LeaderboardRowView(
            entry: LeaderboardEntry(
                userId: "2",
                username: "jane",
                twitterUsername: nil,
                displayName: nil,
                avatarUrl: nil,
                avatarSource: nil,
                vehiclesApproved: 98,
                tripsApproved: 32,
                milesContributed: 890.0,
                totalContributions: 130,
                rank: 4
            ),
            category: .trips,
            valueText: "32",
            categoryLabel: "trips"
        )
    }
    .padding()
    .background(Theme.Colors.background)
}
