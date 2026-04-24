//
//  HeatmapOverlay.swift
//  Robotaxi Tracker
//
//  High-performance heatmap overlay using MKOverlay and pre-rendered bitmap.
//  Similar approach to Apple Weather precipitation radar.
//
//  Key features:
//  - Single pre-rendered bitmap instead of thousands of polygons
//  - GPU-accelerated Core Graphics rendering with Gaussian blur
//  - Smooth opacity transitions
//  - Efficient memory usage with image caching
//

import MapKit
import CoreGraphics
import Accelerate

// MARK: - Heatmap Overlay (MKOverlay)

/// Custom MKOverlay that defines the heatmap coverage area
final class HeatmapOverlay: NSObject, MKOverlay {
    let coordinate: CLLocationCoordinate2D
    let boundingMapRect: MKMapRect

    /// The pre-rendered heatmap image
    var heatmapImage: CGImage?

    /// Opacity for the overlay (0-1)
    var opacity: CGFloat = 0.6

    /// The boundary polygon coordinates
    let boundaryCoordinates: [CLLocationCoordinate2D]

    init(boundaryCoordinates: [CLLocationCoordinate2D]) {
        self.boundaryCoordinates = boundaryCoordinates

        // Calculate bounding rect and center
        var minLat = Double.infinity
        var maxLat = -Double.infinity
        var minLng = Double.infinity
        var maxLng = -Double.infinity

        for coord in boundaryCoordinates {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLng = min(minLng, coord.longitude)
            maxLng = max(maxLng, coord.longitude)
        }

        // Calculate center coordinate
        self.coordinate = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLng + maxLng) / 2
        )

        // Calculate bounding map rect
        let topLeft = MKMapPoint(CLLocationCoordinate2D(latitude: maxLat, longitude: minLng))
        let bottomRight = MKMapPoint(CLLocationCoordinate2D(latitude: minLat, longitude: maxLng))

        self.boundingMapRect = MKMapRect(
            x: min(topLeft.x, bottomRight.x),
            y: min(topLeft.y, bottomRight.y),
            width: abs(bottomRight.x - topLeft.x),
            height: abs(bottomRight.y - topLeft.y)
        )

        super.init()
    }
}

// MARK: - Heatmap Overlay Renderer

/// Custom renderer that draws the pre-rendered heatmap bitmap
final class HeatmapOverlayRenderer: MKOverlayRenderer {

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        guard let heatmapOverlay = overlay as? HeatmapOverlay,
              let image = heatmapOverlay.heatmapImage else {
            return
        }

        // Get the rect to draw in
        let rect = self.rect(for: overlay.boundingMapRect)

        // Save context state
        context.saveGState()
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)

        // Clip to the exact service area boundary so blur falloff never extends outside.
        if let clipPath = boundaryClipPath(for: heatmapOverlay) {
            context.addPath(clipPath)
            context.clip()
        }

        // Set opacity
        context.setAlpha(heatmapOverlay.opacity)
        context.interpolationQuality = .high

        // Flip context for proper image orientation
        context.translateBy(x: rect.origin.x, y: rect.origin.y + rect.height)
        context.scaleBy(x: 1.0, y: -1.0)

        // Draw the image
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))

        // Restore context state
        context.restoreGState()
    }

    private func boundaryClipPath(for overlay: HeatmapOverlay) -> CGPath? {
        guard overlay.boundaryCoordinates.count >= 3 else { return nil }

        let path = CGMutablePath()
        var didMove = false

        for coordinate in overlay.boundaryCoordinates {
            let point = self.point(for: MKMapPoint(coordinate))
            if !didMove {
                path.move(to: point)
                didMove = true
            } else {
                path.addLine(to: point)
            }
        }

        path.closeSubpath()
        return path
    }
}

// MARK: - Heatmap Image Generator

/// Generates smooth heatmap bitmap from data points using Core Graphics
final class HeatmapImageGenerator {

    // MARK: - Configuration

    struct Configuration {
        var imageSize: CGSize = CGSize(width: 512, height: 512)
        var blurRadius: CGFloat = 16
        var pointRadius: CGFloat = 40

