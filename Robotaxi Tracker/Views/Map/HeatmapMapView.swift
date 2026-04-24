//
//  HeatmapMapView.swift
//  Robotaxi Tracker
//
//  UIViewRepresentable wrapper for MKMapView with high-performance heatmap overlay.
//  Uses pre-rendered bitmap instead of thousands of polygons for smooth rendering.
//

import SwiftUI
import MapKit

// MARK: - Heatmap Map View

// MARK: - Service Area Boundary
struct ServiceAreaBoundary: Identifiable, Equatable {
    let id: String
    let provider: VehicleProvider
    let coordinates: [CLLocationCoordinate2D]
    let isSelected: Bool

    static func == (lhs: ServiceAreaBoundary, rhs: ServiceAreaBoundary) -> Bool {
        lhs.id == rhs.id && lhs.isSelected == rhs.isSelected
    }
}

struct HeatmapMapView: UIViewRepresentable {
    // MARK: - Data
    let region: MKCoordinateRegion
    let waitTimePoints: [UnifiedWaitTime]
    let boundaryCoordinates: [CLLocationCoordinate2D]
    let serviceAreaBoundaries: [ServiceAreaBoundary]
    let showHeatmap: Bool
    let heatmapOpacity: Double
    var showUserLocation: Bool = false
    let showWaymoCameraMonitoring: Bool
    let waymoCameras: [WaymoCamera]

    // MARK: - Callbacks
    var onZoomChange: ((Double) -> Void)?
    var onPointSelected: ((UnifiedWaitTime) -> Void)?
    var onCameraSelected: ((WaymoCamera) -> Void)?
    var onHeatmapGenerating: ((Bool) -> Void)?

    // MARK: - UIViewRepresentable

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.pointOfInterestFilter = .excludingAll
        mapView.showsBuildings = false
        mapView.showsTraffic = false
        mapView.showsCompass = false
        mapView.showsScale = false
        mapView.showsUserLocation = showUserLocation

        // Dark muted map style – similar to Mapbox dark theme
        let config = MKStandardMapConfiguration(emphasisStyle: .muted)
        config.pointOfInterestFilter = .excludingAll
        config.showsTraffic = false
        mapView.preferredConfiguration = config
        mapView.overrideUserInterfaceStyle = .dark

        // Set initial region
        mapView.setRegion(region, animated: false)

        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coordinator = context.coordinator

        // Update user location display
        if mapView.showsUserLocation != showUserLocation {
            mapView.showsUserLocation = showUserLocation
        }

        // Only update region if it changed significantly (e.g., service area switch)
        // Use a larger tolerance to avoid resetting on minor SwiftUI re-renders
        // while still responding to explicit service area changes
        let currentCenter = mapView.centerCoordinate
        let significantChange = 0.05  // ~5.5km at equator - enough to detect city change

        if abs(currentCenter.latitude - region.center.latitude) > significantChange ||
            abs(currentCenter.longitude - region.center.longitude) > significantChange {
            coordinator.markSignificantRegionChange()
            mapView.setRegion(region, animated: true)
        }

        // Update heatmap overlay
        coordinator.updateHeatmapOverlay(
            mapView: mapView,
            points: waitTimePoints,
            boundary: boundaryCoordinates,
            showHeatmap: showHeatmap,
            opacity: heatmapOpacity
        )

        // Update annotations
        coordinator.updateAnnotations(
            mapView: mapView,
            points: waitTimePoints,
            showWaymoCameraMonitoring: showWaymoCameraMonitoring,
            cameras: waymoCameras
        )

