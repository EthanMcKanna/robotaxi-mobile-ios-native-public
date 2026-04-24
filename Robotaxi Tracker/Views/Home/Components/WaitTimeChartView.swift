//
//  ServiceAvailabilityChartView.swift
//  Robotaxi Tracker
//

import SwiftUI
import Charts

struct ServiceAvailabilityChartView: View {
    let data: [WaitTimeHistoryPoint]
    let selectedPeriod: WaitTimePeriod
    let onPeriodChange: (WaitTimePeriod) -> Void
    let isLoading: Bool

    // MARK: - State for cached chart data
    @State private var cachedChartData: [ChartDataPoint] = []
    @State private var lastDataHash: Int = 0
    @State private var isProcessingData = false
    @State private var hasAttemptedLoad = false // Track if we've tried loading data

    // MARK: - State for interactive selection
    @State private var selectedPoint: ChartDataPoint?
    @State private var lastSelectedPointId: Date?

    // MARK: - Animation namespace
    @Namespace private var periodAnimation

    // Maximum points to display for smooth performance
    private var maxDisplayPoints: Int {
        switch selectedPeriod {
        case .oneHour: return 100
        case .twelveHours: return 150
        case .twentyFourHours: return 200
        }
    }

    // MARK: - Computed Properties

    private var chartData: [ChartDataPoint] {
        cachedChartData
    }

    private var maxWaitTime: Double {
        let etas = chartData.compactMap { $0.avgEtaMinutes }
        guard !etas.isEmpty else { return 15 }
        return max(15, etas.max() ?? 15)
    }

    private var availabilityRate: Int {
        guard !chartData.isEmpty else { return 0 }
        let totalAvailability = chartData.reduce(0) { $0 + $1.availabilityPercentage }
        return Int((totalAvailability / Double(chartData.count)).rounded())
    }

    private var unavailabilityRate: Int {
        max(0, 100 - availabilityRate)
    }

    private var avgWaitTime: Double? {
        let etas = chartData.compactMap { $0.avgEtaMinutes }
        guard !etas.isEmpty else { return nil }
        return etas.reduce(0, +) / Double(etas.count)
    }

    private var latestPoint: ChartDataPoint? {
        chartData.last
    }

    // MARK: - Data Processing

    private func processChartData(_ rawData: [WaitTimeHistoryPoint]) async -> [ChartDataPoint] {
        // Process on background thread to avoid blocking UI
        let maxPoints = maxDisplayPoints
        return await Task.detached(priority: .userInitiated) {
            ServiceAvailabilityChartDataProcessor.transform(rawData, maxPoints: maxPoints)
        }.value
    }

    private enum ServiceAvailabilityChartDataProcessor {
    static func transform(_ rawData: [WaitTimeHistoryPoint], maxPoints: Int) -> [ChartDataPoint] {
        guard !rawData.isEmpty else { return [] }

        // Parse dates and create initial points - reuse calendar
        let calendar = Calendar.current
        var parsedPoints: [(date: Date, point: WaitTimeHistoryPoint)] = []
        parsedPoints.reserveCapacity(rawData.count)

        for point in rawData {
            if let date = WaitTimeDateParser.parse(point.timestamp) {
                parsedPoints.append((date, point))
            }
        }

        guard !parsedPoints.isEmpty else { return [] }

        // Sort by date
        parsedPoints.sort { $0.date < $1.date }

        // Downsample if needed - use LTTB-like algorithm for visual fidelity
        let sampledPoints: [(date: Date, point: WaitTimeHistoryPoint)]
        if parsedPoints.count > maxPoints {
            sampledPoints = downsample(parsedPoints, to: maxPoints)
        } else {
            sampledPoints = parsedPoints
        }

        // Transform to chart data points - deduplicate by minute
        var seen = Set<Int64>()
        var result: [ChartDataPoint] = []
        result.reserveCapacity(sampledPoints.count)

        for (date, point) in sampledPoints {
            // Round to nearest minute
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            guard let roundedDate = calendar.date(from: components) else { continue }

            let key = Int64(roundedDate.timeIntervalSince1970)
            guard !seen.contains(key) else { continue }
            seen.insert(key)

            let total = point.totalPoints
            let available = point.availableCount
            let percentage = total > 0 ? Double(available) / Double(total) * 100 : 0

            result.append(ChartDataPoint(
                date: roundedDate,
                availabilityPercentage: percentage,
                avgEtaMinutes: point.avgEtaMinutes,
                availableCount: available,
                totalCount: total
            ))
        }

        return result
    }

