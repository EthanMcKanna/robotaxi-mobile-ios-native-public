//
//  AppReviewService.swift
//  Robotaxi Tracker
//

import Foundation
import StoreKit
import UIKit

@MainActor
enum AppReviewService {
    private static let firstLaunchDateKey = "app_review_first_launch_date"
    private static let appLaunchCountKey = "app_review_launch_count"
    private static let lastLaunchCountDateKey = "app_review_last_launch_count_date"
    private static let positiveContributionCountKey = "app_review_positive_contribution_count"
    private static let lastPromptDateKey = "app_review_last_prompt_date"
    private static let promptCountKey = "app_review_prompt_count"

    private static let maxPromptCount = 3
    private static let minLaunchCount = 3
    private static let minPositiveContributionCount = 2
    private static let minDaysSinceFirstLaunch = 1.0
    private static let minDaysBetweenPrompts = 30.0
    private static let minHoursBetweenLaunchCounts = 4.0
    private static let secondsPerDay = 86_400.0
    private static let secondsPerHour = 3_600.0

    private static var defaults: UserDefaults {
        UserDefaults.standard
    }

    static func trackAppLaunch() {
        let now = Date()
        ensureFirstLaunchDate(now: now)

        guard shouldCountLaunch(now: now) else {
            return
        }

        defaults.set(now, forKey: lastLaunchCountDateKey)
        defaults.set(defaults.integer(forKey: appLaunchCountKey) + 1, forKey: appLaunchCountKey)
    }

    static func trackPositiveContribution(weight: Int = 1) {
        let now = Date()
        ensureFirstLaunchDate(now: now)

        let normalizedWeight = min(max(weight, 1), 3)
        defaults.set(
            defaults.integer(forKey: positiveContributionCountKey) + normalizedWeight,
            forKey: positiveContributionCountKey
        )

        maybePromptForReview(now: now)
    }

    private static func maybePromptForReview(now: Date) {
        guard isEligibleForPrompt(now: now) else {
            return
        }

        guard let activeScene = activeWindowScene() else {
            return
        }

        requestReview(in: activeScene)
        defaults.set(now, forKey: lastPromptDateKey)
        defaults.set(defaults.integer(forKey: promptCountKey) + 1, forKey: promptCountKey)

        // Require fresh positive activity before showing another prompt.
        defaults.set(0, forKey: positiveContributionCountKey)
    }

    private static func requestReview(in scene: UIWindowScene) {
        if #available(iOS 18, *) {
            AppStore.requestReview(in: scene)
        } else {
            SKStoreReviewController.requestReview(in: scene)
        }
    }

    private static func isEligibleForPrompt(now: Date) -> Bool {
        guard defaults.integer(forKey: appLaunchCountKey) >= minLaunchCount else {
            return false
        }

        guard defaults.integer(forKey: positiveContributionCountKey) >= minPositiveContributionCount else {
            return false
        }

        guard defaults.integer(forKey: promptCountKey) < maxPromptCount else {
            return false
        }

        guard let firstLaunchDate = defaults.object(forKey: firstLaunchDateKey) as? Date else {
            return false
        }

        let daysSinceFirstLaunch = now.timeIntervalSince(firstLaunchDate) / secondsPerDay
        guard daysSinceFirstLaunch >= minDaysSinceFirstLaunch else {
            return false
        }

        if let lastPromptDate = defaults.object(forKey: lastPromptDateKey) as? Date {
            let daysSinceLastPrompt = now.timeIntervalSince(lastPromptDate) / secondsPerDay
            guard daysSinceLastPrompt >= minDaysBetweenPrompts else {
                return false
            }
        }

        return true
    }

    private static func shouldCountLaunch(now: Date) -> Bool {
        guard let lastLaunchDate = defaults.object(forKey: lastLaunchCountDateKey) as? Date else {
            return true
        }

        let hoursSinceLastLaunch = now.timeIntervalSince(lastLaunchDate) / secondsPerHour
        return hoursSinceLastLaunch >= minHoursBetweenLaunchCounts
    }

    private static func ensureFirstLaunchDate(now: Date) {
        guard defaults.object(forKey: firstLaunchDateKey) == nil else {
            return
        }
        defaults.set(now, forKey: firstLaunchDateKey)
    }

    private static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
    }
}
