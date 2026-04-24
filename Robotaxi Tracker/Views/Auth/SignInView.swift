//
//  SignInView.swift
//  Robotaxi Tracker
//

import SwiftUI
import AuthenticationServices

struct SignInView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthService.self) private var authService

    @State private var loadingProvider: AuthProvider?
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var appeared = false

    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                Color.black
                    .ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.textSecondary.opacity(0.08),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 500
                )
                .ignoresSafeArea()

                // Content
                AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
                    VStack(spacing: 0) {
                        Spacer()

                        // App logo and branding
                        VStack(spacing: Theme.Spacing.lg) {
                            Image("app-logo")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 100, height: 100)
                                .clipShape(RoundedRectangle(cornerRadius: 24))
                                .shadow(color: Color.white.opacity(0.08), radius: 20, x: 0, y: 8)
                                .opacity(appeared ? 1 : 0)
                                .scaleEffect(appeared ? 1 : 0.9)

                            VStack(spacing: Theme.Spacing.sm) {
                                Text("Robotaxi Tracker")
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.Colors.textPrimary)

                                Text("Track the autonomous vehicle revolution")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Theme.Colors.textMuted)
                                    .multilineTextAlignment(.center)
                            }
                            .opacity(appeared ? 1 : 0)
                            .offset(y: appeared ? 0 : 8)
                        }

                        Spacer()
                        Spacer()

                        // Sign in buttons
                        VStack(spacing: Theme.Spacing.sm) {
                            // Apple Sign In
                            SignInWithAppleButton(
                                onRequest: { request in
                                    request.requestedScopes = [.fullName, .email]
                                },
                                onCompletion: handleAppleSignIn
                            )
                            .signInWithAppleButtonStyle(.white)
                            .frame(height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .disabled(loadingProvider != nil)
                            .opacity(loadingProvider != nil && loadingProvider != .apple ? 0.5 : 1)
                            .overlay {
                                if loadingProvider == .apple {
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(Color.white)
                                    ProgressView()
                                        .tint(.black)
                                }
                            }

                            // Google Sign In
                            Button {
                                signInWithGoogle()
                            } label: {
                                HStack(spacing: 10) {
                                    if loadingProvider == .google {
                                        ProgressView()
                                            .tint(.black)
                                    } else {
                                        GoogleColorLogo()
                                            .frame(width: 18, height: 18)
                                    }

                                    Text("Continue with Google")
                                        .font(.system(size: 17, weight: .semibold))
                                }
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .disabled(loadingProvider != nil)
                            .opacity(loadingProvider != nil && loadingProvider != .google ? 0.5 : 1)

                            // Twitter/X Sign In
                            Button {
                                signInWithTwitter()
                            } label: {
                                HStack(spacing: 10) {
                                    if loadingProvider == .twitter {
                                        ProgressView()
                                            .tint(.black)
                                    } else {
                                        Text("𝕏")
                                            .font(.system(size: 18, weight: .black))
                                    }

                                    Text("Continue with X")
                                        .font(.system(size: 17, weight: .semibold))
                                }
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .disabled(loadingProvider != nil)
                            .opacity(loadingProvider != nil && loadingProvider != .twitter ? 0.5 : 1)
                        }
                        .padding(.horizontal, Theme.Spacing.xl)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 12)

                        // Terms and Privacy
                        VStack(spacing: 4) {
                            Text("By signing in, you agree to our")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.Colors.textMuted)

                            HStack(spacing: 4) {
                                Link("Terms of Service", destination: URL(string: "\(AppConfig.apiURL)/terms")!)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Theme.Colors.textSecondary)

                                Text("and")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.Colors.textMuted)

                                Link("Privacy Policy", destination: URL(string: "\(AppConfig.apiURL)/privacy")!)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                        }
                        .multilineTextAlignment(.center)
                        .padding(.top, Theme.Spacing.lg)
                        .padding(.bottom, Theme.Spacing.xl)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") {
                        Haptics.selection()
                        dismiss()
                    }
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .disabled(loadingProvider != nil)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .alert("Sign In Error", isPresented: $showError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(errorMessage)
            }
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) {
                    appeared = true
                }
            }
        }
    }

    // MARK: - Sign In Methods

    private func signInWithTwitter() {
        Haptics.impact(.light)
        loadingProvider = .twitter
        Task {
            do {
                try await authService.signInWithTwitter()
                Haptics.success()
                dismiss()
            } catch {
                handleError(error)
            }
            loadingProvider = nil
        }
    }

    private func signInWithGoogle() {
        Haptics.impact(.light)
        loadingProvider = .google
        Task {
            do {
                try await authService.signInWithGoogle()
                Haptics.success()
                dismiss()
            } catch {
                handleError(error)
            }
            loadingProvider = nil
        }
    }

    private func handleAppleSignIn(result: Result<ASAuthorization, Error>) {
        Haptics.impact(.light)
        loadingProvider = .apple
        Task {
            switch result {
            case .success(let authorization):
                if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                    do {
                        try await authService.signInWithApple(credential: credential)
                        Haptics.success()
                        dismiss()
                    } catch {
                        handleError(error)
                    }
                }
            case .failure(let error):
                // Don't show error for user cancellation
                if (error as? ASAuthorizationError)?.code != .canceled {
                    handleError(error)
                }
            }
            loadingProvider = nil
        }
    }

    private func handleError(_ error: Error) {
        Haptics.error()
        errorMessage = error.localizedDescription
        showError = true
    }
}