    /// Largest-Triangle-Three-Buckets (LTTB) inspired downsampling
    /// Preserves visual characteristics of the data while reducing points
    private static func downsample(_ data: [(date: Date, point: WaitTimeHistoryPoint)], to targetCount: Int) -> [(date: Date, point: WaitTimeHistoryPoint)] {
        guard data.count > targetCount, targetCount >= 3 else { return data }

        var sampled: [(date: Date, point: WaitTimeHistoryPoint)] = []
        sampled.reserveCapacity(targetCount)

        // Always keep first point
        sampled.append(data[0])

        let bucketSize = Double(data.count - 2) / Double(targetCount - 2)

        var prevIndex = 0

        for i in 0..<(targetCount - 2) {
            let bucketStart = Int(Double(i) * bucketSize) + 1
            let bucketEnd = min(Int(Double(i + 1) * bucketSize) + 1, data.count - 1)

            guard bucketStart < bucketEnd else { continue }

            // Find point with maximum area (LTTB criterion)
            var maxArea: Double = -1
            var maxIndex = bucketStart

            let prevPoint = data[prevIndex]
            let prevX = prevPoint.date.timeIntervalSince1970
            let prevY = prevPoint.point.availabilityPercentage

            // Calculate average of next bucket for comparison
            let nextBucketStart = bucketEnd
            let nextBucketEnd = min(Int(Double(i + 2) * bucketSize) + 1, data.count)
            var avgX: Double = 0
            var avgY: Double = 0
            let nextBucketCount = nextBucketEnd - nextBucketStart

            if nextBucketCount > 0 {
                for j in nextBucketStart..<nextBucketEnd {
                    avgX += data[j].date.timeIntervalSince1970
                    avgY += data[j].point.availabilityPercentage
                }
                avgX /= Double(nextBucketCount)
                avgY /= Double(nextBucketCount)
            } else {
                avgX = data[data.count - 1].date.timeIntervalSince1970
                avgY = data[data.count - 1].point.availabilityPercentage
            }

            for j in bucketStart..<bucketEnd {
                let x = data[j].date.timeIntervalSince1970
                let y = data[j].point.availabilityPercentage

                // Calculate triangle area
                let area = abs((prevX - avgX) * (y - prevY) - (prevX - x) * (avgY - prevY))

                if area > maxArea {
                    maxArea = area
                    maxIndex = j
                }
            }

            sampled.append(data[maxIndex])
            prevIndex = maxIndex
        }

        // Always keep last point
        sampled.append(data[data.count - 1])

        return sampled
    }
}

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            // Header
            headerSection

            // Stats Row
            statsSection

            // Legend
            legendSection

            // Chart
            if chartData.isEmpty {
                // Show skeleton if loading, processing, or haven't attempted load yet
                if isLoading || isProcessingData || !hasAttemptedLoad {
                    chartLoadingSkeleton
                } else {
                    // Only show empty state after we've tried and got no data
                    emptyState
                }
            } else {
                chartSection
            }

