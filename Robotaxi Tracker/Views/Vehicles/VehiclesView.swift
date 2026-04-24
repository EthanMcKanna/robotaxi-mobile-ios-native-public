//
//  VehiclesView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct VehiclesView: View {
    @Bindable var homeViewModel: HomeViewModel
    @Bindable var viewModel: VehiclesViewModel
    @State private var showDeprecated = false
    @Environment(\.appLayoutContext) private var layout

    private var gridColumns: [GridItem] {
        layout.adaptiveGridColumns(minCardWidth: 220, spacing: Theme.Spacing.md, maxColumns: 6)
    }

    private var selectedProvider: VehicleProvider {
        viewModel.selectedProvider ?? homeViewModel.selectedProvider
    }

    private var providerBackgroundColor: Color {
        selectedProvider == .tesla ? Theme.Colors.teslaRed : Theme.Colors.waymoTeal
    }

    private var use30DayFilter: Bool {
        guard selectedProvider == .tesla, let area = homeViewModel.selectedServiceArea else { return false }
        let slug = WaitTimeServiceAreaMapping.slug(for: area)
        return slug != "bay_area"
    }

    private var vehicleBuckets: (active: [Vehicle], deprecated: [Vehicle]) {
        let vehicles = viewModel.filteredVehicles
        guard use30DayFilter else { return (vehicles, []) }
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        var active: [Vehicle] = []
        var deprecated: [Vehicle] = []

        for vehicle in vehicles {
            if let lastSpotted = vehicle.lastSpotted, lastSpotted < cutoff {
                deprecated.append(vehicle)
            } else {
                active.append(vehicle)
            }
        }

        return (active, deprecated)
    }

    private var unsupervisedCount: Int {
        guard selectedProvider == .tesla else { return 0 }
        var result = viewModel.vehicles.filter { !$0.isTestOrCybercab }
        result = result.filter { $0.provider == .tesla }
        if let area = viewModel.selectedServiceArea {
            result = result.filter { $0.serviceAreaId == area }
        }
        return result.filter { $0.isUnsupervisedPassengerResolved }.count
    }

    private func syncSelectionFromHome() {
        viewModel.selectedProvider = homeViewModel.selectedProvider
        if let area = homeViewModel.selectedServiceArea {
            viewModel.selectedServiceArea = area.id
        } else {
            viewModel.selectedServiceArea = nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.dashboard) {
                    VStack(spacing: 0) {
                        // Custom Header
                        VehiclesHeaderView(
                            selectedProvider: homeViewModel.selectedProvider,
                            selectedArea: homeViewModel.selectedServiceArea,
                            serviceAreas: homeViewModel.serviceAreas,
                            onProviderSelect: { provider in
                                guard provider != homeViewModel.selectedProvider else { return }

                                Task { await homeViewModel.selectProvider(provider) }
                                viewModel.selectedProvider = provider
                                viewModel.selectedServiceArea = nil
                            },
                            onAreaSelect: { area in
                                Task { await homeViewModel.selectServiceArea(area) }
                                viewModel.selectedServiceArea = area.id
                            },
                            showCybercabLink: selectedProvider == .tesla
                        )

                        // Search Bar
                        HStack(spacing: Theme.Spacing.sm) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(Theme.Colors.textMuted)

                            TextField("Search by plate number", text: $viewModel.searchText)
                                .foregroundStyle(Theme.Colors.textPrimary)

                            if !viewModel.searchText.isEmpty {
                                Button {
                                    viewModel.searchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(Theme.Colors.textMuted)
                                }
                            }
                        }
                        .padding(Theme.Spacing.md)
                        .liquidGlass(cornerRadius: Theme.CornerRadius.medium)
                        .padding(.bottom, Theme.Spacing.sm)

                        // Filters Bar
                        FiltersBar(
                            viewModel: viewModel,
                            provider: selectedProvider,
                            activeCount: vehicleBuckets.active.count,
                            deprecatedCount: vehicleBuckets.deprecated.count,
                            use30DayFilter: use30DayFilter,
                            unsupervisedCount: unsupervisedCount
                        )
                        .padding(.vertical, Theme.Spacing.sm)

                        // Content
                        if viewModel.isLoading && viewModel.vehicles.isEmpty {
                            LoadingGridContent()
                        } else if viewModel.filteredVehicles.isEmpty {
                            EmptyVehiclesView(
                                hasFilters: !viewModel.searchText.isEmpty || viewModel.selectedProvider != nil || viewModel.selectedServiceArea != nil || viewModel.showUnsupervisedOnly,
                                onClearFilters: { viewModel.clearFilters() }
                            )
                            .frame(minHeight: 300)
                        } else {
                            let activeVehicles = vehicleBuckets.active
                            let deprecatedVehicles = vehicleBuckets.deprecated

                            switch viewModel.viewMode {
                            case .grid:
                                if activeVehicles.isEmpty {
                                    EmptyVehiclesView(
                                        hasFilters: true,
                                        onClearFilters: { viewModel.clearFilters() }
                                    )
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, Theme.Spacing.xxl)
                                } else {
                                    LazyVGrid(columns: gridColumns, spacing: Theme.Spacing.md) {
                                        ForEach(activeVehicles) { vehicle in
                                            NavigationLink {
                                                VehicleDetailView(vehicle: vehicle)
                                            } label: {
                                                VehicleRankingCardView(vehicle: vehicle)
                                            }
                                            .buttonStyle(.plain)
                                            .simultaneousGesture(TapGesture().onEnded { Haptics.impact(.light) })
                                        }
                                    }
                                    .padding(.vertical, Theme.Spacing.md)
                                }

                            case .list:
                                if activeVehicles.isEmpty {
                                    EmptyVehiclesView(
                                        hasFilters: true,
                                        onClearFilters: { viewModel.clearFilters() }
                                    )
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, Theme.Spacing.xxl)
                                } else {
                                    LazyVStack(spacing: Theme.Spacing.sm) {
                                        ForEach(activeVehicles) { vehicle in
                                            NavigationLink {
                                                VehicleDetailView(vehicle: vehicle)
                                            } label: {
                                                VehicleListRow(vehicle: vehicle)
                                            }
                                            .buttonStyle(.plain)
                                            .simultaneousGesture(TapGesture().onEnded { Haptics.impact(.light) })
                                        }
                                    }
                                    .padding(.vertical, Theme.Spacing.md)
                                }
                            }

                            if !deprecatedVehicles.isEmpty {
                                DeprecatedVehiclesSection(
                                    vehicles: deprecatedVehicles,
                                    isExpanded: $showDeprecated,
                                    viewMode: viewModel.viewMode
                                )
                                .padding(.bottom, Theme.Spacing.xl)
                            }
                        }
                    }
                }
            }
            .refreshable {
                await viewModel.refresh()
            }
            .background {
                ZStack {
                    Color.black.ignoresSafeArea()

                    // Provider-tinted top glow
                    RadialGradient(
                        colors: [
                            providerBackgroundColor.opacity(0.12),
                            Color.clear
                        ],
                        center: .top,
                        startRadius: 0,
                        endRadius: 500
                    )
                    .ignoresSafeArea()
                }
                .animation(.easeInOut(duration: 0.5), value: selectedProvider)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    EmptyView()
                }
            }
        }
        .task {
            // Sync initial provider/area from home selection
            if viewModel.selectedProvider == nil {
                syncSelectionFromHome()
            }
            await viewModel.loadData()
        }
        .onChange(of: homeViewModel.selectedProvider) { _, _ in
            syncSelectionFromHome()
        }
        .onChange(of: homeViewModel.selectedServiceArea?.id) { _, _ in
            syncSelectionFromHome()
        }
    }
}