        // Colors matching Theme.Colors exactly:
        // available = #10b981 (emerald green)
        // busy = #f59e0b (amber/yellow)
        // highDemand = #ef4444 (red)
        var gradientColors: [(r: CGFloat, g: CGFloat, b: CGFloat)] = [
            (r: 0.063, g: 0.725, b: 0.506), // #10b981 - Available (green)
            (r: 0.961, g: 0.620, b: 0.043), // #f59e0b - Busy (amber)
            (r: 0.937, g: 0.267, b: 0.267)  // #ef4444 - High Demand (red)
        ]
    }

    // MARK: - Data Point

    struct DataPoint {
        let x: CGFloat  // Normalized 0-1
        let y: CGFloat  // Normalized 0-1
        let value: CGFloat  // 0 = best, 1 = available, 2 = busy, 3+ = high demand
        let weight: CGFloat
    }

    // MARK: - Generation

    /// Generate heatmap image from data points using IDW interpolation
    /// Optimized with parallel processing for better performance
    nonisolated static func generateImage(
        points: [DataPoint],
        boundary: [CGPoint],  // Normalized 0-1 coordinates
        config: Configuration
    ) -> CGImage? {
        let size = config.imageSize
        let width = max(1, Int(size.width.rounded()))
        let height = max(1, Int(size.height.rounded()))

        guard !points.isEmpty, boundary.count >= 3 else { return nil }

        // Create boundary mask first
        let pixelBoundary = boundary.map { CGPoint(x: $0.x * CGFloat(width), y: $0.y * CGFloat(height)) }
        let scanlineRanges = computeScanlineRanges(
            polygon: pixelBoundary,
            width: width,
            height: height
        )

        // Pre-allocate buffers
        let bufferSize = width * height
        var valueBuffer = [Float](repeating: 0, count: bufferSize)
        var maskBuffer = [Float](repeating: 0, count: bufferSize)

        let maxDimension = Float(max(width, height))
        let maxInfluenceRadius = maxDimension * 0.5
        let maxInfluenceRadiusSq = maxInfluenceRadius * maxInfluenceRadius
        let exactMatchDistanceSq = 0.0001 * maxDimension * maxDimension

        // Convert points to Float arrays for faster access
        let pointCount = points.count
        let pointX = points.map { Float($0.x * CGFloat(width - 1)) }
        let pointY = points.map { Float($0.y * CGFloat(height - 1)) }
        let pointValue = points.map { Float($0.value) }
        let pointWeight = points.map { Float($0.weight) }

        for y in 0..<height {
            let ranges = scanlineRanges[y]
            guard !ranges.isEmpty else { continue }
            let fy = Float(y) + 0.5

            for range in ranges {
                for x in range {
                    let idx = y * width + x
                    maskBuffer[idx] = 1.0
                    let fx = Float(x) + 0.5

                    // IDW interpolation from all data points
                    var weightedSum: Float = 0
                    var weightSum: Float = 0
                    var foundExact = false

                    for i in 0..<pointCount {
                        let dx = fx - pointX[i]
                        let dy = fy - pointY[i]
                        let distSq = dx * dx + dy * dy

                        // Very close - use point value directly
                        if distSq < exactMatchDistanceSq {
                            weightedSum = pointValue[i] * pointWeight[i]
                            weightSum = pointWeight[i]
                            foundExact = true
                            break
                        }

                        if distSq > maxInfluenceRadiusSq { continue }

                        // IDW (power = 2), computed directly in pixel space.
                        let weight = pointWeight[i] / max(distSq, 0.0001)
                        weightedSum += pointValue[i] * weight
                        weightSum += weight
                    }

                    if foundExact || weightSum > 0.0001 {
                        valueBuffer[idx] = weightedSum / weightSum
                    } else {
                        // Default to middle value (busy/amber) if no nearby points.
                        valueBuffer[idx] = 1.0
                    }
                }
            }
        }

        // Apply mask-normalized blur. This prevents out-of-boundary zeros from
        // bleeding inward and creating a green fringe on the service boundary.
        var weightedValues = [Float](repeating: 0, count: bufferSize)
        for i in 0..<bufferSize {
            weightedValues[i] = valueBuffer[i] * maskBuffer[i]
        }
        let blurredWeightedValues = applyGaussianBlur(
            buffer: weightedValues,
            width: width,
            height: height,
            radius: config.blurRadius
        )
        let blurredWeights = applyGaussianBlur(
            buffer: maskBuffer,
            width: width,
            height: height,
            radius: config.blurRadius
        )

        var normalizedValues = [Float](repeating: 0, count: bufferSize)
        for i in 0..<bufferSize where blurredWeights[i] > 0.0001 {
            normalizedValues[i] = blurredWeightedValues[i] / blurredWeights[i]
        }

        // Blur the mask edges slightly for soft boundary
        let blurredMask = applyGaussianBlur(buffer: maskBuffer, width: width, height: height, radius: 6)

        // Convert to RGBA image
        return createColorImage(
            valueBuffer: normalizedValues,
            maskBuffer: blurredMask,
            width: width,
            height: height,
            colors: config.gradientColors
        )
    }