            // Footer
            footerSection
        }
        .padding(Theme.Spacing.lg)
        .liquidGlass()
        .task(id: dataIdentifier) {
            await updateChartData()
        }
    }

    /// Unique identifier for current data to trigger task re-execution
    private var dataIdentifier: Int {
        var hasher = Hasher()
        hasher.combine(selectedPeriod)
        hasher.combine(data.count)
        for point in data {
            hasher.combine(point.timestamp)
            hasher.combine(point.availableCount)
            hasher.combine(point.unavailableCount)
            hasher.combine(point.totalPoints)
            hasher.combine(point.avgEtaMinutes ?? -1)
        }
        return hasher.finalize()
    }

    private func updateChartData() async {
        let currentHash = dataIdentifier
        guard currentHash != lastDataHash else {
            // Even if hash matches, mark that we've attempted
            if !hasAttemptedLoad {
                hasAttemptedLoad = true
            }
            return
        }

        isProcessingData = true
        let processed = await processChartData(data)

        // Verify data hasn't changed while processing
        if dataIdentifier == currentHash {
            cachedChartData = processed
            lastDataHash = currentHash
        }
        isProcessingData = false
        hasAttemptedLoad = true
    }

    // MARK: - Header Section

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(alignment: .center) {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.available)
                        .frame(width: 24, height: 24)
                        .background(Theme.Colors.available.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Text("Service Availability")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.textPrimary)
                }

                Spacer()

                if let latest = latestPoint {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(colorForAvailability(latest.availabilityPercentage))
                            .frame(width: 5, height: 5)
                        Text("\(latest.availableCount)/\(latest.totalCount)")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    }
                }
            }

            // Period Selector
            HStack(spacing: 0) {
                ForEach(WaitTimePeriod.allCases) { period in
                    Button {
                        Haptics.impact(.light)
                        onPeriodChange(period)
                    } label: {
                        Text(period.displayName)
                            .font(.system(size: 12, weight: period == selectedPeriod ? .bold : .medium))
                            .padding(.horizontal, Theme.Spacing.md)
                            .padding(.vertical, 7)
                            .background {
                                if period == selectedPeriod {
                                    Capsule()
                                        .fill(Color.white.opacity(0.12))
                                        .overlay {
                                            Capsule()
                                                .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                                        }
                                        .matchedGeometryEffect(id: "periodSelector", in: periodAnimation)
                                }
                            }
                            .foregroundStyle(
                                period == selectedPeriod
                                    ? Theme.Colors.textPrimary
                                    : Theme.Colors.textMuted
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.white.opacity(0.04))
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedPeriod)
        }
    }

    // MARK: - Stats Section

    private var statsSection: some View {
        HStack(spacing: Theme.Spacing.sm) {
            // Availability
            VStack(alignment: .leading, spacing: 4) {
                Text("AVAILABLE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .tracking(0.5)

                if isLoading && chartData.isEmpty {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 50, height: 24)
                        .skeleton()
                } else {
                    Text("\(availabilityRate)%")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.available)
                        .shadow(color: Theme.Colors.available.opacity(0.3), radius: 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, Theme.Spacing.md)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.03))
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.Colors.available.opacity(0.08), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Theme.Colors.available.opacity(0.1), lineWidth: 1)
                    }
            }

            // Unavailable
            VStack(alignment: .leading, spacing: 4) {
                Text("DOWN")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .tracking(0.5)

                if isLoading && chartData.isEmpty {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 50, height: 24)
                        .skeleton()
                } else {
                    Text("\(unavailabilityRate)%")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.highDemand)
                        .shadow(color: Theme.Colors.highDemand.opacity(0.3), radius: 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, Theme.Spacing.md)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.03))
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.Colors.highDemand.opacity(0.06), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Theme.Colors.highDemand.opacity(0.08), lineWidth: 1)
                    }
            }

            // Avg Wait Time
            VStack(alignment: .leading, spacing: 4) {
                Text("AVG WAIT")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
                    .tracking(0.5)

                if isLoading && chartData.isEmpty {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Theme.Colors.mutedBackground)
                        .frame(width: 50, height: 24)
                        .skeleton()
                } else if let avgWait = avgWaitTime {
                    Text(avgWait < 1 ? "<1m" : String(format: "%.0fm", avgWait))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: "22d3ee"))
                        .shadow(color: Color(hex: "22d3ee").opacity(0.3), radius: 8)
                } else {
                    Text("N/A")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
            .padding(.horizontal, Theme.Spacing.md)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.03))
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "22d3ee").opacity(0.06), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color(hex: "22d3ee").opacity(0.08), lineWidth: 1)
                    }
            }
        }
    }

    // MARK: - Legend Section

    private var legendSection: some View {
        HStack(spacing: 6) {
            // Availability legend items
            ForEach([
                ("High", Theme.Colors.available, "40%+"),
                ("Low", Theme.Colors.busy, "1-39%"),
                ("None", Theme.Colors.highDemand, "0%")
            ], id: \.0) { label, color, range in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(width: 10, height: 3)
                    Text(range)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(color.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }

            Spacer()

            // Wait time legend
            HStack(spacing: 4) {
                // Dashed line indicator
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color(hex: "22d3ee"))
                            .frame(width: 4, height: 2)
                    }
                }
                Text("ETA")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color(hex: "22d3ee").opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }

    // MARK: - Chart Section

    // Scale wait time to 0-100 range for overlay on availability chart
    private func scaledWaitTime(_ eta: Double) -> Double {
        // Scale wait time: 0 min = 0, maxWaitTime min = 100
        return min(100, (eta / maxWaitTime) * 100)
    }

    /// Build line segments between consecutive points, coloring each segment
    /// by the average availability of its two endpoints
    private var availabilitySegments: [AvailabilitySegment] {
        guard chartData.count >= 2 else { return [] }
        var segments: [AvailabilitySegment] = []
        segments.reserveCapacity(chartData.count - 1)

        for i in 0..<(chartData.count - 1) {
            let current = chartData[i]
            let next = chartData[i + 1]
            // Use the average availability of the two endpoints to determine band
            let avgAvailability = (current.availabilityPercentage + next.availabilityPercentage) / 2
            let band: String
            if avgAvailability >= 40 { band = "high" }
            else if avgAvailability >= 1 { band = "medium" }
            else { band = "low" }

            segments.append(AvailabilitySegment(
                startDate: current.date,
                endDate: next.date,
                startValue: current.availabilityPercentage,
                endValue: next.availabilityPercentage,
                band: band
            ))
        }
        return segments
    }

    private func colorForBand(_ band: String) -> Color {
        switch band {
        case "high": return Theme.Colors.available
        case "medium": return Theme.Colors.busy
        default: return Theme.Colors.highDemand
        }
    }

    private var chartSection: some View {
        Chart {
            // Availability area fill (single gradient under the entire line)
            ForEach(chartData) { point in
                AreaMark(
                    x: .value("Time", point.date),
                    y: .value("Value", point.availabilityPercentage),
                    series: .value("Type", "availability")
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Theme.Colors.available.opacity(0.2),
                            Theme.Colors.available.opacity(0.02)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)
            }

            // Per-segment colored availability lines
            // Each segment between two consecutive points gets its own color
            ForEach(availabilitySegments) { segment in
                LineMark(
                    x: .value("Time", segment.startDate),
                    y: .value("Value", segment.startValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(colorForBand(segment.band))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Time", segment.endDate),
                    y: .value("Value", segment.endValue),
                    series: .value("Segment", segment.id.uuidString)
                )
                .foregroundStyle(colorForBand(segment.band))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .interpolationMethod(.monotone)
            }

            // Wait time line - scaled to fit 0-100 range
            ForEach(chartData) { point in
                if let eta = point.avgEtaMinutes, eta > 0 {
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("Value", scaledWaitTime(eta)),
                        series: .value("Type", "waitTime")
                    )
                    .foregroundStyle(Color(hex: "22d3ee").opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 3]))
                    .interpolationMethod(.monotone)
                }
            }

            // Selection indicator - vertical rule line
            if let selected = selectedPoint {
                RuleMark(x: .value("Selected", selected.date))
                    .foregroundStyle(Theme.Colors.textPrimary.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))

                // Availability point indicator
                PointMark(
                    x: .value("Time", selected.date),
                    y: .value("Value", selected.availabilityPercentage)
                )
                .foregroundStyle(colorForAvailability(selected.availabilityPercentage))
                .symbolSize(60)
                .symbol {
                    Circle()
                        .fill(colorForAvailability(selected.availabilityPercentage))
                        .frame(width: 8, height: 8)
                        .overlay {
                            Circle()
                                .strokeBorder(.white.opacity(0.5), lineWidth: 1.5)
                        }
                        .shadow(color: colorForAvailability(selected.availabilityPercentage).opacity(0.5), radius: 4)
                }

                // Wait time point indicator
                if let eta = selected.avgEtaMinutes, eta > 0 {
                    PointMark(
                        x: .value("Time", selected.date),
                        y: .value("Value", scaledWaitTime(eta))
                    )
                    .foregroundStyle(Color(hex: "22d3ee"))
                    .symbolSize(60)
                    .symbol {
                        Circle()
                            .fill(Color(hex: "22d3ee"))
                            .frame(width: 8, height: 8)
                            .overlay {
                                Circle()
                                    .strokeBorder(.white.opacity(0.5), lineWidth: 1.5)
                            }
                            .shadow(color: Color(hex: "22d3ee").opacity(0.5), radius: 4)
                    }
                }
            }
        }
        .chartYScale(domain: 0...105) // Extended slightly above 100 to prevent line clipping at peak values
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Colors.glassBorder)
                AxisValueLabel {
                    if let intValue = value.as(Int.self) {
                        Text("\(intValue)%")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
            }

            // Right axis for wait time
            AxisMarks(position: .trailing, values: [0, 50, 100]) { value in
                AxisValueLabel {
                    if let intValue = value.as(Int.self) {
                        let minutes = Int((Double(intValue) / 100.0) * maxWaitTime)
                        Text("\(minutes)m")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(Color(hex: "22d3ee").opacity(0.8))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Colors.glassBorder)
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(formatTime(date))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { plotArea in
            plotArea
                .background(Color.white.opacity(0.02))
                .cornerRadius(10)
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 20)
                            .onChanged { value in
                                // Only handle primarily horizontal drags (scrubbing)
                                // Allow vertical scrolling to pass through
                                let horizontalDistance = abs(value.translation.width)
                                let verticalDistance = abs(value.translation.height)

                                if horizontalDistance > verticalDistance {
                                    handleChartInteraction(at: value.location, proxy: proxy, geometry: geometry)
                                }
                            }
                            .onEnded { _ in
                                // Clear selection after a short delay when user lifts finger
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    withAnimation(.easeOut(duration: 0.2)) {
                                        selectedPoint = nil
                                        lastSelectedPointId = nil
                                    }
                                }
                            }
                    )
                    .onTapGesture { location in
                        // Handle single tap to show tooltip
                        handleChartInteraction(at: location, proxy: proxy, geometry: geometry)

                        // Clear after delay
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            withAnimation(.easeOut(duration: 0.2)) {
                                selectedPoint = nil
                                lastSelectedPointId = nil
                            }
                        }
                    }
            }
        }
        .frame(height: 180)
        .overlay(alignment: .bottom) {
            // Tooltip for selected point - positioned at bottom of chart area
            if let selected = selectedPoint {
                selectedPointTooltip(for: selected)
                    .padding(.bottom, 4) // Small padding from the x-axis
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .overlay {
            if isLoading || isProcessingData {
                ChartShimmerOverlay()
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))
            }
        }
        .opacity((isLoading || isProcessingData) ? 0.7 : 1.0)
        .animation(.easeInOut(duration: 0.2), value: isLoading || isProcessingData)
    }

    // MARK: - Chart Interaction

    private func handleChartInteraction(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard !chartData.isEmpty else { return }

        let plotFrame = geometry[proxy.plotFrame!]
        let xPosition = location.x - plotFrame.origin.x

        guard xPosition >= 0, xPosition <= plotFrame.width else {
            return
        }

        // Find the date at the touch position
        guard let touchDate: Date = proxy.value(atX: xPosition) else { return }

        // Find the nearest data point
        let nearestPoint = findNearestPoint(to: touchDate)

        guard let point = nearestPoint else { return }

        // Only trigger haptic if we selected a different point
        if lastSelectedPointId != point.date {
            Haptics.impact(.light)

            lastSelectedPointId = point.date

            withAnimation(.easeOut(duration: 0.1)) {
                selectedPoint = point
            }
        }
    }

    private func findNearestPoint(to date: Date) -> ChartDataPoint? {
        guard !chartData.isEmpty else { return nil }

        var nearestPoint = chartData[0]
        var smallestDifference = abs(date.timeIntervalSince(nearestPoint.date))

        for point in chartData {
            let difference = abs(date.timeIntervalSince(point.date))
            if difference < smallestDifference {
                smallestDifference = difference
                nearestPoint = point
            }
        }

        return nearestPoint
    }

    private func selectedPointTooltip(for point: ChartDataPoint) -> some View {
        VStack(spacing: 6) {
            // Time header
            Text(formatTooltipTime(point.date))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))

            // Main stats row
            HStack(spacing: 14) {
                // Availability stat
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(colorForAvailability(point.availabilityPercentage))
                            .frame(width: 6, height: 6)
                            .shadow(color: colorForAvailability(point.availabilityPercentage).opacity(0.5), radius: 3)
                        Text("\(Int(point.availabilityPercentage.rounded()))%")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Text("Available")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }

                // Divider
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.15), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 1, height: 26)

                // Wait time stat
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: "22d3ee"))
                            .frame(width: 6, height: 6)
                            .shadow(color: Color(hex: "22d3ee").opacity(0.5), radius: 3)
                        if let eta = point.avgEtaMinutes {
                            Text(eta < 1 ? "<1m" : String(format: "%.0fm", eta))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        } else {
                            Text("--")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                    }
                    Text("Wait Time")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(.ultraThinMaterial)
                .opacity(0.8)
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white.opacity(0.04))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.15), .white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
    }

    private func formatTooltipTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a, MMM d"
        return formatter.string(from: date)
    }

    // MARK: - Footer Section

    private var footerSection: some View {
        HStack(spacing: 4) {
            Image(systemName: "circle.fill")
                .font(.system(size: 4))
                .foregroundStyle(Theme.Colors.textMuted.opacity(0.5))
            Text("\(chartData.count) data points · \(selectedPeriod.displayName) window")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Empty & Loading States

    private var emptyState: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 32))
                .foregroundStyle(Theme.Colors.textMuted)

            Text("No availability data")
                .font(Theme.Typography.subheadline)
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .frame(height: 180)
        .frame(maxWidth: .infinity)
    }

    private var chartLoadingSkeleton: some View {
        VStack(spacing: 0) {
            // Simulated chart area with animated placeholder
            ZStack {
                // Background
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                    .fill(Theme.Colors.mutedBackground.opacity(0.3))

                // Animated wave placeholder
                ChartLoadingWave()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.medium))

                // Loading indicator overlay
                VStack(spacing: 8) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Theme.Colors.textMuted))
                        .scaleEffect(0.8)

                    Text("Loading chart data...")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
            }
            .frame(height: 180)
        }
    }

    // MARK: - Helper Functions

    private func colorForAvailability(_ percentage: Double) -> Color {
        if percentage >= 40 { return Theme.Colors.available }
        if percentage >= 1 { return Theme.Colors.busy }
        return Theme.Colors.highDemand
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mma"
        return formatter.string(from: date).lowercased()
    }
}

