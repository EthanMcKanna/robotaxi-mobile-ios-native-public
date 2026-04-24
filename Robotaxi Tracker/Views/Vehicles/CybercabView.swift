//
//  CybercabView.swift
//  Robotaxi Tracker
//

import SwiftUI

struct CybercabView: View {
    @State private var viewModel = CybercabViewModel()
    @State private var searchText = ""
    @Environment(\.appLayoutContext) private var layout

    private var filteredRegions: [CybercabRegion] {
        guard let regions = viewModel.response?.regions else { return [] }
        let search = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !search.isEmpty else { return regions }

        return regions
            .map { region in
                let filtered = region.cybercabs.filter { $0.plateNumber.lowercased().contains(search) }
                return CybercabRegion(
                    regionId: region.regionId,
                    name: region.name,
                    slug: region.slug,
                    isTestRegion: region.isTestRegion,
                    cybercabs: filtered
                )
            }
            .filter { !$0.cybercabs.isEmpty }
    }

    private var totalFiltered: Int {
        filteredRegions.reduce(0) { $0 + $1.cybercabs.count }
    }

    private var gridColumns: [GridItem] {
        layout.adaptiveGridColumns(minCardWidth: 220, spacing: Theme.Spacing.md)
    }

    var body: some View {
        ScrollView {
            AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.dashboard) {
                VStack(spacing: 0) {
                    // Header
                    header
                        .padding(.bottom, Theme.Spacing.md)

                    // Search
                    searchBar
                        .padding(.bottom, Theme.Spacing.md)

                    // Content
                    if viewModel.isLoading && viewModel.response == nil {
                        loadingState
                    } else if let error = viewModel.error {
                        errorState(error)
                    } else {
                        regionsList
                    }

                    Spacer(minLength: Theme.Spacing.xxxl)
                }
                .padding(.top, Theme.Spacing.sm)
            }
        }
        .background {
            ZStack {
                Color.black.ignoresSafeArea()

                RadialGradient(
                    colors: [
                        Theme.Colors.teslaAmber.opacity(0.10),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 500
                )
                .ignoresSafeArea()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task {
            await viewModel.loadData()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.md) {
            Text("Cybercab")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.Colors.textPrimary)

            Spacer()

            if let response = viewModel.response {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.Colors.teslaAmber)

                    Text("\(response.totalCybercabs)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.06))
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                }
            }
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Colors.textMuted)

            TextField("Search by plate number", text: $searchText)
                .foregroundStyle(Theme.Colors.textPrimary)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
        }
        .padding(Theme.Spacing.md)
        .liquidGlass(cornerRadius: Theme.CornerRadius.medium)
    }

    // MARK: - Loading

    private var loadingState: some View {
        LazyVGrid(columns: gridColumns, spacing: Theme.Spacing.md) {
            ForEach(0..<6, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Theme.CornerRadius.xxl)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(height: 180)
                    .skeleton()
            }
        }
    }

    // MARK: - Error

    private func errorState(_ error: Error) -> some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28))
                .foregroundStyle(Theme.Colors.textMuted)
            Text("Unable to load Cybercab data")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(error.localizedDescription)
                .font(Theme.Typography.caption)
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.xl)
    }

    // MARK: - Regions List

    private var regionsList: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            if filteredRegions.isEmpty {
                EmptyVehiclesView(
                    hasFilters: !searchText.isEmpty,
                    onClearFilters: { searchText = "" }
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Spacing.xxl)
            } else {
                ForEach(filteredRegions) { region in
                    CybercabRegionSection(
                        region: region,
                        defaultExpanded: true,
                        gridColumns: gridColumns
                    )
                }
            }

            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Showing \(totalFiltered) matching Cybercab\(totalFiltered == 1 ? "" : "s")")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
    }
}

// MARK: - Region Section

private struct CybercabRegionSection: View {
    let region: CybercabRegion
    let gridColumns: [GridItem]
    @State private var isExpanded: Bool

    init(region: CybercabRegion, defaultExpanded: Bool, gridColumns: [GridItem]) {
        self.region = region
        self.gridColumns = gridColumns
        _isExpanded = State(initialValue: defaultExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Section header -- tappable row
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .foregroundStyle(Theme.Colors.textMuted)

                Text(region.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)

                Text("(\(region.cybercabs.count))")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.Colors.textMuted)

                if region.isTestRegion {
                    Text("TEST")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.Colors.teslaAmber)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Theme.Colors.teslaAmber.opacity(0.12))
                        .clipShape(Capsule())
                }

                Spacer()
            }
            .padding(.vertical, Theme.Spacing.sm)
            .contentShape(Rectangle())
            .onTapGesture {
                Haptics.impact(.light)
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                    isExpanded.toggle()
                }
            }

            // Vehicle grid -- cards stand on their own, no wrapping glass
            if isExpanded {
                LazyVGrid(columns: gridColumns, spacing: Theme.Spacing.md) {
                    ForEach(region.cybercabs) { cybercab in
                        let vehicle = cybercab.toVehicle(regionId: region.regionId)
                        NavigationLink {
                            VehicleDetailView(vehicle: vehicle)
                        } label: {
                            VehicleRankingCardView(vehicle: vehicle)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded { Haptics.impact(.light) })
                    }
                }
            }
        }
    }
}

// MARK: - Cybercab → Vehicle Conversion

private extension Cybercab {
    func toVehicle(regionId: String?) -> Vehicle {
        Vehicle(
            id: id,
            plateNumber: plateNumber,
            color: color,
            interiorColor: interiorColor,
            vehicleModel: "cybercab",
            provider: .tesla,
            firstSpotted: firstSpotted,
            lastSpotted: lastSpotted,
            totalTrips: 0,
            serviceAreaId: regionId,
            isTestVehicle: isTestVehicle,
            isUnsupervisedPassenger: nil,
            spottedBy: nil
        )
    }
}

#Preview {
    NavigationStack {
        CybercabView()
    }
}
