//
//  MapTabView.swift
//  Robotaxi Tracker
//
//  High-performance map view with smooth heatmap overlay.
//  Uses pre-rendered bitmap like Apple Weather precipitation radar.
//

import SwiftUI
import MapKit

struct MapTabView: View {
    let initialServiceArea: ServiceArea?
    @State private var viewModel = MapViewModel()
    @State private var isWaymoMonitoringCardCollapsed = true
    @Environment(\.appLayoutContext) private var layout

    init(initialServiceArea: ServiceArea? = nil) {
        self.initialServiceArea = initialServiceArea
    }

    private var topControlsTopInset: CGFloat {
        layout.isCompact ? Theme.Spacing.xs : Theme.Spacing.md
    }

    private var floatingControlsHorizontalInset: CGFloat {
        layout.isCompact
            ? layout.horizontalPadding + Theme.Spacing.sm
            : layout.horizontalPadding + Theme.Spacing.md
    }

    private var floatingControlsBottomInset: CGFloat {
        layout.isCompact ? Theme.Spacing.xl : Theme.Spacing.xxxl
    }

    var body: some View {
        ZStack {
            // High-performance heatmap map
            HeatmapMapView(
                region: viewModel.mapRegion,
                waitTimePoints: viewModel.effectiveMapWaitTimePoints,
                boundaryCoordinates: viewModel.boundaryCoordinates,
                serviceAreaBoundaries: viewModel.serviceAreaBoundaries,
                showHeatmap: viewModel.effectiveMapShowHeatmap,
                heatmapOpacity: viewModel.heatmapState.baseOpacity,
                showUserLocation: viewModel.isShowingUserLocation,
                showWaymoCameraMonitoring: viewModel.shouldShowWaymoCameraAnnotations,
                waymoCameras: viewModel.waymoCameras,
                onZoomChange: { zoom in
                    viewModel.updateZoom(zoom)
                },
                onPointSelected: { point in
                    viewModel.selectPoint(point)
                },
                onCameraSelected: { camera in
                    viewModel.selectWaymoCamera(camera)
                },
                onHeatmapGenerating: { isGenerating in
                    viewModel.isGeneratingHeatmap = isGenerating
                }
            )
            .ignoresSafeArea()

            // Overlay UI
            VStack(spacing: 0) {
                // Header — full-width with edge-hugging controls (like Apple Maps)
                MapHeaderView(
                    cityNames: viewModel.uniqueCityNames,
                    selectedCityName: viewModel.selectedServiceArea?.name,
                    providersInCity: viewModel.selectedServiceArea.map { viewModel.providersForCity($0.name) } ?? [],
                    waitTimeProviders: viewModel.waitTimeProvidersInSelectedCity,
                    selectedWaitTimeProvider: viewModel.selectedWaitTimesProvider,
                    isTeslaBoundaryVisible: viewModel.isProviderEnabled(.tesla),
                    isWaymoBoundaryVisible: viewModel.isProviderEnabled(.waymo),
                    showHeatmap: viewModel.effectiveMapShowHeatmap,
                    isComputing: viewModel.isGeneratingHeatmap,
                    isWaymoCameraMonitoringAvailable: viewModel.waymoCameraMonitoringAvailable,
                    showWaymoCameraMonitoring: viewModel.showWaymoCameraMonitoring,
                    latestWaymoDetectionCount: viewModel.latestWaymoDetection?.waymoCount,
                    disableHeatmapControls: viewModel.showWaymoCameraMonitoring,
                    onSelectCity: { cityName in
                        Task { await viewModel.selectCity(cityName) }
                    },
                    onSelectWaitTimeProvider: { provider in
                        Task { await viewModel.selectWaitTimesProvider(provider) }
                    },
                    onToggleBoundaryProvider: { provider in
                        viewModel.toggleProvider(provider)
                    },
                    onToggleHeatmap: { viewModel.toggleHeatmap() },
                    onToggleWaymoCameraMonitoring: { viewModel.toggleWaymoCameraMonitoring() }
                )
                .padding(.horizontal, floatingControlsHorizontalInset)
                .padding(.top, topControlsTopInset)

                Spacer()

                // Location button at bottom right
                HStack(alignment: .bottom) {
                    if viewModel.showWaymoCameraMonitoring && viewModel.waymoCameraMonitoringAvailable {
                        if isWaymoMonitoringCardCollapsed {
                            WaymoCameraMonitoringCollapsedPill(
                                latestDetection: viewModel.latestWaymoDetection,
                                onExpand: {
                                    withAnimation(Theme.Animation.spring) {
                                        isWaymoMonitoringCardCollapsed = false
                                    }
                                }
                            )
                            .transition(.move(edge: .leading).combined(with: .opacity))
                        } else {
                            WaymoCameraMonitoringCard(
                                latestDetection: viewModel.latestWaymoDetection,
                                maxDetections: viewModel.maxWaymoDetectionsInRange,
                                cameras: viewModel.waymoCameras,
                                recentCameras: viewModel.recentWaymoCameraActivity,
                                isLoading: viewModel.isLoadingWaymoCameraMonitoring,
                                onSelectCamera: { camera in
                                    viewModel.selectWaymoCamera(camera)
                                },
                                onToggleCollapse: {
                                    withAnimation(Theme.Animation.spring) {
                                        isWaymoMonitoringCardCollapsed = true
                                    }
                                }
                            )
                            .frame(maxWidth: 265)
                            .transition(
                                .asymmetric(
                                    insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity
                                )
                            )
                        }
                    }

                    Spacer()
                    LocationButton(
                        isShowingUserLocation: viewModel.isShowingUserLocation,
                        onTap: { viewModel.toggleUserLocation() }
                    )
                }
                .padding(.horizontal, floatingControlsHorizontalInset)
                .padding(.bottom, floatingControlsBottomInset)
            }
        }
        .animation(Theme.Animation.normal, value: viewModel.selectedPoint?.id)
        .sheet(isPresented: $viewModel.isPointDetailSheetPresented, onDismiss: {
            viewModel.selectedPoint = nil
        }) {
            if let point = viewModel.selectedPoint {
                WaitTimePointDetailSheet(
                    point: point,
                    locationTitle: viewModel.pointDisplayTitle(for: point),
                    history: viewModel.pointHistory,
                    isLoading: viewModel.isLoadingPointHistory,
                    averageWaitTime: viewModel.selectedPointAverageWaitTime,
                    availabilityPercentage: viewModel.selectedPointAvailabilityPercentage,
                    onDismiss: { viewModel.dismissPointDetail() }
                )
            }
        }
        .sheet(isPresented: $viewModel.isWaymoCameraSheetPresented, onDismiss: {
            viewModel.dismissWaymoCameraDetail()
        }) {
            if let camera = viewModel.selectedWaymoCamera {
                WaymoCameraDetailSheet(
                    camera: camera,
                    detections: viewModel.selectedWaymoCameraDetections,
                    imageLastModified: viewModel.selectedWaymoCameraImageLastModified,
                    hasMore: viewModel.selectedWaymoCameraDetectionsHasMore,
                    isLoading: viewModel.isLoadingWaymoCameraDetections,
                    onLoadMore: {
                        Task { await viewModel.loadMoreWaymoCameraDetections() }
                    },
                    onDismiss: { viewModel.dismissWaymoCameraDetail() }
                )
            }
        }
        .task {
            await viewModel.loadServiceAreas(preferredArea: initialServiceArea)
        }
        .onChange(of: viewModel.showWaymoCameraMonitoring) {
            if !viewModel.showWaymoCameraMonitoring {
                isWaymoMonitoringCardCollapsed = true
            }
        }
    }
}