// MARK: - Chart Loading Animation
private struct ChartLoadingWave: View {
    @State private var phase: CGFloat = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30)) { timeline in
            Canvas { context, size in
                let width = size.width
                let height = size.height
                let midY = height * 0.5

                // Draw animated wave path
                var path = Path()
                path.move(to: CGPoint(x: 0, y: height))

                let currentPhase = timeline.date.timeIntervalSinceReferenceDate * 2

                for x in stride(from: 0, through: width, by: 2) {
                    let relativeX = x / width
                    let sine = sin(relativeX * Double.pi * 3 + currentPhase)
                    let y = midY + sine * (height * 0.15) - (height * 0.1)
                    path.addLine(to: CGPoint(x: x, y: y))
                }

                path.addLine(to: CGPoint(x: width, y: height))
                path.closeSubpath()

                // Gradient fill
                let gradient = Gradient(colors: [
                    Theme.Colors.available.opacity(0.15),
                    Theme.Colors.available.opacity(0.03)
                ])

                context.fill(
                    path,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: height)
                    )
                )

                // Draw wave line
                var linePath = Path()
                linePath.move(to: CGPoint(x: 0, y: midY + sin(currentPhase) * (height * 0.15) - (height * 0.1)))

                for x in stride(from: 0, through: width, by: 2) {
                    let relativeX = x / width
                    let sine = sin(relativeX * Double.pi * 3 + currentPhase)
                    let y = midY + sine * (height * 0.15) - (height * 0.1)
                    linePath.addLine(to: CGPoint(x: x, y: y))
                }

                context.stroke(
                    linePath,
                    with: .color(Theme.Colors.available.opacity(0.3)),
                    lineWidth: 2
                )
            }
        }
    }
}