// MARK: - Filters Bar
struct FiltersBar: View {
    @Bindable var viewModel: VehiclesViewModel
    let provider: VehicleProvider
    let activeCount: Int
    let deprecatedCount: Int
    let use30DayFilter: Bool
    let unsupervisedCount: Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Spacing.sm) {
                // Sort
                Menu {
                    ForEach(SortOption.allCases) { option in
                        Button {
                            Haptics.impact(.light)
                            viewModel.sortOption = option
                        } label: {
                            Label(
                                option.rawValue,
                                systemImage: viewModel.sortOption == option ? "checkmark" : ""
                            )
                        }
                    }
                } label: {
                    FilterChipLabel(
                        label: viewModel.sortOption.rawValue,
                        icon: "arrow.up.arrow.down"
                    )
                }

                // Unsupervised filter (Tesla only)
                if provider == .tesla && unsupervisedCount > 0 {
                    Button {
                        Haptics.impact(.light)
                        viewModel.showUnsupervisedOnly.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "person.fill.checkmark")
                                .font(.caption)
                            Text("Unsupervised")
                            Text("\(unsupervisedCount)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Theme.Colors.available.opacity(0.2))
                                .foregroundStyle(Theme.Colors.available)
                                .clipShape(Capsule())
                        }
                        .font(Theme.Typography.caption)
                        .fontWeight(.medium)
                        .padding(.horizontal, Theme.Spacing.md)
                        .padding(.vertical, Theme.Spacing.sm)
                        .background(viewModel.showUnsupervisedOnly ? Theme.Colors.available.opacity(0.2) : Theme.Colors.glass)
                        .foregroundStyle(viewModel.showUnsupervisedOnly ? Theme.Colors.available : Theme.Colors.textSecondary)
                        .clipShape(Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(
                                    viewModel.showUnsupervisedOnly ? Theme.Colors.available.opacity(0.4) : Theme.Colors.glassBorder,
                                    lineWidth: 1
                                )
                        }
                    }
                    .buttonStyle(.plain)
                }

                // Results count
                HStack(spacing: 6) {
                    Text("\(activeCount) vehicles")
                    if use30DayFilter && deprecatedCount > 0 {
                        Text("(\(deprecatedCount) inactive)")
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }
}