// MARK: - Map Header View

private struct MapHeaderView: View {
    let cityNames: [String]
    let selectedCityName: String?
    let providersInCity: [VehicleProvider]
    let waitTimeProviders: [VehicleProvider]
    let selectedWaitTimeProvider: VehicleProvider?
    let isTeslaBoundaryVisible: Bool
    let isWaymoBoundaryVisible: Bool
    let showHeatmap: Bool
    let isComputing: Bool
    let isWaymoCameraMonitoringAvailable: Bool
    let showWaymoCameraMonitoring: Bool
    let latestWaymoDetectionCount: Int?
    let disableHeatmapControls: Bool
    let onSelectCity: (String) -> Void
    let onSelectWaitTimeProvider: (VehicleProvider) -> Void
    let onToggleBoundaryProvider: (VehicleProvider) -> Void
    let onToggleHeatmap: () -> Void
    let onToggleWaymoCameraMonitoring: () -> Void

    var body: some View {
        Group {
            if #available(iOS 26, *) {
                GlassEffectContainer(spacing: 12) {
                    headerContent
                }
            } else {
                headerContent
            }
        }
    }

    private var headerContent: some View {
        VStack(spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                // City selector – floating pill
                Menu {
                    ForEach(cityNames, id: \.self) { cityName in
                        Button {
                            onSelectCity(cityName)
                        } label: {
                            HStack {
                                Text(cityName)
                                if selectedCityName == cityName {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    citySelectorLabel(selectedCityName ?? "Select")
                }
                .menuOrder(.fixed)

                if providersInCity.contains(.tesla) || providersInCity.contains(.waymo) {
                    Menu {
                        if providersInCity.contains(.tesla) {
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    onToggleBoundaryProvider(.tesla)
                                }
                            } label: {
                                Label("Tesla Service Area", systemImage: isTeslaBoundaryVisible ? "checkmark.circle.fill" : "circle")
                            }
                        }

                        if providersInCity.contains(.waymo) {
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    onToggleBoundaryProvider(.waymo)
                                }
                            } label: {
                                Label("Waymo Service Area", systemImage: isWaymoBoundaryVisible ? "checkmark.circle.fill" : "circle")
                            }
                        }

                        if providersInCity.contains(.tesla) && providersInCity.contains(.waymo) {
                            Divider()
                            Button {
                                if !isTeslaBoundaryVisible {
                                    onToggleBoundaryProvider(.tesla)
                                }
                                if !isWaymoBoundaryVisible {
                                    onToggleBoundaryProvider(.waymo)
                                }
                            } label: {
                                Label("Show All", systemImage: "eye")
                            }
                        }
                    } label: {
                        boundaryVisibilityMenuLabel
                    }
                    .menuOrder(.fixed)
                }

                Spacer()

                HStack(spacing: 2) {
                    if waitTimeProviders.count > 1 {
                        Menu {
                            ForEach(waitTimeProviders, id: \.self) { provider in
                                Button {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                        if !showHeatmap {
                                            onToggleHeatmap()
                                        }
                                        onSelectWaitTimeProvider(provider)
                                    }
                                } label: {
                                    Label(
                                        provider.displayName,
                                        systemImage: provider == activeWaitTimeProvider ? "checkmark.circle.fill" : "circle"
                                    )
                                }
                            }

                            Divider()

                            Button(action: onToggleHeatmap) {
                                Label(
                                    showHeatmap ? "Hide Heatmap" : "Show Heatmap",
                                    systemImage: showHeatmap ? "eye.slash" : "eye"
                                )
                            }
                        } label: {
                            heatmapControlIcon
                        }
                        .menuOrder(.fixed)
                        .buttonStyle(.plain)
                        .modifier(MapControlTapTarget())
                        .disabled(disableHeatmapControls)
                        .opacity(disableHeatmapControls ? 0.45 : 1)
                    } else {
                        // Heatmap toggle – floating circle button
                        Button(action: onToggleHeatmap) {
                            heatmapControlIcon
                                .opacity(disableHeatmapControls ? 0.45 : 1)
                        }
                        .buttonStyle(.plain)
                        .modifier(MapControlTapTarget())
                        .disabled(disableHeatmapControls)
                        .sensoryFeedback(.impact(flexibility: .solid), trigger: showHeatmap) { _, _ in
                            LocalPreferences.hapticsEnabled()
                        }
                    }

                    if isWaymoCameraMonitoringAvailable {
                        Button(action: onToggleWaymoCameraMonitoring) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: showWaymoCameraMonitoring ? "camera.fill" : "camera")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(showWaymoCameraMonitoring ? Theme.Colors.waymoTeal : .primary)
                                    .frame(width: 40, height: 40)
                                    .modifier(
                                        FloatingCircleStyle(
                                            isActive: showWaymoCameraMonitoring,
                                            activeTint: Theme.Colors.waymoTeal
                                        )
                                    )

                                if let latestWaymoDetectionCount,
                                   latestWaymoDetectionCount > 0 {
                                    Text(latestWaymoDetectionCount > 9 ? "9+" : "\(latestWaymoDetectionCount)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(Color.black.opacity(0.85))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Theme.Colors.waymoTeal, in: Capsule())
                                        .offset(x: 6, y: -6)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .modifier(MapControlTapTarget())
                        .sensoryFeedback(.impact(flexibility: .solid), trigger: showWaymoCameraMonitoring) { _, _ in
                            LocalPreferences.hapticsEnabled()
                        }
                        .accessibilityLabel("Toggle Waymo camera monitoring")
                    }
                }
            }
        }
    }

    private var activeWaitTimeProvider: VehicleProvider? {
        selectedWaitTimeProvider ?? waitTimeProviders.first
    }

    @ViewBuilder
    private var heatmapControlIcon: some View {
        ZStack {
            if isComputing && showHeatmap {
                ProgressView()
                    .scaleEffect(0.6)
                    .tint(.secondary)
            } else {
                Image(systemName: showHeatmap ? "square.stack.3d.up.fill" : "square.stack.3d.up")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(showHeatmap ? Color.accentColor : .primary)
            }
        }
        .frame(width: 40, height: 40)
        .modifier(FloatingCircleStyle(isActive: showHeatmap))
    }

    @ViewBuilder
    private func citySelectorLabel(_ cityName: String) -> some View {
        HStack(spacing: 8) {
            // Provider availability dots
            HStack(spacing: 3) {
                ForEach(providersInCity.prefix(2), id: \.self) { provider in
                    Circle()
                        .fill(provider.primaryColor)
                        .frame(width: 7, height: 7)
                }
            }
            .frame(width: 17, alignment: .leading)

            // Stable-width text slot: hidden texts for all cities
            // establish max width so the capsule never resizes
            ZStack {
                ForEach(cityNames, id: \.self) { name in
                    Text(name)
                        .hidden()
                }
                Text(cityName)
            }
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(height: 40)
        .modifier(FloatingCapsuleStyle())
    }

    private var totalBoundaryProviderCount: Int {
        providersInCity.filter { $0 == .tesla || $0 == .waymo }.count
    }

    private var visibleBoundaryCount: Int {
        var count = 0
        if providersInCity.contains(.tesla), isTeslaBoundaryVisible {
            count += 1
        }
        if providersInCity.contains(.waymo), isWaymoBoundaryVisible {
            count += 1
        }
        return count
    }

    @ViewBuilder
    private var boundaryVisibilityMenuLabel: some View {
        HStack(spacing: 6) {
            Image(systemName: visibleBoundaryCount == 0 ? "eye.slash" : "eye")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            Text(boundaryVisibilitySummaryText)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()

            Image(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(height: 40)
        .modifier(FloatingCapsuleStyle())
    }

    private var boundaryVisibilitySummaryText: String {
        if totalBoundaryProviderCount > 0 && visibleBoundaryCount == totalBoundaryProviderCount {
            return "Area: All"
        }
        if visibleBoundaryCount == 0 {
            return "Area: None"
        }
        return "Area: \(visibleBoundaryCount)"
    }

}

// MARK: - Waymo Camera Monitoring

private struct WaymoCameraMonitoringCard: View {
    let latestDetection: WaymoDetectionPoint?
    let maxDetections: Int
    let cameras: [WaymoCamera]
    let recentCameras: [WaymoCamera]
    let isLoading: Bool
    let onSelectCamera: (WaymoCamera) -> Void
    let onToggleCollapse: () -> Void

    private var hasData: Bool {
        latestDetection != nil || !cameras.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.waymoTeal)
                    .padding(8)
                    .background(Theme.Colors.waymoTeal.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text("CCTV Detections")
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(cameras.count) cameras with sightings")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                if let latest = latestDetection {
                    Label(
                        CameraTimeFormatter.relative(latest.timestamp),
                        systemImage: "dot.radiowaves.left.and.right"
                    )
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .labelStyle(.titleAndIcon)
                }

                Button(action: onToggleCollapse) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(6)
                        .background(Color.white.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Collapse CCTV detections")
            }

            if isLoading && !hasData {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Loading camera activity...")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            } else if let latest = latestDetection {
                HStack(alignment: .lastTextBaseline, spacing: Theme.Spacing.sm) {
                    Text("\(latest.waymoCount)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.waymoTeal)
                        .contentTransition(.numericText(value: Double(latest.waymoCount)))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Waymos detected")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("\(latest.camerasWithWaymos) of \(latest.camerasScanned) cameras active")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(maxDetections)")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("24h peak")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("No recent camera detections.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            if !recentCameras.isEmpty {
                Divider()
                    .overlay(Color.white.opacity(0.08))

                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text("Recent Activity")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    ForEach(recentCameras.prefix(3), id: \.id) { camera in
                        Button {
                            onSelectCamera(camera)
                        } label: {
                            HStack(spacing: Theme.Spacing.sm) {
                                Circle()
                                    .fill(Theme.Colors.waymoTeal.opacity(0.75))
                                    .frame(width: 7, height: 7)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(camera.name ?? "CCTV Camera")
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                        .foregroundStyle(.primary)
                                    Text(CameraTimeFormatter.relative(camera.lastDetection?.timestamp))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 0)

                                if let waymoCount = camera.lastDetection?.waymoCount {
                                    Text("\(waymoCount)")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(Color.black.opacity(0.8))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Theme.Colors.waymoTeal, in: Capsule())
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .modifier(FloatingRoundedRectStyle(cornerRadius: Theme.CornerRadius.xl, activeTint: Theme.Colors.waymoTeal))
        .contentShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
    }
}

private struct WaymoCameraMonitoringCollapsedPill: View {
    let latestDetection: WaymoDetectionPoint?
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.Colors.waymoTeal)

                if let latestDetection {
                    Text("\(latestDetection.waymoCount)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
        .modifier(FloatingRoundedRectStyle(cornerRadius: Theme.CornerRadius.full, activeTint: Theme.Colors.waymoTeal))
        .accessibilityLabel("Expand CCTV detections")
    }
}

private struct WaymoCameraDetailSheet: View {
    let camera: WaymoCamera
    let detections: [WaymoCameraDetection]
    let imageLastModified: Date?
    let hasMore: Bool
    let isLoading: Bool
    let onLoadMore: () -> Void
    let onDismiss: () -> Void

    @State private var selectedDetection: WaymoCameraDetection?
    @Environment(\.appLayoutContext) private var layout

    private var columns: [GridItem] {
        layout.adaptiveGridColumns(
            minCardWidth: 180,
            spacing: Theme.Spacing.sm,
            minColumns: 2,
            maxColumns: 4
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.Colors.background
                    .ignoresSafeArea()

                AdaptiveContentContainer(maxWidth: AppLayoutContext.ContentWidth.form) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                            WaymoCameraLiveImageCard(camera: camera, imageLastModified: imageLastModified)

                            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                                Text("Detection History")
                                    .font(.system(size: 14, weight: .semibold))
                                    .padding(.horizontal, 2)

                                if detections.isEmpty && !isLoading {
                                    VStack(spacing: Theme.Spacing.sm) {
                                        Image(systemName: "camera")
                                            .font(.system(size: 30, weight: .light))
                                            .foregroundStyle(.secondary)
                                        Text("No detection images yet")
                                            .font(.system(size: 13, weight: .semibold))
                                        Text("Images appear here when Waymos are detected.")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 30)
                                } else {
                                    LazyVGrid(columns: columns, spacing: Theme.Spacing.sm) {
                                        ForEach(detections, id: \.id) { detection in
                                            WaymoCameraDetectionCard(
                                                detection: detection,
                                                onTap: { selectedDetection = detection }
                                            )
                                        }
                                    }
                                }

                                if isLoading {
                                    HStack {
                                        Spacer()
                                        ProgressView()
                                            .padding(.vertical, Theme.Spacing.sm)
                                        Spacer()
                                    }
                                } else if hasMore {
                                    Button(action: onLoadMore) {
                                        Label("Load More", systemImage: "chevron.down")
                                            .font(.system(size: 13, weight: .semibold))
                                            .frame(maxWidth: .infinity)
                                    }
                                    .modifier(WaymoLoadMoreButtonStyle())
                                }
                            }
                        }
                        .padding(.bottom, Theme.Spacing.xxl)
                    }
                }
            }
            .navigationTitle(camera.name ?? "CCTV Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.Colors.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onDismiss()
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationSizing(.form)
        .sheet(item: $selectedDetection) { detection in
            WaymoDetectionImageViewer(
                detection: detection,
                cameraName: camera.name ?? "CCTV Camera"
            )
        }
    }
}

private struct WaymoCameraLiveImageCard: View {
    let camera: WaymoCamera
    let imageLastModified: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(
                    url: URL(string: "https://cctv.austinmobility.io/image/\(camera.id).jpg"),
                    transaction: Transaction(animation: nil)
                ) { phase in
                    switch phase {
                    case .empty:
                        Rectangle()
                            .fill(.black.opacity(0.2))
                            .overlay {
                                ProgressView()
                            }
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        Rectangle()
                            .fill(.black.opacity(0.2))
                            .overlay {
                                VStack(spacing: 6) {
                                    Image(systemName: "camera")
                                        .font(.system(size: 28, weight: .light))
                                    Text("Camera image unavailable")
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundStyle(.secondary)
                            }
                    @unknown default:
                        EmptyView()
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.large))

                if let imageLastModified {
                    Text("Updated \(CameraTimeFormatter.relative(imageLastModified))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(Theme.Spacing.sm)
                }
            }

            HStack(spacing: Theme.Spacing.sm) {
                Text("\(camera.totalSpottings) sightings")
                    .font(.system(size: 12, weight: .semibold))
                Text("•")
                    .foregroundStyle(.secondary)
                Text("\(camera.totalWaymoCount) total Waymos (24h)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Theme.Spacing.md)
        .modifier(CameraSheetCardStyle(cornerRadius: Theme.CornerRadius.large))
    }
}

private struct WaymoCameraDetectionCard: View {
    let detection: WaymoCameraDetection
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    detectionImage
                        .frame(maxWidth: .infinity)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipped()

                    Text("\(detection.waymoCount)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Theme.Colors.waymoTeal, in: Capsule())
                        .padding(Theme.Spacing.xs)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(CameraTimeFormatter.relative(detection.timestamp))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.primary)

                    if let confidence = detection.confidence {
                        Text("\(Int((confidence * 100).rounded()))% confidence")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.Spacing.sm)
            }
            .modifier(CameraSheetCardStyle(cornerRadius: Theme.CornerRadius.medium))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detectionImage: some View {
        if let imageUrl = detection.imageUrl,
           let url = URL(string: imageUrl) {
            AsyncImage(url: url, transaction: Transaction(animation: nil)) { phase in
                switch phase {
                case .empty:
                    ZStack {
                        Rectangle().fill(.black.opacity(0.22))
                        ProgressView().controlSize(.small)
                    }
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    placeholderImage
                @unknown default:
                    placeholderImage
                }
            }
        } else {
            placeholderImage
        }
    }

    private var placeholderImage: some View {
        Rectangle()
            .fill(.black.opacity(0.18))
            .overlay {
                Image(systemName: "camera")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(.secondary)
            }
    }
}

private struct WaymoDetectionImageViewer: View {
    let detection: WaymoCameraDetection
    let cameraName: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let imageUrl = detection.imageUrl,
                   let url = URL(string: imageUrl) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ProgressView().tint(.white)
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        case .failure:
                            Text("Image unavailable")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.8))
                        @unknown default:
                            EmptyView()
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.sm)
                }
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: Theme.Spacing.xs) {
                    Text(cameraName)
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(detection.waymoCount) Waymo • \(CameraTimeFormatter.absolute(detection.timestamp))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(.white)
                .padding(.vertical, Theme.Spacing.md)
                .padding(.horizontal, Theme.Spacing.lg)
                .background(.black.opacity(0.65), in: Capsule())
                .padding(.bottom, Theme.Spacing.xxl)
            }
            .navigationTitle("Detection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
            }
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationSizing(.form)
    }
}

