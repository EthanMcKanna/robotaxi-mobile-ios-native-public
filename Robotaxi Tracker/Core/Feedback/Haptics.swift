//
//  Haptics.swift
//  Robotaxi Tracker
//

import UIKit

/// Centralized haptic feedback helpers aligned with Apple feedback categories.
enum Haptics {
    enum ImpactStyle {
        case light
        case medium
        case heavy
        case soft
        case rigid

        fileprivate var generatorStyle: UIImpactFeedbackGenerator.FeedbackStyle {
            switch self {
            case .light:
                return .light
            case .medium:
                return .medium
            case .heavy:
                return .heavy
            case .soft:
                return .soft
            case .rigid:
                return .rigid
            }
        }
    }

    @MainActor private static let selectionGenerator = UISelectionFeedbackGenerator()
    @MainActor private static let notificationGenerator = UINotificationFeedbackGenerator()
    @MainActor private static let lightImpactGenerator = UIImpactFeedbackGenerator(style: .light)
    @MainActor private static let mediumImpactGenerator = UIImpactFeedbackGenerator(style: .medium)
    @MainActor private static let heavyImpactGenerator = UIImpactFeedbackGenerator(style: .heavy)
    @MainActor private static let softImpactGenerator = UIImpactFeedbackGenerator(style: .soft)
    @MainActor private static let rigidImpactGenerator = UIImpactFeedbackGenerator(style: .rigid)

    static func selection() {
        guard LocalPreferences.hapticsEnabled() else { return }
        perform {
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        }
    }

    static func impact(_ style: ImpactStyle = .light, intensity: CGFloat = 1.0) {
        guard LocalPreferences.hapticsEnabled() else { return }
        perform {
            let generator = impactGenerator(for: style)
            generator.impactOccurred(intensity: intensity)
            generator.prepare()
        }
    }

    static func success() {
        notification(.success)
    }

    static func warning() {
        notification(.warning)
    }

    static func error() {
        notification(.error)
    }

    static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard LocalPreferences.hapticsEnabled() else { return }
        perform {
            notificationGenerator.notificationOccurred(type)
            notificationGenerator.prepare()
        }
    }

    /// Prepares generators to reduce first-use latency.
    static func warmUp() {
        guard LocalPreferences.hapticsEnabled() else { return }
        perform {
            selectionGenerator.prepare()
            notificationGenerator.prepare()
            lightImpactGenerator.prepare()
            mediumImpactGenerator.prepare()
            heavyImpactGenerator.prepare()
            softImpactGenerator.prepare()
            rigidImpactGenerator.prepare()
        }
    }

    @MainActor
    private static func impactGenerator(for style: ImpactStyle) -> UIImpactFeedbackGenerator {
        switch style.generatorStyle {
        case .light:
            return lightImpactGenerator
        case .medium:
            return mediumImpactGenerator
        case .heavy:
            return heavyImpactGenerator
        case .soft:
            return softImpactGenerator
        case .rigid:
            return rigidImpactGenerator
        @unknown default:
            return lightImpactGenerator
        }
    }

    private static func perform(_ action: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                action()
            }
        } else {
            Task { @MainActor in
                action()
            }
        }
    }
}
