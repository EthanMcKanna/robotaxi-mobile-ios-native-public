//
//  RootView.swift
//  Robotaxi Tracker
//

import SwiftUI

/// Root view that handles auth state routing
struct RootView: View {
    @Environment(AuthService.self) private var authService

    var body: some View {
        AdaptiveLayoutProvider {
            Group {
                switch authService.state {
                case .needsUsername:
                    // Google/Apple users need to set username before continuing
                    UsernameSetupView()

                default:
                    // Go directly to main app for all other states
                    MainTabView()
                }
            }
            .animation(.easeInOut(duration: 0.3), value: authService.state)
        }
    }
}

#Preview {
    RootView()
        .environment(AuthService.shared)
}
