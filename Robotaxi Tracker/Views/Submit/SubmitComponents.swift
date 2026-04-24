//
//  SubmitComponents.swift
//  Robotaxi Tracker
//
//  Shared UI components for the submission flow.
//

import SwiftUI

// MARK: - Provider Selection Button

struct SubmitProviderButton: View {
    let provider: VehicleProvider
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: provider.iconName)
                    .font(.system(size: 16, weight: .medium))

                Text(provider.displayName)
                    .font(Theme.Typography.subheadline)
                    .fontWeight(.medium)
            }
            .foregroundStyle(isSelected ? .black : Theme.Colors.textSecondary)
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.vertical, Theme.Spacing.md)
            .background(isSelected ? provider.gradient : LinearGradient(colors: [Theme.Colors.cardBackground], startPoint: .leading, endPoint: .trailing))
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            .overlay {
                if !isSelected {
                    RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                        .strokeBorder(Theme.Colors.border, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Service Area Selection Chip

struct SubmitAreaChip: View {
    let name: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Text(name)
                .font(Theme.Typography.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(isSelected ? .black : Theme.Colors.textSecondary)
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.vertical, Theme.Spacing.md)
                .background(isSelected ? Color.white : Theme.Colors.glass)
                .clipShape(Capsule())
                .overlay {
                    if !isSelected {
                        Capsule()
                            .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Success View

struct SubmitSuccessView: View {
    let title: String
    let message: String
    let detail: String?
    let detailIcon: String?
    let detailColor: Color
    let onDismiss: () -> Void

    init(
        title: String,
        message: String,
        detail: String? = nil,
        detailIcon: String? = nil,
        detailColor: Color = Theme.Colors.teslaAmber,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.detail = detail
        self.detailIcon = detailIcon
        self.detailColor = detailColor
        self.onDismiss = onDismiss
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer()

            // Success animation
            ZStack {
                Circle()
                    .fill(Theme.Colors.available.opacity(0.1))
                    .frame(width: 120, height: 120)

                Circle()
                    .fill(Theme.Colors.available.opacity(0.2))
                    .frame(width: 90, height: 90)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(Theme.Colors.available)
            }

            VStack(spacing: Theme.Spacing.sm) {
                Text(title)
                    .font(Theme.Typography.title2)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text(message)
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.Spacing.xl)

                if let detail = detail {
                    HStack(spacing: Theme.Spacing.sm) {
                        if let icon = detailIcon {
                            Image(systemName: icon)
                                .foregroundStyle(detailColor)
                        }

                        Text(detail)
                            .font(Theme.Typography.subheadline)
                            .foregroundStyle(detailColor)
                    }
                    .padding(.top, Theme.Spacing.sm)
                }
            }

            Spacer()

            Button {
                Haptics.selection()
                onDismiss()
            } label: {
                Text("Done")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
            .padding(.horizontal, Theme.Spacing.lg)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
        .onAppear {
            Haptics.success()
        }
    }
}