        // Update boundary overlays for all service areas
        coordinator.updateBoundaryOverlays(
            mapView: mapView,
            boundaries: serviceAreaBoundaries,
            legacyBoundary: boundaryCoordinates
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, MKMapViewDelegate {
        let parent: HeatmapMapView

        private struct HeatmapRequest {
            let hash: Int
            let points: [UnifiedWaitTime]
            let boundary: [CLLocationCoordinate2D]
            let opacity: Double
        }

        private var currentHeatmapOverlay: HeatmapOverlay?
        private var currentBoundaryOverlays: [String: MKPolygon] = [:]  // id -> overlay
        private var currentBoundaryHash: Int = 0
        private var lastPointsHash: Int = 0
        private var lastBoundariesHash: Int = 0
        private var lastAnnotationsHash: Int = 0
        private var lastZoomLevel: Int = 0  // Discretized zoom for marker size updates
        private var isGeneratingHeatmap = false
        private var heatmapGenerationTask: Task<Void, Never>?
        private var queuedHeatmapRequest: HeatmapRequest?
        private var cachedHeatmapImages: [Int: CGImage] = [:]
        private var hasCompletedInitialRender = false
        private var deferredHeatmapWorkItem: DispatchWorkItem?
        private var lastSignificantRegionChangeAt: Date = .distantPast
        private var isHeatmapEnabled = false
        private let maxCachedHeatmapImages = 24

        init(parent: HeatmapMapView) {
            self.parent = parent
        }

        // MARK: - Heatmap Update

        func updateHeatmapOverlay(
            mapView: MKMapView,
            points: [UnifiedWaitTime],
            boundary: [CLLocationCoordinate2D],
            showHeatmap: Bool,
            opacity: Double
        ) {
            isHeatmapEnabled = showHeatmap

            // Remove if not showing
            guard showHeatmap && !boundary.isEmpty && !points.isEmpty else {
                deferredHeatmapWorkItem?.cancel()
                heatmapGenerationTask?.cancel()
                queuedHeatmapRequest = nil
                isGeneratingHeatmap = false
                parent.onHeatmapGenerating?(false)
                if let overlay = currentHeatmapOverlay {
                    mapView.removeOverlay(overlay)
                    currentHeatmapOverlay = nil
                }
                currentBoundaryHash = 0
                return
            }

            // Check if data changed
            let newHash = computeHash(points: points, boundary: boundary)
            let dataChanged = newHash != lastPointsHash
            let boundaryHash = computeBoundaryHash(boundary)

            // Update opacity if overlay exists
            if let overlay = currentHeatmapOverlay {
                if abs(Double(overlay.opacity) - opacity) >= 0.01 {
                    overlay.opacity = CGFloat(opacity)

                    // Force redraw if opacity changed significantly
                    if let renderer = mapView.renderer(for: overlay) {
                        renderer.setNeedsDisplay()
                    }
                }
            }

            if !dataChanged {
                if currentHeatmapOverlay == nil,
                   let cachedImage = cachedHeatmapImages[newHash] {
                    applyHeatmapImage(
                        cachedImage,
                        mapView: mapView,
                        boundary: boundary,
                        boundaryHash: boundaryHash,
                        opacity: opacity
                    )
                } else if currentHeatmapOverlay == nil {
                    parent.onHeatmapGenerating?(true)
                    generateHeatmapAsync(
                        mapView: mapView,
                        request: HeatmapRequest(
                            hash: newHash,
                            points: points,
                            boundary: boundary,
                            opacity: opacity
                        )
                    )
                }
                return
            }

            // Only regenerate if data changed
            lastPointsHash = newHash
            queuedHeatmapRequest = nil

            // Cancel any pending deferred work
            deferredHeatmapWorkItem?.cancel()

            // Fast-path cache hit: avoid regeneration entirely.
            if let cachedImage = cachedHeatmapImages[newHash] {
                applyHeatmapImage(
                    cachedImage,
                    mapView: mapView,
                    boundary: boundary,
                    boundaryHash: boundaryHash,
                    opacity: opacity
                )
                parent.onHeatmapGenerating?(false)
                return
            }

            let request = HeatmapRequest(
                hash: newHash,
                points: points,
                boundary: boundary,
                opacity: opacity
            )

            // Defer heatmap generation to allow initial map render to complete first
            // This prevents UI freezes on initial load
            let workItem = DispatchWorkItem { [weak self] in
                self?.generateHeatmapAsync(
                    mapView: mapView,
                    request: request
                )
            }
            deferredHeatmapWorkItem = workItem

            // Signal generation state only for real work.
            parent.onHeatmapGenerating?(true)

            // Let region transition settle before kicking off heavy bitmap generation.
            let elapsed = Date().timeIntervalSince(lastSignificantRegionChangeAt)
            let regionCooldownRemaining = max(0, 0.45 - elapsed)
            let baseDelay: TimeInterval = hasCompletedInitialRender ? 0.08 : 0.18
            let delay = max(baseDelay, regionCooldownRemaining)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }

        private func generateHeatmapAsync(
            mapView: MKMapView,
            request: HeatmapRequest
        ) {
            if isGeneratingHeatmap {
                queuedHeatmapRequest = request
                return
            }

            isGeneratingHeatmap = true
            heatmapGenerationTask = Task.detached(priority: .userInitiated) { [weak self] in
                guard let self = self else { return }

                // Convert points to image data
                let (dataPoints, normalizedBoundary) = HeatmapImageGenerator.convertPoints(
                    request.points,
                    boundary: request.boundary
                )

                if Task.isCancelled { return }

                // Generate heatmap image
                let image = HeatmapImageGenerator.generateImage(
                    points: dataPoints,
                    boundary: normalizedBoundary,
                    config: .init(
                        imageSize: CGSize(width: 256, height: 256),
                        blurRadius: 10,
                        pointRadius: 30
                    )
                )

                if Task.isCancelled { return }

                // Update on main thread
                await MainActor.run {
                    self.heatmapGenerationTask = nil
                    self.isGeneratingHeatmap = false
                    self.hasCompletedInitialRender = true

                    if let image {
                        self.cacheHeatmapImage(image, for: request.hash)
                    }

                    if request.hash == self.lastPointsHash,
                       self.isHeatmapEnabled,
                       let image {
                        let boundaryHash = self.computeBoundaryHash(request.boundary)
                        self.applyHeatmapImage(
                            image,
                            mapView: mapView,
                            boundary: request.boundary,
                            boundaryHash: boundaryHash,
                            opacity: request.opacity
                        )
                    }

                    if let pending = self.queuedHeatmapRequest,
                       pending.hash != request.hash {
                        self.queuedHeatmapRequest = nil
                        self.generateHeatmapAsync(mapView: mapView, request: pending)
                    } else {
                        self.parent.onHeatmapGenerating?(false)
                    }
                }
            }
        }

        private func cacheHeatmapImage(_ image: CGImage, for hash: Int) {
            cachedHeatmapImages[hash] = image
            if cachedHeatmapImages.count > maxCachedHeatmapImages,
               let keyToRemove = cachedHeatmapImages.keys.first {
                cachedHeatmapImages.removeValue(forKey: keyToRemove)
            }
        }

        private func applyHeatmapImage(
            _ image: CGImage,
            mapView: MKMapView,
            boundary: [CLLocationCoordinate2D],
            boundaryHash: Int,
            opacity: Double
        ) {
            if let overlay = currentHeatmapOverlay,
               boundaryHash == currentBoundaryHash {
                overlay.heatmapImage = image
                overlay.opacity = CGFloat(opacity)
                if let renderer = mapView.renderer(for: overlay) {
                    renderer.setNeedsDisplay()
                }
                return
            }

            if let oldOverlay = currentHeatmapOverlay {
                mapView.removeOverlay(oldOverlay)
            }

            let newOverlay = HeatmapOverlay(boundaryCoordinates: boundary)
            newOverlay.heatmapImage = image
            newOverlay.opacity = CGFloat(opacity)
            mapView.addOverlay(newOverlay, level: .aboveRoads)
            currentHeatmapOverlay = newOverlay
            currentBoundaryHash = boundaryHash
        }

        // MARK: - Boundary Overlays

        func updateBoundaryOverlays(
            mapView: MKMapView,
            boundaries: [ServiceAreaBoundary],
            legacyBoundary: [CLLocationCoordinate2D]
        ) {
            let newHash = computeBoundariesHash(boundaries)

            guard newHash != lastBoundariesHash else { return }
            lastBoundariesHash = newHash

            // Remove all old boundary overlays
            for overlay in currentBoundaryOverlays.values {
                mapView.removeOverlay(overlay)
            }
            currentBoundaryOverlays.removeAll()

            // Draw non-selected first, selected last so active provider edge stays readable.
            let sortedBoundaries = boundaries.sorted { lhs, rhs in
                if lhs.isSelected != rhs.isSelected {
                    return !lhs.isSelected && rhs.isSelected
                }
                if lhs.provider != rhs.provider {
                    return lhs.provider.rawValue < rhs.provider.rawValue
                }
                return lhs.id < rhs.id
            }

            // Add new boundary overlays
            for boundary in sortedBoundaries {
                guard !boundary.coordinates.isEmpty else { continue }

                let polygon = ProviderPolygon(
                    coordinates: boundary.coordinates,
                    count: boundary.coordinates.count
                )
                polygon.provider = boundary.provider
                polygon.isSelected = boundary.isSelected

                mapView.addOverlay(polygon, level: .aboveLabels)
                currentBoundaryOverlays[boundary.id] = polygon
            }
        }

        private func computeBoundariesHash(_ boundaries: [ServiceAreaBoundary]) -> Int {
            var hasher = Hasher()
            for boundary in boundaries {
                hasher.combine(boundary.id)
                hasher.combine(boundary.isSelected)
                hasher.combine(boundary.coordinates.count)
            }
            return hasher.finalize()
        }

        // MARK: - Annotations

        func updateAnnotations(
            mapView: MKMapView,
            points: [UnifiedWaitTime],
            showWaymoCameraMonitoring: Bool,
            cameras: [WaymoCamera]
        ) {
            // Compute hash to check if data actually changed
            let newHash = computeAnnotationsHash(
                points: points,
                showWaymoCameraMonitoring: showWaymoCameraMonitoring,
                cameras: cameras
            )
            guard newHash != lastAnnotationsHash else { return }
            lastAnnotationsHash = newHash

            // Build new annotations
            var annotations: [MKAnnotation] = points.map { WaitTimeAnnotation(point: $0) }
            if showWaymoCameraMonitoring {
                annotations.append(contentsOf: cameras.map { WaymoCameraAnnotation(camera: $0) })
            }

            // Replace annotation set without implicit animation to keep pan/zoom smooth.
            let existingAnnotations = mapView.annotations.filter { !($0 is MKUserLocation) }
            UIView.performWithoutAnimation {
                mapView.removeAnnotations(existingAnnotations)
                mapView.addAnnotations(annotations)
            }
        }

        private func computeAnnotationsHash(
            points: [UnifiedWaitTime],
            showWaymoCameraMonitoring: Bool,
            cameras: [WaymoCamera]
        ) -> Int {
            var hasher = Hasher()
            for point in points {
                hasher.combine(point.pointLabel)
                hasher.combine(point.etaMinutes)
            }
            hasher.combine(points.count)
            hasher.combine(showWaymoCameraMonitoring)
            if showWaymoCameraMonitoring {
                for camera in cameras {
                    hasher.combine(camera.id)
                    hasher.combine(Int((camera.lat * 10_000).rounded()))
                    hasher.combine(Int((camera.lng * 10_000).rounded()))
                    hasher.combine(camera.lastDetection?.waymoCount ?? 0)
                }
                hasher.combine(cameras.count)
            }
            return hasher.finalize()
        }

        // MARK: - MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let heatmapOverlay = overlay as? HeatmapOverlay {
                return HeatmapOverlayRenderer(overlay: heatmapOverlay)
            }

            if let providerPolygon = overlay as? ProviderPolygon {
                let renderer = MKPolygonRenderer(polygon: providerPolygon)

                // Use provider-specific colors
                let color: UIColor
                switch providerPolygon.provider {
                case .tesla:
                    color = UIColor(Theme.Colors.teslaRed)
                case .waymo:
                    color = UIColor(VehicleProvider.waymo.primaryColor)
                }

                // Shade both service areas. Keep alpha low so overlap remains legible.
                renderer.fillColor = color.withAlphaComponent(providerPolygon.isSelected ? 0.16 : 0.10)
                renderer.strokeColor = color.withAlphaComponent(providerPolygon.isSelected ? 0.95 : 0.80)
                renderer.lineWidth = providerPolygon.isSelected ? 3 : 2
                renderer.lineJoin = .round
                renderer.lineCap = .round

                // Distinct edge treatment helps when Tesla and Waymo polygons overlap.
                if providerPolygon.provider == .waymo {
                    renderer.lineDashPattern = [8, 4]
                } else {
                    renderer.lineDashPattern = nil
                }

                return renderer
            }

            if let polygon = overlay as? MKPolygon {
                let renderer = MKPolygonRenderer(polygon: polygon)
                renderer.strokeColor = UIColor(Theme.Colors.goldPrimary).withAlphaComponent(0.6)
                renderer.lineWidth = 2
                renderer.fillColor = nil
                return renderer
            }

            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let clusterAnnotation = annotation as? MKClusterAnnotation {
                let identifier = "WaymoCameraCluster"
                let clusterView: MKMarkerAnnotationView
                if let dequeued = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView {
                    clusterView = dequeued
                    clusterView.annotation = clusterAnnotation
                } else {
                    clusterView = MKMarkerAnnotationView(annotation: clusterAnnotation, reuseIdentifier: identifier)
                }

                let memberCount = clusterAnnotation.memberAnnotations.count
                clusterView.canShowCallout = false
                clusterView.clusteringIdentifier = nil
                clusterView.collisionMode = .circle
                clusterView.displayPriority = .required
                clusterView.markerTintColor = UIColor(Theme.Colors.waymoTeal)
                clusterView.glyphText = memberCount > 99 ? "99+" : "\(memberCount)"
                clusterView.glyphTintColor = .white
                clusterView.titleVisibility = .hidden
                clusterView.subtitleVisibility = .hidden
                return clusterView
            }

            if let waitTimeAnnotation = annotation as? WaitTimeAnnotation {
                let identifier = "WaitTimeMarker"
                var annotationView = mapView.dequeueReusableAnnotationView(withIdentifier: identifier)

                if annotationView == nil {
                    annotationView = MKAnnotationView(annotation: annotation, reuseIdentifier: identifier)
                    annotationView?.canShowCallout = false
                    annotationView?.collisionMode = .circle
                    annotationView?.displayPriority = .defaultLow
                } else {
                    annotationView?.annotation = annotation
                    annotationView?.subviews.forEach { $0.removeFromSuperview() }
                }

                let point = waitTimeAnnotation.point
                let markerView = createMarkerView(for: point, zoom: calculateZoom(mapView))
                annotationView?.addSubview(markerView)
                annotationView?.frame = markerView.bounds
                annotationView?.centerOffset = CGPoint(x: 0, y: -markerView.bounds.height / 2)
                return annotationView
            }

            if let cameraAnnotation = annotation as? WaymoCameraAnnotation {
                let identifier = "WaymoCameraMarker"
                let cameraView: MKMarkerAnnotationView
                if let dequeued = mapView.dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView {
                    cameraView = dequeued
                    cameraView.annotation = cameraAnnotation
                } else {
                    cameraView = MKMarkerAnnotationView(annotation: cameraAnnotation, reuseIdentifier: identifier)
                }

                cameraView.canShowCallout = false
                cameraView.collisionMode = .circle
                cameraView.displayPriority = .defaultHigh
                cameraView.clusteringIdentifier = "WaymoCameraClusterGroup"
                cameraView.markerTintColor = UIColor(Theme.Colors.waymoTeal)
                cameraView.glyphImage = UIImage(systemName: "camera.fill")
                cameraView.glyphTintColor = .white
                cameraView.titleVisibility = .hidden
                cameraView.subtitleVisibility = .hidden

                if let lastDetection = cameraAnnotation.camera.lastDetection {
                    let ageHours = Date().timeIntervalSince(lastDetection.timestamp) / 3600
                    if ageHours > 12 {
                        cameraView.alpha = 0.55
                    } else if ageHours > 6 {
                        cameraView.alpha = 0.72
                    } else {
                        cameraView.alpha = 1.0
                    }
                } else {
                    cameraView.alpha = 1.0
                }

                return cameraView
            }

            return nil
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            let zoom = calculateZoom(mapView)
            parent.onZoomChange?(zoom)

            // Update heatmap opacity based on zoom
            if let overlay = currentHeatmapOverlay {
                let newOpacity = calculateHeatmapOpacity(zoom: zoom, baseOpacity: parent.heatmapOpacity)
                overlay.opacity = CGFloat(newOpacity)

                if let renderer = mapView.renderer(for: overlay) {
                    renderer.setNeedsDisplay()
                }
            }

            // Camera mode keeps a fixed marker footprint to avoid heavy annotation churn.
            if parent.showWaymoCameraMonitoring {
                return
            }

            // Update marker sizes when zoom level changes significantly
            let newZoomLevel = Int(zoom * 2)  // Discretize to avoid too frequent updates
            if newZoomLevel != lastZoomLevel {
                lastZoomLevel = newZoomLevel
                updateMarkerSizes(mapView: mapView, zoom: zoom)
            }
        }