// MARK: - Filter Chip
struct FilterChip<Content: View>: View {
    let label: String
    let isActive: Bool
    @ViewBuilder let menu: () -> Content

    var body: some View {
        Menu {
            menu()
        } label: {
            FilterChipLabel(label: label, isActive: isActive)
        }
    }
}

struct FilterChipLabel: View {
    let label: String
    var icon: String? = nil
    var isActive: Bool = false

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.caption)
            }
            Text(label)
            Image(systemName: "chevron.down")
                .font(.caption2)
        }
        .font(Theme.Typography.caption)
        .fontWeight(.medium)
        .padding(.horizontal, Theme.Spacing.md)
        .padding(.vertical, Theme.Spacing.sm)
        .background(isActive ? Color.white.opacity(0.15) : Theme.Colors.glass)
        .foregroundStyle(isActive ? Color.white : Theme.Colors.textSecondary)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .strokeBorder(isActive ? Color.white.opacity(0.3) : Theme.Colors.glassBorder, lineWidth: 1)
        }
    }
}

// MARK: - Deprecated Vehicles Section
struct DeprecatedVehiclesSection: View {
    let vehicles: [Vehicle]
    @Binding var isExpanded: Bool
    let viewMode: ViewMode
    @Environment(\.appLayoutContext) private var layout