private enum CameraTimeFormatter {
    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    private static let absoluteFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func relative(_ date: Date?) -> String {
        guard let date else { return "just now" }
        return relativeFormatter.localizedString(for: date, relativeTo: Date())
    }

    static func absolute(_ date: Date?) -> String {
        guard let date else { return "Unknown time" }
        return absoluteFormatter.string(from: date)
    }
}

// MARK: - Legacy Components (kept for compatibility)

struct WaitTimeMarkerView: View {
    let point: UnifiedWaitTime
    let isSelected: Bool
    let zoom: Double
    let onTap: () -> Void

    private var markerSize: CGFloat {
        let minZoom: Double = 9
        let maxZoom: Double = 14
        let minSize: CGFloat = 6
        let maxSize: CGFloat = 42

        let clampedZoom = min(max(zoom, minZoom), maxZoom)
        let progress = (clampedZoom - minZoom) / (maxZoom - minZoom)
        let baseSize = minSize + (maxSize - minSize) * progress

        return isSelected ? min(baseSize * 1.15, 48) : baseSize
    }

    private var showLabel: Bool { markerSize >= 24 }
    private var fontSize: CGFloat { max(9, min(16, markerSize * 0.35)) }

    private var waitTimeText: String {
        guard let eta = point.etaMinutes else { return "—" }
        return eta < 1 ? "<1" : String(format: "%.0f", eta)
    }