// MARK: - Chart Shimmer Overlay
private struct ChartShimmerOverlay: View {
    @State private var shimmerOffset: CGFloat = -1

    var body: some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .white.opacity(0.12), location: 0.3),
                            .init(color: .white.opacity(0.2), location: 0.5),
                            .init(color: .white.opacity(0.12), location: 0.7),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: geometry.size.width * 0.6)
                .offset(x: shimmerOffset * geometry.size.width)
                .onAppear {
                    withAnimation(
                        .linear(duration: 1.2)
                        .repeatForever(autoreverses: false)
                    ) {
                        shimmerOffset = 1.4
                    }
                }
        }
        .clipped()
    }
}

// MARK: - Chart Data Point
private struct ChartDataPoint: Identifiable {
    var id: Date { date }
    let date: Date
    let availabilityPercentage: Double
    let avgEtaMinutes: Double?
    let availableCount: Int
    let totalCount: Int

    var availabilityBand: String {
        if availabilityPercentage >= 40 { return "high" }
        if availabilityPercentage >= 1 { return "medium" }
        return "low"
    }
}

// MARK: - Availability Segment (for per-segment line coloring)
private struct AvailabilitySegment: Identifiable {
    let id = UUID()
    let startDate: Date
    let endDate: Date
    let startValue: Double
    let endValue: Double
    let band: String // "high", "medium", "low"
}

// MARK: - Preview
#Preview {
    ScrollView {
        ServiceAvailabilityChartView(
            data: [],
            selectedPeriod: .oneHour,
            onPeriodChange: { _ in },
            isLoading: false
        )
        .padding()
    }
    .background(Color.black)
}