        func markSignificantRegionChange() {
            lastSignificantRegionChangeAt = Date()
        }

        /// Update all marker sizes based on current zoom level
        private func updateMarkerSizes(mapView: MKMapView, zoom: Double) {
            for annotation in mapView.annotations {
                guard let waitTimeAnnotation = annotation as? WaitTimeAnnotation,
                      let annotationView = mapView.view(for: annotation) else {
                    continue
                }

                annotationView.subviews.forEach { $0.removeFromSuperview() }

                let markerView = createMarkerView(for: waitTimeAnnotation.point, zoom: zoom)
                annotationView.addSubview(markerView)
                annotationView.frame = markerView.bounds
                annotationView.centerOffset = CGPoint(x: 0, y: -markerView.bounds.height / 2)
            }
        }

        func mapView(_ mapView: MKMapView, didSelect annotation: MKAnnotation) {
            if let clusterAnnotation = annotation as? MKClusterAnnotation {
                mapView.showAnnotations(clusterAnnotation.memberAnnotations, animated: true)
            } else if let waitTimeAnnotation = annotation as? WaitTimeAnnotation {
                parent.onPointSelected?(waitTimeAnnotation.point)
            } else if let cameraAnnotation = annotation as? WaymoCameraAnnotation {
                parent.onCameraSelected?(cameraAnnotation.camera)
            }
            mapView.deselectAnnotation(annotation, animated: false)
        }