    var body: some View {
        Button(action: onTap) {
            markerContent
                .animation(.easeInOut(duration: 0.15), value: markerSize)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var markerContent: some View {
        if showLabel {
            ZStack {
                Circle()
                    .fill(point.status.color)
                    .frame(width: markerSize, height: markerSize)

                Circle()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: markerSize - 4, height: markerSize - 4)

                VStack(spacing: -1) {
                    Text(waitTimeText)
                        .font(.system(size: fontSize, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    if markerSize >= 40 {
                        Text("min")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
            .shadow(color: point.status.color.opacity(0.5), radius: isSelected ? 8 : 3)
            .overlay {
                if isSelected {
                    Circle()
                        .strokeBorder(Color.white, lineWidth: 3)
                        .frame(width: markerSize + 4, height: markerSize + 4)
                }
            }
        } else {
            Circle()
                .fill(point.status.color)
                .frame(width: markerSize, height: markerSize)
                .overlay {
                    Circle()
                        .strokeBorder(
                            isSelected ? Color.white : Color.white.opacity(0.5),
                            lineWidth: isSelected ? 2 : 1
                        )
                }
                .shadow(color: point.status.color.opacity(0.5), radius: isSelected ? 6 : 2)
        }
    }
}

struct ServiceAreaPicker: View {
    let serviceAreas: [ServiceArea]
    let selectedArea: ServiceArea?
    let isLoading: Bool
    let onSelect: (ServiceArea) -> Void

    var body: some View {
        Menu {
            ForEach(serviceAreas) { area in
                Button {
                    onSelect(area)
                } label: {
                    HStack {
                        Text(area.name)
                        if selectedArea?.id == area.id {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: Theme.Spacing.sm) {
                if isLoading {
                    ProgressView().scaleEffect(0.7)
                } else {
                    Image(systemName: "mappin.circle.fill")
                }
                Text(selectedArea?.name ?? "Select Area")
                Image(systemName: "chevron.down").font(.caption)
            }
            .font(Theme.Typography.subheadline)
            .fontWeight(.medium)
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, Theme.Spacing.sm)
            .background(Theme.Colors.glass)
            .clipShape(Capsule())
        }
        .disabled(isLoading)
    }
}

struct HeatmapToggleButton: View {
    let isEnabled: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: isEnabled ? "square.stack.3d.up.fill" : "square.stack.3d.up")
                Text("Heat")
            }
            .font(Theme.Typography.caption)
            .fontWeight(.medium)
            .padding(.horizontal, Theme.Spacing.md)
            .padding(.vertical, Theme.Spacing.sm)
            .background(isEnabled ? Theme.Colors.goldPrimary.opacity(0.2) : Theme.Colors.glass)
            .foregroundStyle(isEnabled ? Theme.Colors.goldPrimary : Theme.Colors.textSecondary)
            .clipShape(Capsule())
        }
    }
}

struct WaitTimeAnnotationView: View {
    let point: UnifiedWaitTime
    let isSelected: Bool
    let zoom: Double
    let onTap: () -> Void

    var body: some View {
        WaitTimeMarkerView(point: point, isSelected: isSelected, zoom: zoom, onTap: onTap)
    }
}

// MARK: - Location Button

struct LocationButton: View {
    let isShowingUserLocation: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Image(systemName: isShowingUserLocation ? "location.fill" : "location")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isShowingUserLocation ? Color.accentColor : .primary)
                .frame(width: 44, height: 44)
                .modifier(FloatingCircleStyle(isActive: isShowingUserLocation))
        }
        .buttonStyle(.plain)
        .modifier(MapControlTapTarget())
        .sensoryFeedback(.impact(flexibility: .solid), trigger: isShowingUserLocation) { _, _ in
            LocalPreferences.hapticsEnabled()
        }
    }
}

// MARK: - Floating Control Styles

private struct FloatingCapsuleStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
    }
}

