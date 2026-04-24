//
//  WaymoSyncView.swift
//  Robotaxi Tracker
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WaymoSyncView: View {
    @State private var viewModel = WaymoSyncViewModel()
    @State private var debugCopied = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch viewModel.step {
            case .intro:
                introView
            case .authorizing:
                loadingView(message: "Signing in to Waymo...")
            case .fetchingRides:
                loadingView(message: "Fetching Waymo rides...")
            case .preview:
                previewView
            case .error(let message):
                errorView(message: message)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var introView: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.xl) {
                Spacer(minLength: Theme.Spacing.lg)

                ZStack {
                    Circle()
                        .fill(Theme.Colors.waymoTeal.opacity(0.12))
                        .frame(width: 110, height: 110)

                    WaymoLogo(size: 46, isSelected: true)
                }

                VStack(spacing: Theme.Spacing.sm) {
                    Text("Waymo Ride Sync")
                        .font(Theme.Typography.title)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text("Sign in with Google in-app and preview your Waymo trip history. This does not upload anything yet.")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Theme.Spacing.xl)
                }

                Button {
                    Task { await viewModel.startSync() }
                } label: {
                    Text("Connect Waymo")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                }
                .padding(.horizontal, Theme.Spacing.xl)

                Spacer()
            }
            .background {
                Theme.Colors.background.ignoresSafeArea()
            }
            .navigationTitle("Waymo Sync")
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

    private func loadingView(message: String) -> some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.lg) {
                ProgressView()
                    .scaleEffect(1.2)
                Text(message)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.Colors.background)
            .navigationTitle("Waymo Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }

    private var previewView: some View {
        NavigationStack {
            ScrollView {
                AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.readable) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        if let email = viewModel.accountEmail {
                            Text("Signed in as \(email)")
                                .font(Theme.Typography.subheadline)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .padding(.horizontal, Theme.Spacing.md)
                        }

                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text("Pulled \(viewModel.rides.count) ride(s)")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textPrimary)

                            if let method = viewModel.fetchedWithMethod,
                               let path = viewModel.fetchedWithPath {
                                Text("\(method) via \(path)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                        }
                        .padding(.horizontal, Theme.Spacing.md)

                        ForEach(viewModel.rides) { ride in
                            WaymoRideCard(ride: ride)
                        }

                        WaymoAttemptSection(attempts: viewModel.attempts)
                            .padding(.top, Theme.Spacing.sm)

                        HStack(spacing: Theme.Spacing.sm) {
                            Button {
                                copyDebugDump()
                            } label: {
                                Label("Copy Raw Debug", systemImage: "doc.on.doc")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                            }

                            if debugCopied {
                                Text("Copied")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.Colors.available)
                            }
                        }
                        .padding(.top, Theme.Spacing.xs)

                        Button {
                            Task { await viewModel.startSync() }
                        } label: {
                            Text("Refresh Rides")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
                        }
                        .padding(.top, Theme.Spacing.sm)
                    }
                    .padding(.horizontal, Theme.Spacing.md)
                    .padding(.vertical, Theme.Spacing.lg)
                }
            }
            .background {
                Theme.Colors.background.ignoresSafeArea()
            }
            .navigationTitle("Waymo Results")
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

    private func errorView(message: String) -> some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.lg) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.Colors.highDemand)

                Text(message)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.Spacing.xl)

                HStack(spacing: Theme.Spacing.md) {
                    Button("Back") {
                        viewModel.reset()
                    }
                    .buttonStyle(.bordered)

                    Button("Try Again") {
                        Task { await viewModel.startSync() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.Colors.background)
            .navigationTitle("Waymo Sync")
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

    private func copyDebugDump() {
        guard !viewModel.rawDebugDump.isEmpty else { return }
        #if canImport(UIKit)
        UIPasteboard.general.string = viewModel.rawDebugDump
        #endif
        withAnimation(Theme.Animation.fast) {
            debugCopied = true
        }
    }
}

private struct WaymoRideCard: View {
    let ride: WaymoRidePreview

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(ride.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.Colors.textPrimary)

            KeyValueRow(label: "Trip ID", value: ride.tripID)
            KeyValueRow(label: "Start", value: ride.startName)
            KeyValueRow(label: "Start Time", value: ride.startTime.map(Self.dateFormatter.string(from:)) ?? "—")
            KeyValueRow(label: "End", value: ride.endName)
            KeyValueRow(label: "End Time", value: ride.endTime.map(Self.dateFormatter.string(from:)) ?? "—")
            KeyValueRow(label: "Fare", value: ride.fareText ?? "—")
            KeyValueRow(label: "Summary", value: ride.summary.isEmpty ? "—" : ride.summary)
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}

private struct WaymoAttemptSection: View {
    let attempts: [WaymoFetchAttempt]
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Button {
                withAnimation(Theme.Animation.fast) {
                    expanded.toggle()
                }
            } label: {
                HStack {
                    Text("Request Attempts (\(attempts.count))")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Spacer()

                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    ForEach(attempts) { attempt in
                        VStack(alignment: .leading, spacing: 4) {
                            let pageLabel = attempt.page.map { " (page \($0))" } ?? ""
                            Text("\(attempt.method)\(pageLabel) | \(attempt.path)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.Colors.textSecondary)
                            Text("HTTP \(attempt.httpStatus), gRPC \(attempt.grpcStatus.map(String.init) ?? "n/a"), frames \(attempt.frameCount), parsed trips \(attempt.parsedTrips)")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.Colors.textMuted)
                            if let continuationToken = attempt.continuationToken, !continuationToken.isEmpty {
                                Text("continuation: \(continuationToken)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                            if let grpcMessage = attempt.grpcMessage, !grpcMessage.isEmpty {
                                Text(grpcMessage)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                        }
                    }
                }
            }
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
    }
}

private struct KeyValueRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.sm) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.Colors.textMuted)
                .frame(width: 88, alignment: .leading)

            Text(value)
                .font(.system(size: 13))
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    WaymoSyncView()
}