    // MARK: - Optimized Separable Box Blur

    private nonisolated static func applyGaussianBlur(buffer: [Float], width: Int, height: Int, radius: CGFloat) -> [Float] {
        let kernelRadius = max(1, Int(radius))
        let kernelSize = kernelRadius * 2 + 1
        let divisor = Float(kernelSize)

        // Horizontal pass
        var horizontal = [Float](repeating: 0, count: width * height)

        for y in 0..<height {
            let rowStart = y * width
            var sum: Float = 0

            for dx in -kernelRadius...kernelRadius {
                let sx = max(0, min(width - 1, dx))
                sum += buffer[rowStart + sx]
            }

            horizontal[rowStart] = sum / divisor

            guard width > 1 else { continue }

            for x in 1..<width {
                let addX = min(width - 1, x + kernelRadius)
                let removeX = max(0, x - kernelRadius - 1)
                sum += buffer[rowStart + addX]
                sum -= buffer[rowStart + removeX]
                horizontal[rowStart + x] = sum / divisor
            }
        }

        // Vertical pass
        var result = [Float](repeating: 0, count: width * height)

        for x in 0..<width {
            var sum: Float = 0

            for dy in -kernelRadius...kernelRadius {
                let sy = max(0, min(height - 1, dy))
                sum += horizontal[sy * width + x]
            }

            result[x] = sum / divisor

            guard height > 1 else { continue }

            for y in 1..<height {
                let addY = min(height - 1, y + kernelRadius)
                let removeY = max(0, y - kernelRadius - 1)
                sum += horizontal[addY * width + x]
                sum -= horizontal[removeY * width + x]
                result[y * width + x] = sum / divisor
            }
        }

        return result
    }

    // MARK: - Polygon Scanlines

    private nonisolated static func computeScanlineRanges(
        polygon: [CGPoint],
        width: Int,
        height: Int
    ) -> [[ClosedRange<Int>]] {
        guard polygon.count >= 3 else {
            return Array(repeating: [], count: height)
        }

        var rows = Array(repeating: [ClosedRange<Int>](), count: height)

        for y in 0..<height {
            let scanY = CGFloat(y) + 0.5
            var intersections: [CGFloat] = []
            intersections.reserveCapacity(polygon.count)

            var previous = polygon[polygon.count - 1]
            for current in polygon {
                let crosses = (current.y > scanY) != (previous.y > scanY)
                if crosses {
                    let t = (scanY - current.y) / (previous.y - current.y)
                    let x = current.x + t * (previous.x - current.x)
                    intersections.append(x)
                }
                previous = current
            }

            guard intersections.count >= 2 else { continue }
            intersections.sort()

            var ranges: [ClosedRange<Int>] = []
            var index = 0
            while index + 1 < intersections.count {
                let left = min(intersections[index], intersections[index + 1])
                let right = max(intersections[index], intersections[index + 1])
                let startX = max(0, Int(ceil(left - 0.5)))
                let endX = min(width - 1, Int(floor(right - 0.5)))

                if startX <= endX {
                    ranges.append(startX...endX)
                }
                index += 2
            }

            rows[y] = ranges
        }

        return rows
    }

    // MARK: - Color Image Generation

    private nonisolated static func createColorImage(
        valueBuffer: [Float],
        maskBuffer: [Float],
        width: Int,
        height: Int,
        colors: [(r: CGFloat, g: CGFloat, b: CGFloat)]
    ) -> CGImage? {
        // Create pixel buffer
        var pixels = [UInt8](repeating: 0, count: width * height * 4)

        for i in 0..<valueBuffer.count {
            let value = valueBuffer[i]
            let mask = maskBuffer[i]

            // Skip if outside boundary
            guard mask > 0.01 else {
                pixels[i * 4 + 3] = 0 // Transparent
                continue
            }

            // Map value to color
            let (r, g, b) = interpolateColor(value: CGFloat(value), colors: colors)

            // Lift mid-alpha values so the heatmap reads less transparent while
            // preserving feathered boundaries.
            let alpha = pow(min(1.0, CGFloat(mask)), 0.75)

            pixels[i * 4 + 0] = UInt8(clamping: Int(r * 255))
            pixels[i * 4 + 1] = UInt8(clamping: Int(g * 255))
            pixels[i * 4 + 2] = UInt8(clamping: Int(b * 255))
            pixels[i * 4 + 3] = UInt8(clamping: Int(alpha * 255))
        }

        // Create CGImage
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return nil
        }

