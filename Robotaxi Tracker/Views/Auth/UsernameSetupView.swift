//
//  UsernameSetupView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// View for Google/Apple users to set their username during onboarding
struct UsernameSetupView: View {
    @Environment(AuthService.self) private var authService

    @State private var username = ""
    @State private var displayName = ""
    @State private var isCheckingAvailability = false
    @State private var availabilityResult: UsernameAvailability?
    @State private var localValidation: ValidationResult?
    @State private var isSubmitting = false
    @State private var showError = false
    @State private var errorMessage = ""

    @FocusState private var isUsernameFocused: Bool

    // Debounce timer for availability check
    @State private var checkTask: Task<Void, Never>?

    private var canSubmit: Bool {
        localValidation?.isValid == true &&
        availabilityResult?.available == true &&
        !isSubmitting &&
        !isCheckingAvailability
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.Colors.background
                    .ignoresSafeArea()

                ScrollView {
                    AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
                        VStack(spacing: Theme.Spacing.xxxl) {
                            // Header
                            VStack(spacing: Theme.Spacing.lg) {
                                Image(systemName: "person.crop.circle.badge.plus")
                                    .font(.system(size: 60))
                                    .foregroundStyle(Theme.Gradients.gold)

                                Text("Choose Your Username")
                                    .font(Theme.Typography.title)
                                    .foregroundStyle(Theme.Colors.textPrimary)

                                Text("Your username is how other users will find and identify you.")
                                    .font(Theme.Typography.subheadline)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                            }
                            .padding(.top, Theme.Spacing.xxxl)

                            // Username Input
                            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                                Text("Username")
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(Theme.Colors.textSecondary)

                                HStack {
                                    Text("@")
                                        .font(Theme.Typography.body)
                                        .foregroundStyle(Theme.Colors.textMuted)

                                    TextField("username", text: $username)
                                        .font(Theme.Typography.body)
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                        .focused($isUsernameFocused)
                                        .onChange(of: username) { _, newValue in
                                            validateAndCheckAvailability(newValue)
                                        }

                                    if isCheckingAvailability {
                                        ProgressView()
                                            .tint(Theme.Colors.goldPrimary)
                                            .scaleEffect(0.8)
                                    } else if let result = availabilityResult {
                                        Image(systemName: result.available ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundStyle(result.available ? .green : .red)
                                    }
                                }
                                .padding()
                                .background(Theme.Colors.cardBackground)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                                .overlay {
                                    RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                        .strokeBorder(borderColor, lineWidth: 1)
                                }

                                // Validation/Availability Message
                                if let validation = localValidation, !validation.isValid {
                                    Text(validation.reason ?? "Invalid username")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(.red)
                                } else if let availability = availabilityResult, !availability.available {
                                    Text(availability.reason ?? "Username is not available")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(.red)
                                } else if availabilityResult?.available == true {
                                    Text("Username is available!")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(.green)
                                }

                                // Username requirements
                                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                    Text("Requirements:")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textMuted)

                                    requirementRow("3-30 characters", met: username.count >= 3 && username.count <= 30)
                                    requirementRow("Starts with a letter", met: username.first?.isLetter == true)
                                    requirementRow("Only lowercase letters, numbers, underscores", met: isValidCharacters)
                                }
                                .padding(.top, Theme.Spacing.sm)
                            }
                            .padding(.horizontal, Theme.Spacing.xl)

                            // Display Name Input (Optional)
                            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                                HStack {
                                    Text("Display Name")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textSecondary)

                                    Text("(optional)")
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(Theme.Colors.textMuted)
                                }

                                TextField("Your Name", text: $displayName)
                                    .font(Theme.Typography.body)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                    .padding()
                                    .background(Theme.Colors.cardBackground)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                                            .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
                                    }

                                Text("This is how your name will appear on your profile")
                                    .font(Theme.Typography.caption)
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                            .padding(.horizontal, Theme.Spacing.xl)

                            Spacer(minLength: Theme.Spacing.xxxl)

                            // Submit Button
                            Button {
                                Haptics.impact(.light)
                                submitUsername()
                            } label: {
                                HStack {
                                    if isSubmitting {
                                        ProgressView()
                                            .tint(.black)
                                    } else {
                                        Text("Continue")
                                            .font(Theme.Typography.headline)
                                    }
                                }
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(canSubmit ? Theme.Colors.goldPrimary : Theme.Colors.goldPrimary.opacity(0.5))
                                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                            }
                            .disabled(!canSubmit)
                            .padding(.horizontal, Theme.Spacing.xl)
                            .padding(.bottom, Theme.Spacing.xl)
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .alert("Error", isPresented: $showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(errorMessage)
            }
            .onAppear {
                isUsernameFocused = true
            }
        }
    }

    // MARK: - Computed Properties

    private var borderColor: Color {
        if localValidation?.isValid == false {
            return .red
        } else if availabilityResult?.available == false {
            return .red
        } else if availabilityResult?.available == true {
            return .green
        }
        return Color.white.opacity(0.1)
    }

    private var isValidCharacters: Bool {
        let pattern = "^[a-z0-9_]*$"
        let regex = try? NSRegularExpression(pattern: pattern)
        let range = NSRange(username.startIndex..., in: username)
        return regex?.firstMatch(in: username, range: range) != nil
    }

    // MARK: - Helper Views

    @ViewBuilder
    private func requirementRow(_ text: String, met: Bool) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.caption2)
                .foregroundStyle(met ? .green : Theme.Colors.textMuted)

            Text(text)
                .font(Theme.Typography.caption)
                .foregroundStyle(met ? Theme.Colors.textSecondary : Theme.Colors.textMuted)
        }
    }

    // MARK: - Validation & Availability

    private func validateAndCheckAvailability(_ newUsername: String) {
        // Cancel any pending check
        checkTask?.cancel()

        // Normalize username
        let normalized = UsernameValidator.normalize(newUsername)

        // Update username to normalized version
        if normalized != newUsername {
            username = normalized
            return // Will re-trigger this function
        }

        // Clear previous results
        availabilityResult = nil

        // Validate locally first
        localValidation = UsernameValidator.validate(username)

        // Only check availability if locally valid
        guard localValidation?.isValid == true else { return }

        // Debounce the API check
        isCheckingAvailability = true
        checkTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms debounce

            guard !Task.isCancelled else { return }

            do {
                let result = try await APIClient.shared.checkUsernameAvailability(username)
                await MainActor.run {
                    if !Task.isCancelled {
                        availabilityResult = result
                        isCheckingAvailability = false
                    }
                }
            } catch {
                await MainActor.run {
                    if !Task.isCancelled {
                        isCheckingAvailability = false
                    }
                }
            }
        }
    }

    // MARK: - Submit

    private func submitUsername() {
        guard canSubmit else { return }

        isSubmitting = true

        Task {
            do {
                let trimmedDisplayName = displayName.trimmingCharacters(in: .whitespaces)
                try await authService.setUsername(
                    username,
                    displayName: trimmedDisplayName.isEmpty ? nil : trimmedDisplayName
                )
                Haptics.success()
            } catch {
                Haptics.error()
                errorMessage = error.localizedDescription
                showError = true
            }
            isSubmitting = false
        }
    }
}

#Preview {
    UsernameSetupView()
        .environment(AuthService.shared)
}