// MARK: - Google Color Logo (from official SVG)

struct GoogleColorLogo: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 48.0
            Canvas { ctx, _ in
                // Yellow base
                let yellow = Path { p in
                    p.move(to: CGPoint(x: 43.611 * s, y: 20.083 * s))
                    p.addLine(to: CGPoint(x: 42 * s, y: 20 * s))
                    p.addLine(to: CGPoint(x: 42 * s, y: 20 * s))
                    p.addLine(to: CGPoint(x: 24 * s, y: 20 * s))
                    p.addLine(to: CGPoint(x: 24 * s, y: 28 * s))
                    p.addLine(to: CGPoint(x: 35.303 * s, y: 28 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 36 * s),
                               control1: CGPoint(x: 33.654 * s, y: 32.657 * s),
                               control2: CGPoint(x: 29.223 * s, y: 36 * s))
                    p.addCurve(to: CGPoint(x: 12 * s, y: 24 * s),
                               control1: CGPoint(x: 17.373 * s, y: 36 * s),
                               control2: CGPoint(x: 12 * s, y: 30.627 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 12 * s),
                               control1: CGPoint(x: 12 * s, y: 17.373 * s),
                               control2: CGPoint(x: 17.373 * s, y: 12 * s))
                    p.addCurve(to: CGPoint(x: 31.961 * s, y: 15.039 * s),
                               control1: CGPoint(x: 27.059 * s, y: 12 * s),
                               control2: CGPoint(x: 29.842 * s, y: 13.154 * s))
                    p.addLine(to: CGPoint(x: 37.618 * s, y: 9.382 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 4 * s),
                               control1: CGPoint(x: 34.046 * s, y: 6.053 * s),
                               control2: CGPoint(x: 29.268 * s, y: 4 * s))
                    p.addCurve(to: CGPoint(x: 4 * s, y: 24 * s),
                               control1: CGPoint(x: 12.955 * s, y: 4 * s),
                               control2: CGPoint(x: 4 * s, y: 12.955 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 44 * s),
                               control1: CGPoint(x: 4 * s, y: 35.045 * s),
                               control2: CGPoint(x: 12.955 * s, y: 44 * s))
                    p.addCurve(to: CGPoint(x: 44 * s, y: 24 * s),
                               control1: CGPoint(x: 35.045 * s, y: 44 * s),
                               control2: CGPoint(x: 44 * s, y: 35.045 * s))
                    p.addCurve(to: CGPoint(x: 43.611 * s, y: 20.083 * s),
                               control1: CGPoint(x: 44 * s, y: 22.659 * s),
                               control2: CGPoint(x: 43.862 * s, y: 21.35 * s))
                    p.closeSubpath()
                }
                ctx.fill(yellow, with: .color(Color(hex: "FFC107")))

                // Red top-left
                let red = Path { p in
                    p.move(to: CGPoint(x: 6.306 * s, y: 14.691 * s))
                    p.addLine(to: CGPoint(x: 12.877 * s, y: 19.51 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 12 * s),
                               control1: CGPoint(x: 14.655 * s, y: 15.108 * s),
                               control2: CGPoint(x: 18.961 * s, y: 12 * s))
                    p.addCurve(to: CGPoint(x: 31.961 * s, y: 15.039 * s),
                               control1: CGPoint(x: 27.059 * s, y: 12 * s),
                               control2: CGPoint(x: 29.842 * s, y: 13.154 * s))
                    p.addLine(to: CGPoint(x: 37.618 * s, y: 9.382 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 4 * s),
                               control1: CGPoint(x: 34.046 * s, y: 6.053 * s),
                               control2: CGPoint(x: 29.268 * s, y: 4 * s))
                    p.addCurve(to: CGPoint(x: 6.306 * s, y: 14.691 * s),
                               control1: CGPoint(x: 16.318 * s, y: 4 * s),
                               control2: CGPoint(x: 9.656 * s, y: 8.337 * s))
                    p.closeSubpath()
                }
                ctx.fill(red, with: .color(Color(hex: "FF3D00")))

                // Green bottom
                let green = Path { p in
                    p.move(to: CGPoint(x: 24 * s, y: 44 * s))
                    p.addCurve(to: CGPoint(x: 37.409 * s, y: 38.808 * s),
                               control1: CGPoint(x: 29.166 * s, y: 44 * s),
                               control2: CGPoint(x: 33.86 * s, y: 42.023 * s))
                    p.addLine(to: CGPoint(x: 31.219 * s, y: 33.57 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 36 * s),
                               control1: CGPoint(x: 29.211 * s, y: 35.091 * s),
                               control2: CGPoint(x: 26.715 * s, y: 36 * s))
                    p.addCurve(to: CGPoint(x: 12.717 * s, y: 28.054 * s),
                               control1: CGPoint(x: 18.798 * s, y: 36 * s),
                               control2: CGPoint(x: 14.381 * s, y: 32.683 * s))
                    p.addLine(to: CGPoint(x: 6.195 * s, y: 33.079 * s))
                    p.addCurve(to: CGPoint(x: 24 * s, y: 44 * s),
                               control1: CGPoint(x: 9.505 * s, y: 39.556 * s),
                               control2: CGPoint(x: 16.227 * s, y: 44 * s))
                    p.closeSubpath()
                }
                ctx.fill(green, with: .color(Color(hex: "4CAF50")))

                // Blue right + bar
                let blue = Path { p in
                    p.move(to: CGPoint(x: 43.611 * s, y: 20.083 * s))
                    p.addLine(to: CGPoint(x: 42 * s, y: 20 * s))
                    p.addLine(to: CGPoint(x: 42 * s, y: 20 * s))
                    p.addLine(to: CGPoint(x: 24 * s, y: 20 * s))
                    p.addLine(to: CGPoint(x: 24 * s, y: 28 * s))
                    p.addLine(to: CGPoint(x: 35.303 * s, y: 28 * s))
                    p.addCurve(to: CGPoint(x: 31.216 * s, y: 33.571 * s),
                               control1: CGPoint(x: 34.511 * s, y: 30.237 * s),
                               control2: CGPoint(x: 33.072 * s, y: 32.166 * s))
                    p.addLine(to: CGPoint(x: 31.219 * s, y: 33.57 * s))
                    p.addLine(to: CGPoint(x: 37.409 * s, y: 38.808 * s))
                    p.addCurve(to: CGPoint(x: 44 * s, y: 24 * s),
                               control1: CGPoint(x: 36.971 * s, y: 39.205 * s),
                               control2: CGPoint(x: 44 * s, y: 34 * s))
                    p.addCurve(to: CGPoint(x: 43.611 * s, y: 20.083 * s),
                               control1: CGPoint(x: 44 * s, y: 22.659 * s),
                               control2: CGPoint(x: 43.862 * s, y: 21.35 * s))
                    p.closeSubpath()
                }
                ctx.fill(blue, with: .color(Color(hex: "1976D2")))
            }
            .frame(width: 48 * s, height: 48 * s)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

#Preview {
    SignInView()
        .environment(AuthService.shared)
}
