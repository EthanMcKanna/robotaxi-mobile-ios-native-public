//
//  MainTabView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct MainTabView: View {
    @State private var selectedTab: Tab = .home
    @State private var homeViewModel = HomeViewModel()
    @State private var showSubmitSheet = false
    @State private var vehiclesViewModel = VehiclesViewModel()

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(
                viewModel: homeViewModel,
                selectedTab: $selectedTab,
                onShowUnsupervisedVehicles: {
                    let selectedProvider = homeViewModel.selectedProvider
                    let selectedAreaId = homeViewModel.selectedServiceArea?.id

                    vehiclesViewModel.selectedProvider = selectedProvider
                    vehiclesViewModel.selectedServiceArea = selectedAreaId
                    vehiclesViewModel.showUnsupervisedOnly = true
                }
            )
                .tabItem {
                    Label(Tab.home.title, systemImage: Tab.home.icon)
                }
                .tag(Tab.home)

            MapTabView(initialServiceArea: homeViewModel.selectedServiceArea)
                .tabItem {
                    Label(Tab.map.title, systemImage: Tab.map.icon)
                }
                .tag(Tab.map)

            // Submit tab - triggers sheet instead of navigation
            Color.clear
                .tabItem {
                    Label(Tab.submit.title, systemImage: Tab.submit.icon)
                }
                .tag(Tab.submit)

            VehiclesView(
                homeViewModel: homeViewModel,
                viewModel: vehiclesViewModel
            )
                .tabItem {
                    Label(Tab.vehicles.title, systemImage: Tab.vehicles.icon)
                }
                .tag(Tab.vehicles)

            SettingsView()
                .tabItem {
                    Label(Tab.settings.title, systemImage: Tab.settings.icon)
                }
                .tag(Tab.settings)
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        .onAppear {
            Haptics.warmUp()
        }
        .onChange(of: selectedTab) { oldTab, newTab in
            if newTab == .submit {
                Haptics.impact(.medium)
                // Reset to previous tab and show sheet
                selectedTab = oldTab
                showSubmitSheet = true
                return
            }

            if oldTab != .submit && oldTab != newTab {
                Haptics.impact(.soft, intensity: 1.0)
            }
        }
        .sheet(isPresented: $showSubmitSheet) {
            SubmitView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationSizing(.form)
        }
    }
}

// MARK: - Tab Enum

enum Tab: String, CaseIterable {
    case home
    case map
    case submit
    case vehicles
    case settings

    var title: String {
        switch self {
        case .home: return "Home"
        case .map: return "Map"
        case .submit: return "Submit"
        case .vehicles: return "Vehicles"
        case .settings: return "Profile"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .map: return "map.fill"
        case .submit: return "plus.circle.fill"
        case .vehicles: return "car.fill"
        case .settings: return "person.fill"
        }
    }
}

#Preview {
    MainTabView()
        .environment(AuthService.shared)
}
