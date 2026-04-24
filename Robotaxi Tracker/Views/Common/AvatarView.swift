//
//  AvatarView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// Reusable avatar component with image loading and fallback to initials
struct AvatarView: View {
    let avatarUrl: String?
    let displayName: String?
    let username: String?
    let size: CGFloat
    let showBadge: Bool
    let isAdmin: Bool

    init(
        avatarUrl: String? = nil,
        displayName: String? = nil,
        username: String? = nil,
        size: CGFloat = 60,
        showBadge: Bool = false,
        isAdmin: Bool = false
    ) {
        self.avatarUrl = avatarUrl
        self.displayName = displayName
        self.username = username
        self.size = size
        self.showBadge = showBadge
        self.isAdmin = isAdmin
    }

    /// Initialize from a User object
    init(user: User, size: CGFloat = 60, showBadge: Bool = false) {
        self.avatarUrl = user.shouldShowAvatar ? user.avatarUrl : nil
        self.displayName = user.displayName
        self.username = user.username
        self.size = size
        self.showBadge = showBadge
        self.isAdmin = user.isAdmin
    }

    /// Initialize from a ProfileUser object
    init(profileUser: ProfileUser, size: CGFloat = 60, showBadge: Bool = false) {
        self.avatarUrl = profileUser.avatarUrl
        self.displayName = profileUser.displayName
        self.username = profileUser.username
        self.size = size
        self.showBadge = showBadge
        self.isAdmin = profileUser.isAdmin
    }

    private var initials: String {
        let name = displayName ?? username ?? ""
        let components = name.split(separator: " ")
        if components.count >= 2 {
            return String(components[0].prefix(1) + components[1].prefix(1)).uppercased()
        } else if let first = name.first {
            return String(first).uppercased()
        }
        return "?"
    }

    var body: some View {
        Group {
            if let urlString = avatarUrl, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        placeholderView
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    case .failure:
                        initialsView
                    @unknown default:
                        placeholderView
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                initialsView
            }
        }
    }

    private var placeholderView: some View {
        Circle()
            .fill(Theme.Colors.cardBackground)
            .frame(width: size, height: size)
            .overlay {
                ProgressView()
                    .tint(Theme.Colors.goldPrimary)
            }
    }

    private var initialsView: some View {
        Circle()
            .fill(gradientForInitials)
            .frame(width: size, height: size)
            .overlay {
                Text(initials)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }

    /// Generate a consistent gradient based on the name
    private var gradientForInitials: LinearGradient {
        let name = displayName ?? username ?? "?"
        let hash = abs(name.hashValue)

        // Define color pairs for gradients
        let gradients: [(Color, Color)] = [
            (Color(red: 0.83, green: 0.69, blue: 0.22), Color(red: 0.6, green: 0.5, blue: 0.15)), // Gold
            (Color(red: 0.8, green: 0.2, blue: 0.2), Color(red: 0.5, green: 0.1, blue: 0.1)), // Red
            (Color(red: 0.2, green: 0.6, blue: 0.8), Color(red: 0.1, green: 0.4, blue: 0.6)), // Blue
            (Color(red: 0.2, green: 0.7, blue: 0.4), Color(red: 0.1, green: 0.5, blue: 0.3)), // Green
            (Color(red: 0.6, green: 0.3, blue: 0.7), Color(red: 0.4, green: 0.2, blue: 0.5)), // Purple
            (Color(red: 0.9, green: 0.5, blue: 0.2), Color(red: 0.7, green: 0.3, blue: 0.1)), // Orange
            (Color(red: 0.0, green: 0.66, blue: 0.59), Color(red: 0.0, green: 0.46, blue: 0.42)), // Teal (Waymo)
        ]

        let index = hash % gradients.count
        let colors = gradients[index]

        return LinearGradient(
            colors: [colors.0, colors.1],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 20) {
        // With avatar URL
        AvatarView(
            avatarUrl: "https://pbs.twimg.com/profile_images/1234/photo.jpg",
            displayName: "Test User",
            size: 80
        )

        // Without avatar (initials)
        AvatarView(
            displayName: "John Doe",
            size: 80
        )

        // Admin with badge
        AvatarView(
            displayName: "Admin User",
            size: 80,
            showBadge: true,
            isAdmin: true
        )

        // Single name
        AvatarView(
            username: "testuser",
            size: 60
        )
    }
    .padding()
    .background(Theme.Colors.background)
}
