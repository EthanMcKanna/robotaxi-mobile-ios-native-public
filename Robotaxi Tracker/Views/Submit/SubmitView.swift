//
//  SubmitView.swift
//  Robotaxi Tracker
//
//  Main submission hub with clean action selection cards.
//

import SwiftUI

struct SubmitView: View {
    @Environment(AuthService.self) private var authService
    @Environment(\.appLayoutContext) private var layout
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAction: SubmissionType?
    @State private var showingSignIn = false
    @State private var showingTeslaSyncSetup = false
    @State private var animateCards = false
    @State private var teslaConnected = false

    private var isSignedIn: Bool {
        authService.isAuthenticated
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.Colors.background
                    .ignoresSafeArea()

                ScrollView {
                    AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                        VStack(spacing: 0) {
                            // Header
                            headerView
                                .padding(.top, Theme.Spacing.md)
                                .padding(.bottom, Theme.Spacing.lg)

                            if isSignedIn {
                                syncHeaderView
                                    .padding(.bottom, Theme.Spacing.lg)

                                // Action cards
                                actionCardsView
                            } else {
                                // Sign in prompt
                                signInPromptView
                            }

                            Spacer(minLength: 40)
                        }
                    }
                }
            }
            .navigationTitle("Contribute")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingSignIn) {
                SignInView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationSizing(.form)
            }
            .sheet(isPresented: $showingTeslaSyncSetup, onDismiss: {
                Task {
                    await refreshTeslaConnectionState()
                }
            }) {
                TeslaImportView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .navigationDestination(item: $selectedAction) { action in
                switch action {
                case .spotVehicle:
                    VehicleSpottingView()
                case .logTrip:
                    TripLoggingView()
                case .importTesla:
                    TeslaImportView()
                }
            }
            .onAppear {
                withAnimation(Theme.Animation.slow.delay(0.1)) {
                    animateCards = true
                }
                Task {
                    await refreshTeslaConnectionState()
                }
            }
            .onChange(of: isSignedIn) { _, _ in
                Task {
                    await refreshTeslaConnectionState()
                }
            }
        }
    }

    // MARK: - Header

    private var headerView: some View {
        VStack(spacing: Theme.Spacing.sm) {
            Text("Help track autonomous vehicles")
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Action Cards

    private var actionCardsView: some View {
        let visibleActions = SubmissionType.allCases.filter { $0 != .importTesla }
        if layout.isExpanded {
            return AnyView(
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: Theme.Spacing.md) {
                    ForEach(Array(visibleActions.enumerated()), id: \.element.id) { index, action in
                        ActionCard(
                            action: action,
                            isAnimated: animateCards,
                            delay: Double(index) * 0.1
                        ) {
                            Haptics.selection()
                            selectedAction = action
                        }
                    }
                }
            )
        }

        return AnyView(
            VStack(spacing: Theme.Spacing.md) {
                ForEach(Array(visibleActions.enumerated()), id: \.element.id) { index, action in
                    ActionCard(
                        action: action,
                        isAnimated: animateCards,
                        delay: Double(index) * 0.1
                    ) {
                        Haptics.selection()
                        selectedAction = action
                    }
                }
            }
        )
    }

    // MARK: - Tesla Sync Promo

    private var syncHeaderView: some View {
        VStack(spacing: Theme.Spacing.md) {
            teslaSyncHeaderView
        }
    }

    private var teslaSyncHeaderView: some View {
        Group {
            if teslaConnected {
                compactTeslaSyncView
            } else {
                teslaSyncPromoView
            }
        }
    }

    private var teslaSyncPromoView: some View {
        Button {
            Haptics.selection()
            showingTeslaSyncSetup = true
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack(alignment: .top) {
                    // Tesla icon
                    ZStack {
                        Circle()
                            .fill(Theme.Colors.teslaRed.opacity(0.15))
                            .frame(width: 40, height: 40)

                        TeslaLogo(size: 18, color: Theme.Colors.teslaRed)
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Tesla Ride Sync")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.Colors.textPrimary)

                        Text("Auto-import your robotaxi rides")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }

                    Spacer()

                    Text("New")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.Colors.teslaRed.opacity(0.8))
                        .clipShape(Capsule())
                }

                // CTA row
                HStack {
                    Text("Set Up Tesla Sync")
                        .font(.system(size: 15, weight: .semibold))

                    Spacer()

                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, Theme.Spacing.lg)
                .frame(height: 44)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
            .padding(Theme.Spacing.lg)
            .background {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                    .fill(.ultraThinMaterial)
                    .opacity(0.4)
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Theme.Colors.teslaRed.opacity(0.12),
                                        Theme.Colors.teslaRed.opacity(0.04)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Theme.Colors.teslaRed.opacity(0.3),
                                Color.white.opacity(0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
    }

    private var compactTeslaSyncView: some View {
        Button {
            Haptics.selection()
            showingTeslaSyncSetup = true
        } label: {
            HStack(spacing: Theme.Spacing.md) {
                ZStack {
                    Circle()
                        .fill(Theme.Colors.available.opacity(0.15))
                        .frame(width: 36, height: 36)

                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.Colors.available)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Tesla Sync Active")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("Tap to manage or sync new rides")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundStyle(Theme.Colors.textMuted)
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding(Theme.Spacing.lg)
            .liquidGlass(cornerRadius: Theme.CornerRadius.xl, tint: Theme.Colors.available)
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func refreshTeslaConnectionState() async {
        guard isSignedIn else {
            teslaConnected = false
            return
        }
        teslaConnected = await TeslaAuthService.shared.hasStoredCredentials()
    }

    // MARK: - Sign In Prompt

    private var signInPromptView: some View {
        VStack(spacing: Theme.Spacing.xl) {
            VStack(spacing: Theme.Spacing.md) {
                ZStack {
                    Circle()
                        .fill(Theme.Colors.textMuted.opacity(0.1))
                        .frame(width: 64, height: 64)

                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 28))
                        .foregroundStyle(Theme.Colors.textMuted)
                }

                Text("Sign in to contribute")
                    .font(Theme.Typography.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text("Join the community and help track robotaxis in your area")
                    .font(Theme.Typography.subheadline)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, Theme.Spacing.lg)

            Button {
                Haptics.selection()
                showingSignIn = true
            } label: {
                Text("Sign In")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
        }
        .padding(Theme.Spacing.xl)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
    }
}

// MARK: - Action Card

private struct ActionCard: View {
    let action: SubmissionType
    let isAnimated: Bool
    let delay: Double
    let onTap: () -> Void

    @State private var isPressed = false

    var body: some View {
        Button {
            Haptics.impact(.light)
            onTap()
        } label: {
            HStack(spacing: Theme.Spacing.lg) {
                // Icon
                ZStack {
                    Circle()
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 48, height: 48)

                    Image(systemName: action.icon)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                // Content
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text(action.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text(action.subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer()

                // Arrow
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .padding(Theme.Spacing.lg)
            .background(Theme.Colors.glass)
            .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                    .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
            }
            .scaleEffect(isPressed ? 0.98 : 1)
            .opacity(isAnimated ? 1 : 0)
            .offset(y: isAnimated ? 0 : 15)
            .animation(Theme.Animation.spring.delay(delay), value: isAnimated)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    withAnimation(Theme.Animation.fast) {
                        isPressed = true
                    }
                }
                .onEnded { _ in
                    withAnimation(Theme.Animation.fast) {
                        isPressed = false
                    }
                }
        )
    }
}

#Preview {
    SubmitView()
        .environment(AuthService.shared)
        .preferredColorScheme(.dark)
}