        return cgImage
    }

    private nonisolated static func interpolateColor(
        value: CGFloat,
        colors: [(r: CGFloat, g: CGFloat, b: CGFloat)]
    ) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        guard colors.count >= 2 else {
            return colors.first ?? (0, 0, 0)
        }

        // Map value ranges (matching UnifiedWaitTime.status thresholds):
        // 0-1: available → green (colors[0])
        // 1-2: busy → amber (colors[1])
        // 2: highDemand → red (colors[2])
        //
        // We interpolate between adjacent colors based on value

        let clampedValue = max(0, min(value, 2))

        let (color1, color2, t): ((r: CGFloat, g: CGFloat, b: CGFloat), (r: CGFloat, g: CGFloat, b: CGFloat), CGFloat)

        if clampedValue < 1 {
            // Green to Amber
            color1 = colors[0]
            color2 = colors.count > 1 ? colors[1] : colors[0]
            t = clampedValue
        } else {
            // Amber to Red
            color1 = colors.count > 1 ? colors[1] : colors[0]
            color2 = colors.count > 2 ? colors[2] : color1
            t = clampedValue - 1
        }

        // Smooth interpolation with ease
        let smoothT = t * t * (3 - 2 * t) // Smoothstep

        return (
            r: color1.r + (color2.r - color1.r) * smoothT,
            g: color1.g + (color2.g - color1.g) * smoothT,
            b: color1.b + (color2.b - color1.b) * smoothT
        )
    }
}

// MARK: - Heatmap Data Converter

extension HeatmapImageGenerator {

    /// Convert wait time points to normalized data points for image generation
    nonisolated static func convertPoints(
        _ points: [UnifiedWaitTime],
        boundary: [CLLocationCoordinate2D]
    ) -> (dataPoints: [DataPoint], normalizedBoundary: [CGPoint]) {
        guard !boundary.isEmpty else { return ([], []) }

        // Calculate bounds
        var minLat = Double.infinity
        var maxLat = -Double.infinity
        var minLng = Double.infinity
        var maxLng = -Double.infinity

        for coord in boundary {
            minLat = min(minLat, coord.latitude)
            maxLat = max(maxLat, coord.latitude)
            minLng = min(minLng, coord.longitude)
            maxLng = max(maxLng, coord.longitude)
        }

        let latRange = maxLat - minLat
        let lngRange = maxLng - minLng

        guard latRange > 0 && lngRange > 0 else { return ([], []) }

        // Normalize boundary
        let normalizedBoundary = boundary.map { coord in
            CGPoint(
                x: (coord.longitude - minLng) / lngRange,
                y: 1.0 - (coord.latitude - minLat) / latRange // Flip Y for image coords
            )
        }

        // Normalize points
        let dataPoints: [DataPoint] = points.compactMap { point in
            let x = (point.lng - minLng) / lngRange
            let y = 1.0 - (point.lat - minLat) / latRange // Flip Y

            guard x >= 0 && x <= 1 && y >= 0 && y <= 1 else { return nil }

            // Convert ETA to value (0-2 range) matching UnifiedWaitTime.status thresholds:
            // ETA < 10 min → available (green) → value 0-1
            // ETA 10-30 min → busy (amber) → value 1-2
            // ETA >= 30 min or unavailable → highDemand (red) → value 2
            let value: CGFloat
            if let eta = point.etaMinutes {
                if eta < 10 {
                    value = CGFloat(eta / 10) // 0-1 for available
                } else if eta < 30 {
                    value = 1 + CGFloat((eta - 10) / 20) // 1-2 for busy
                } else {
                    value = 2.0 // high demand
                }
            } else {
                value = 2.0 // Unavailable = high demand
            }

            return DataPoint(x: x, y: y, value: value, weight: 1.0)
        }

        return (dataPoints, normalizedBoundary)
    }
}
