//
//  Robotaxi_TrackerApp.swift
//  Robotaxi Tracker
//

import SwiftUI
import AppIntents

@main
struct Robotaxi_TrackerApp: App {
    @State private var authService = AuthService.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Configure image caching for vehicle images
        configureImageCache()
        // Configure appearance
        configureAppearance()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(authService)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    // Handle OAuth callback deep links
                    Task {
                        await authService.handleDeepLink(url)
                    }
                }
                .task {
                    // Initialize auth on app launch
                    await MainActor.run {
                        AppReviewService.trackAppLaunch()
                    }
                    await authService.initialize()
                    await TeslaAutoSyncService.shared.handleAppDidBecomeActive()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    Task {
                        switch newPhase {
                        case .active:
                            await MainActor.run {
                                AppReviewService.trackAppLaunch()
                            }
                            await TeslaAutoSyncService.shared.handleAppDidBecomeActive()
                        case .background, .inactive:
                            TeslaAutoSyncService.shared.handleAppDidEnterBackground()
                        @unknown default:
                            break
                        }
                    }
                }
        }
    }

    private func configureImageCache() {
        // Configure URLCache for vehicle images
        // Since there are only a few vehicle image types, we can cache them effectively
        let memoryCapacity = 50 * 1024 * 1024 // 50 MB memory cache
        let diskCapacity = 200 * 1024 * 1024 // 200 MB disk cache
        let cache = URLCache(
            memoryCapacity: memoryCapacity,
            diskCapacity: diskCapacity,
            diskPath: "vehicle_images"
        )
        URLCache.shared = cache
        
        // Configure URLSession to use cache aggressively
        let config = URLSessionConfiguration.default
        config.urlCache = cache
        config.requestCachePolicy = .returnCacheDataElseLoad
    }

    private func configureAppearance() {
        // Tab Bar Appearance
        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithOpaqueBackground()
        tabBarAppearance.backgroundColor = UIColor.black

        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance

        // Navigation Bar Appearance
        let navBarAppearance = UINavigationBarAppearance()
        navBarAppearance.configureWithOpaqueBackground()
        navBarAppearance.backgroundColor = UIColor.black
        navBarAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navBarAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]

        UINavigationBar.appearance().standardAppearance = navBarAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navBarAppearance
        UINavigationBar.appearance().compactAppearance = navBarAppearance
    }
}