        // MARK: - Helpers

        private func calculateZoom(_ mapView: MKMapView) -> Double {
            let span = mapView.region.span
            return log2(360 / max(span.latitudeDelta, span.longitudeDelta))
        }

        private func calculateHeatmapOpacity(zoom: Double, baseOpacity: Double) -> Double {
            // Fade out as user zooms in
            let fadeStart: Double = 10.0
            let fadeEnd: Double = 12.5

            if zoom <= fadeStart { return baseOpacity }
            if zoom >= fadeEnd { return 0 }

            let progress = (zoom - fadeStart) / (fadeEnd - fadeStart)
            let eased = 1 - pow(1 - progress, 3)
            return baseOpacity * (1 - eased)
        }

        private func computeHash(points: [UnifiedWaitTime], boundary: [CLLocationCoordinate2D]) -> Int {
            var hasher = Hasher()
            for point in points.prefix(60) {
                hasher.combine(point.pointLabel)
                hasher.combine(Int((point.lat * 100_000).rounded()))
                hasher.combine(Int((point.lng * 100_000).rounded()))
                hasher.combine(Int(((point.etaMinutes ?? -1) * 10).rounded()))
            }
            hasher.combine(points.count)
            for coord in boundary.prefix(20) {
                hasher.combine(Int((coord.latitude * 100_000).rounded()))
                hasher.combine(Int((coord.longitude * 100_000).rounded()))
            }
            if let first = boundary.first, let last = boundary.last {
                hasher.combine(Int((first.latitude * 100_000).rounded()))
                hasher.combine(Int((first.longitude * 100_000).rounded()))
                hasher.combine(Int((last.latitude * 100_000).rounded()))
                hasher.combine(Int((last.longitude * 100_000).rounded()))
            }
            hasher.combine(boundary.count)
            return hasher.finalize()
        }