private struct MapControlTapTarget: ViewModifier {
    func body(content: Content) -> some View {
        content
            .contentShape(Circle())
            .frame(width: 48, height: 48)
            .background(
                Circle().fill(Color.black.opacity(0.001))
            )
    }
}

private struct FloatingCircleStyle: ViewModifier {
    let isActive: Bool
    var activeTint: Color = Color.accentColor

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .glassEffect(
                    .regular
                        .tint(isActive ? activeTint.opacity(0.2) : .clear)
                        .interactive(),
                    in: .circle
                )
        } else {
            content
                .background {
                    if isActive {
                        Circle().fill(activeTint.opacity(0.15))
                    }
                }
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
    }
}

private struct FloatingRoundedRectStyle: ViewModifier {
    let cornerRadius: CGFloat
    let activeTint: Color

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .glassEffect(
                    .regular
                        .tint(activeTint.opacity(0.14))
                        .interactive(),
                    in: .rect(cornerRadius: cornerRadius)
                )
        } else {
            content
                .background(
                    .regularMaterial,
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(activeTint.opacity(0.2), lineWidth: 0.8)
                }
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        }
    }
}

private struct CameraSheetCardStyle: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.Colors.secondaryBackground)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.Colors.borderLight.opacity(0.8), lineWidth: 0.8)
            }
    }
}

private struct WaymoLoadMoreButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.borderedProminent)
            .tint(Theme.Colors.waymoTeal)
    }
}

#Preview {
    MapTabView()
}