    private var gridColumns: [GridItem] {
        layout.adaptiveGridColumns(minCardWidth: 220, spacing: Theme.Spacing.md, maxColumns: 6)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Button {
                withAnimation(Theme.Animation.fast) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(Theme.Colors.textMuted)

                    Text("Deprecated Vehicles")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textSecondary)

                    Text("(\(vehicles.count))")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(Theme.Colors.textMuted)

                    Spacer()

                    Text("30+ days unseen")
                        .font(Theme.Typography.caption2)
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.vertical, Theme.Spacing.sm)
            }
            .buttonStyle(.plain)

            if isExpanded {
                Group {
                    switch viewMode {
                    case .grid:
                        LazyVGrid(columns: gridColumns, spacing: Theme.Spacing.md) {
                            ForEach(vehicles) { vehicle in
                                NavigationLink {
                                    VehicleDetailView(vehicle: vehicle)
                                } label: {
                                    VehicleRankingCardView(vehicle: vehicle)
                                        .opacity(0.7)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    case .list:
                        LazyVStack(spacing: Theme.Spacing.sm) {
                            ForEach(vehicles) { vehicle in
                                NavigationLink {
                                    VehicleDetailView(vehicle: vehicle)
                                } label: {
                                    VehicleListRow(vehicle: vehicle)
                                        .opacity(0.7)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.top, Theme.Spacing.xs)
            }
        }
    }
}

// MARK: - Vehicle List Row
struct VehicleListRow: View {
    let vehicle: Vehicle

    private var imageUrl: URL? {
        URL(string: VehicleImageService.getImageUrl(for: vehicle, size: 400))
    }

    private var isCybercab: Bool {
        vehicle.isCybercab
    }

    private var isTestVehicle: Bool {
        vehicle.isTestOrCybercab
    }

    private var shareURL: URL {
        let encodedPlate = vehicle.plateNumber.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? vehicle.plateNumber
        return URL(string: "\(AppConfig.apiURL)/vehicles/\(encodedPlate)")!
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Vehicle Image with provider badge
            ZStack(alignment: .topTrailing) {
                CachedAsyncImage(url: imageUrl) { phase in
                    switch phase {
                    case .empty:
                        Rectangle()
                            .fill(Theme.Colors.mutedBackground)
                            .overlay {
                                ProgressView()
                                    .tint(Theme.Colors.textSecondary)
                                    .scaleEffect(0.7)
                            }
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .scaleEffect(vehicle.provider == .waymo || isCybercab ? 1.0 : 1.3)
                    case .failure:
                        Rectangle()
                            .fill(Theme.Colors.mutedBackground)
                            .overlay {
                                Group {
                                    if vehicle.provider == .tesla {
                                        TeslaLogo(size: 20, color: vehicle.provider.primaryColor)
                                    } else {
                                        WaymoLogo(size: 24, isSelected: true)
                                    }
                                }
                            }
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(width: 80, height: 50)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.small))

                // Provider badge
                Group {
                    if vehicle.provider == .tesla {
                        TeslaLogo(size: 8, color: .white)
                    } else {
                        WaymoLogo(size: 10, isSelected: true)
                    }
                }
                .padding(3)
                .background(vehicle.provider.primaryColor.opacity(0.9))
                .clipShape(Circle())
                .offset(x: 4, y: -4)
            }

            // Info
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                // Plate number and test badge
                HStack(spacing: Theme.Spacing.xs) {
                    Text(vehicle.plateNumber)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textPrimary)

                    if isTestVehicle {
                        Text("TEST")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.Colors.teslaAmber)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Theme.Colors.teslaAmber.opacity(0.2))
                            .clipShape(Capsule())
                    }

                    if vehicle.provider == .tesla && vehicle.isUnsupervisedPassengerResolved {
                        Text("UNSUPERVISED")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.Colors.available)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Theme.Colors.available.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }

                // Date info
                HStack(spacing: Theme.Spacing.md) {
                    // First spotted
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Theme.Colors.textMuted)
                            .frame(width: 4, height: 4)
                        Text(firstSpottedText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }

                    // Last spotted
                    if let lastInfo = lastSpottedInfo {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(lastInfo.isRecent ? Theme.Colors.available : Theme.Colors.textMuted)
                                .frame(width: 4, height: 4)
                            Text("Seen \(lastInfo.relativeText)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(lastInfo.isRecent ? Theme.Colors.available : Theme.Colors.textMuted)
                        }
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .padding(Theme.Spacing.md)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
        .contextMenu {
            // Copy Plate Number
            Button {
                UIPasteboard.general.string = vehicle.plateNumber
            } label: {
                Label("Copy Plate Number", systemImage: "doc.on.doc")
            }

            // Copy Vehicle Info
            Button {
                let provider = vehicle.provider == .waymo ? "Waymo" : "Tesla"
                let info = "\(provider) \(vehicle.plateNumber)"
                UIPasteboard.general.string = info
            } label: {
                Label("Copy Vehicle Info", systemImage: "car.fill")
            }

            Divider()

            // Share
            ShareLink(item: shareURL) {
                Label("Share Vehicle", systemImage: "square.and.arrow.up")
            }
        }
    }

    // MARK: - Computed Properties

    private var firstSpottedText: String {
        guard let date = vehicle.firstSpotted else { return "Unknown" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }

    private var lastSpottedInfo: (relativeText: String, isRecent: Bool)? {
        guard let lastSpotted = vehicle.lastSpotted else { return nil }

        let now = Date()
        let calendar = Calendar.current
        let components = calendar.dateComponents([.day], from: lastSpotted, to: now)
        let diffDays = max(0, components.day ?? 0)

        let relativeText: String
        let isRecent: Bool

        if diffDays == 0 {
            relativeText = "today"
            isRecent = true
        } else if diffDays == 1 {
            relativeText = "yesterday"
            isRecent = true
        } else if diffDays < 7 {
            relativeText = "\(diffDays)d ago"
            isRecent = true
        } else if diffDays < 30 {
            let weeks = diffDays / 7
            relativeText = "\(weeks)w ago"
            isRecent = false
        } else if diffDays < 365 {
            let months = diffDays / 30
            relativeText = "\(months)mo ago"
            isRecent = false
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM yyyy"
            relativeText = formatter.string(from: lastSpotted)
            isRecent = false
        }

        return (relativeText, isRecent)
    }
}

// MARK: - Loading Grid Content
struct LoadingGridContent: View {
    @Environment(\.appLayoutContext) private var layout

    private var columns: [GridItem] {
        layout.adaptiveGridColumns(minCardWidth: 220, spacing: Theme.Spacing.md, maxColumns: 6)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Spacing.md) {
            ForEach(0..<8, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Theme.CornerRadius.large)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(height: 180)
                    .skeleton()
            }
        }
        .padding(.vertical, Theme.Spacing.md)
    }
}

// MARK: - Empty View
struct EmptyVehiclesView: View {
    let hasFilters: Bool
    let onClearFilters: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(
                hasFilters ? "No Matching Vehicles" : "No Vehicles",
                systemImage: "car.fill"
            )
        } description: {
            Text(hasFilters
                 ? "Try adjusting your search or filters"
                 : "Vehicles will appear here once discovered")
        } actions: {
            if hasFilters {
                Button("Clear Filters", action: onClearFilters)
                    .buttonStyle(.bordered)
            }
        }
    }
}

#Preview {
    VehiclesView(
        homeViewModel: HomeViewModel(),
        viewModel: VehiclesViewModel()
    )
}