        private func computeBoundaryHash(_ boundary: [CLLocationCoordinate2D]) -> Int {
            var hasher = Hasher()
            for coord in boundary {
                hasher.combine(Int((coord.latitude * 100_000).rounded()))
                hasher.combine(Int((coord.longitude * 100_000).rounded()))
            }
            hasher.combine(boundary.count)
            return hasher.finalize()
        }

        private func createMarkerView(for point: UnifiedWaitTime, zoom: Double) -> UIView {
            // Calculate size based on zoom using exponential curve
            // Zoom 7 = very zoomed out (region level), Zoom 14 = very zoomed in (street level)
            let minZoom: Double = 7
            let maxZoom: Double = 14
            let minSize: CGFloat = 2   // Tiny dots when zoomed out
            let maxSize: CGFloat = 36

            let clampedZoom = min(max(zoom, minZoom), maxZoom)
            let progress = (clampedZoom - minZoom) / (maxZoom - minZoom)
            // Use exponential curve so markers stay small until higher zoom levels
            let exponentialProgress = pow(progress, 2.5)
            let size = minSize + (maxSize - minSize) * exponentialProgress

            let container = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))

            // Circle background
            let circle = UIView(frame: container.bounds)
            circle.backgroundColor = UIColor(point.status.color)
            circle.layer.cornerRadius = size / 2

            // Scale shadow based on marker size
            if size >= 12 {
                circle.layer.shadowColor = UIColor(point.status.color).cgColor
                circle.layer.shadowOpacity = 0.5
                circle.layer.shadowOffset = CGSize(width: 0, height: 2)
                circle.layer.shadowRadius = min(4, size * 0.15)
            }
            container.addSubview(circle)

            // Add border only for larger markers
            if size >= 10 {
                circle.layer.borderColor = UIColor.white.withAlphaComponent(0.5).cgColor
                circle.layer.borderWidth = size >= 20 ? 1.5 : 1
            }

            // Add label if large enough
            if size >= 24, let eta = point.etaMinutes {
                let label = UILabel()
                label.text = eta < 1 ? "<1" : String(format: "%.0f", eta)
                label.font = UIFont.systemFont(ofSize: size * 0.35, weight: .bold)
                label.textColor = .white
                label.textAlignment = .center
                label.frame = circle.bounds
                circle.addSubview(label)
            }

            return container
        }

    }
}

// MARK: - Provider Polygon

class ProviderPolygon: MKPolygon {
    var provider: VehicleProvider = .tesla
    var isSelected: Bool = false
}

// MARK: - Wait Time Annotation

class WaitTimeAnnotation: NSObject, MKAnnotation {
    let point: UnifiedWaitTime

    var coordinate: CLLocationCoordinate2D {
        point.coordinate
    }

    var title: String? {
        point.pointLabel
    }

    init(point: UnifiedWaitTime) {
        self.point = point
        super.init()
    }
}

class WaymoCameraAnnotation: NSObject, MKAnnotation {
    let camera: WaymoCamera

    var coordinate: CLLocationCoordinate2D {
        camera.coordinate
    }

    var title: String? {
        camera.name ?? "CCTV Camera"
    }

    init(camera: WaymoCamera) {
        self.camera = camera
        super.init()
    }
}
