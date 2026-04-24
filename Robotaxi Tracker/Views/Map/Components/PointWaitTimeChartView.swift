//
//  PointWaitTimeChartView.swift
//  Robotaxi Tracker
//

import SwiftUI
import Charts

struct PointWaitTimeChartView: View {
    let data: [PointWaitTimeHistoryPoint]
    let isLoading: Bool

    // MARK: - Cached Data State
    @State private var cachedChartData: [ChartPoint] = []
    @State private var lastDataHash: Int = 0
    @State private var isProcessingData = true

    // MARK: - Interactive Selection
    @State private var selectedPoint: ChartPoint?
    @State private var lastSelectedPointId: Date?
    @State private var clearSelectionTask: Task<Void, Never>?

    // Maximum points displayed for smooth chart interaction
    private let maxDisplayPoints = 220

    // Transform data for charting
    private var chartData: [ChartPoint] {
        cachedChartData
    }

    // Calculate y-axis domain
    private var yAxisMax: Double {
        let maxEta = chartData.compactMap { $0.etaMinutes }.max() ?? 30
        return max(30, ceil(maxEta / 10) * 10)
    }

    private var dataIdentifier: Int {
        var hasher = Hasher()
        hasher.combine(data.count)
        for point in data {
            hasher.combine(point.timestamp)
            hasher.combine(point.etaMinutes ?? -1)
            hasher.combine(point.source ?? "")
        }
        return hasher.finalize()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            // Header
            headerSection

            // Legend
            legendSection

            // Chart
            if (isLoading || isProcessingData) && chartData.isEmpty {
                chartLoadingSkeleton
            } else if chartData.isEmpty {
                emptyState
            } else {
                chartView
            }

            // Footer
            footerSection
        }
        .padding(Theme.Spacing.lg)
        .background(Theme.Colors.glass)
        .clipShape(RoundedRectangle(cornerRadius: Theme.CornerRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.xl)
                .strokeBorder(Theme.Colors.glassBorder, lineWidth: 1)
        }
        .task(id: dataIdentifier) {
            await updateChartData()
        }
        .onDisappear {
            clearSelectionTask?.cancel()
        }
    }

    // MARK: - Header Section

    private var headerSection: some View {
        HStack {
            HStack(spacing: Theme.Spacing.sm) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.Colors.goldPrimary)

                Text("Wait Time History")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
            }

            Spacer()

            Text("24H")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.Colors.textMuted)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.Colors.mutedBackground)
                .clipShape(Capsule())
        }
    }

    // MARK: - Legend Section

    private var legendSection: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Available
            HStack(spacing: 4) {
                Circle()
                    .fill(Theme.Colors.available)
                    .frame(width: 8, height: 8)
                Text("< 10m")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            // Busy
            HStack(spacing: 4) {
                Circle()
                    .fill(Theme.Colors.busy)
                    .frame(width: 8, height: 8)
                Text("10-20m")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            // High Demand
            HStack(spacing: 4) {
                Circle()
                    .fill(Theme.Colors.highDemand)
                    .frame(width: 8, height: 8)
                Text("> 20m")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer()
        }
    }

    // MARK: - Chart View

    private var chartView: some View {
        Chart {
            ForEach(chartData) { point in
                let plottedEta = chartYValue(for: point)

                // Area fill with gradient
                AreaMark(
                    x: .value("Time", point.date),
                    y: .value("ETA", plottedEta)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Theme.Colors.goldPrimary.opacity(0.3),
                            Theme.Colors.goldPrimary.opacity(0.05)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)

                // Line on top with color based on ETA / availability
                LineMark(
                    x: .value("Time", point.date),
                    y: .value("ETA", plottedEta)
                )
                .foregroundStyle(point.isAvailable ? colorForEta(plottedEta) : Theme.Colors.highDemand)
                .lineStyle(StrokeStyle(lineWidth: 2))
                .interpolationMethod(.monotone)
            }

            // Reference line at 10 min
            RuleMark(y: .value("Available", 10))
                .foregroundStyle(Theme.Colors.available.opacity(0.3))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

            // Selection indicator
            if let selected = selectedPoint {
                RuleMark(x: .value("Selected", selected.date))
                    .foregroundStyle(Theme.Colors.textPrimary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 2]))

                PointMark(
                    x: .value("Time", selected.date),
                    y: .value("ETA", chartYValue(for: selected))
                )
                .foregroundStyle(selected.isAvailable ? colorForEta(chartYValue(for: selected)) : Theme.Colors.highDemand)
                .symbolSize(80)
            }
        }
        .chartYScale(domain: 0...yAxisMax)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.Colors.glassBorder)
                AxisValueLabel {
                    if let intValue = value.as(Int.self) {
                        Text("\(intValue)m")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textMuted)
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
                .background(Theme.Colors.mutedBackground.opacity(0.3))
                .cornerRadius(Theme.CornerRadius.medium)
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 10)
                            .onChanged { value in
                                let horizontalDistance = abs(value.translation.width)
                                let verticalDistance = abs(value.translation.height)

                                if horizontalDistance > verticalDistance {
                                    handleChartInteraction(at: value.location, proxy: proxy, geometry: geometry)
                                }
                            }
                            .onEnded { _ in
                                clearSelectionAfterDelay(1.5)
                            }
                    )
                    .onTapGesture { location in
                        handleChartInteraction(at: location, proxy: proxy, geometry: geometry)
                        clearSelectionAfterDelay(2.0)
                    }
            }
        }
        .frame(height: 180)
        .overlay(alignment: .bottom) {
            if let selected = selectedPoint {
                selectedPointTooltip(for: selected)
                    .padding(.bottom, 4)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .overlay(alignment: .topTrailing) {
            if isLoading || isProcessingData {
                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.6)
                        .tint(Theme.Colors.textMuted)
                    Text("Updating...")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.Colors.glass)
                .clipShape(Capsule())
                .padding(8)
            }
        }
    }

    // MARK: - Footer Section

    private var footerSection: some View {
        HStack {
            if !chartData.isEmpty {
                Text("\(chartData.count) data points")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.Colors.textMuted)
            }

            Spacer()

            if let minDate = chartData.first?.date,
               let maxDate = chartData.last?.date {
                Text("\(formatTime(minDate)) - \(formatTime(maxDate))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.Colors.textMuted)
            }
        }
    }

    // MARK: - Loading & Empty States

    private var chartLoadingSkeleton: some View {
        VStack(spacing: Theme.Spacing.md) {
            RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                .fill(Theme.Colors.mutedBackground)
                .frame(height: 160)
                .overlay {
                    VStack(spacing: Theme.Spacing.sm) {
                        ProgressView()
                            .tint(Theme.Colors.textMuted)
                        Text("Loading history...")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 28))
                .foregroundStyle(Theme.Colors.textMuted.opacity(0.5))

            Text("No history data available")
                .font(.system(size: 12))
                .foregroundStyle(Theme.Colors.textMuted)
        }
        .frame(height: 160)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Helpers

    private static let axisTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mma"
        return formatter
    }()

    private static let tooltipTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, h:mma"
        return formatter
    }()

    // MARK: - Data Processing

    private func updateChartData() async {
        let currentHash = dataIdentifier
        guard currentHash != lastDataHash else {
            isProcessingData = false
            return
        }

        isProcessingData = true
        let maxPoints = maxDisplayPoints
        let processed = Self.transformData(data, maxPoints: maxPoints)

        guard dataIdentifier == currentHash else { return }
        cachedChartData = processed
        lastDataHash = currentHash
        isProcessingData = false
    }

    private static func transformData(_ rawData: [PointWaitTimeHistoryPoint], maxPoints: Int) -> [ChartPoint] {
        guard !rawData.isEmpty else { return [] }

        let parsed = rawData.compactMap { point -> ChartPoint? in
            guard let date = point.date else { return nil }
            return ChartPoint(
                date: date,
                etaMinutes: point.etaMinutes,
                isAvailable: point.isAvailable
            )
        }
        .sorted { $0.date < $1.date }

        guard !parsed.isEmpty else { return [] }

        // Deduplicate by second to keep IDs stable and reduce redundant marks.
        var deduped: [ChartPoint] = []
        deduped.reserveCapacity(parsed.count)

        var lastSecond: Int64?
        for point in parsed {
            let second = Int64(point.date.timeIntervalSince1970)
            if second == lastSecond {
                deduped[deduped.count - 1] = point
            } else {
                deduped.append(point)
                lastSecond = second
            }
        }

        if deduped.count <= maxPoints {
            return deduped
        }

        return downsample(deduped, to: maxPoints)
    }

    private static func downsample(_ data: [ChartPoint], to targetCount: Int) -> [ChartPoint] {
        guard data.count > targetCount, targetCount >= 3 else { return data }

        var sampled: [ChartPoint] = []
        sampled.reserveCapacity(targetCount)
        sampled.append(data[0])

        let maxEta = data.compactMap(\.etaMinutes).max() ?? 30
        let fallbackEta = maxEta + 5
        let bucketSize = Double(data.count - 2) / Double(targetCount - 2)

        var prevIndex = 0

        for i in 0..<(targetCount - 2) {
            let bucketStart = Int(Double(i) * bucketSize) + 1
            let bucketEnd = min(Int(Double(i + 1) * bucketSize) + 1, data.count - 1)
            guard bucketStart < bucketEnd else { continue }

            let prevPoint = data[prevIndex]
            let prevX = prevPoint.date.timeIntervalSince1970
            let prevY = prevPoint.etaMinutes ?? fallbackEta

            let nextBucketStart = bucketEnd
            let nextBucketEnd = min(Int(Double(i + 2) * bucketSize) + 1, data.count)

            var avgX: Double = 0
            var avgY: Double = 0
            let nextCount = nextBucketEnd - nextBucketStart

            if nextCount > 0 {
                for j in nextBucketStart..<nextBucketEnd {
                    avgX += data[j].date.timeIntervalSince1970
                    avgY += data[j].etaMinutes ?? fallbackEta
                }
                avgX /= Double(nextCount)
                avgY /= Double(nextCount)
            } else {
                avgX = data[data.count - 1].date.timeIntervalSince1970
                avgY = data[data.count - 1].etaMinutes ?? fallbackEta
            }

            var maxArea = -Double.infinity
            var maxIndex = bucketStart
            for j in bucketStart..<bucketEnd {
                let point = data[j]
                let x = point.date.timeIntervalSince1970
                let y = point.etaMinutes ?? fallbackEta
                let area = abs((prevX - avgX) * (y - prevY) - (prevX - x) * (avgY - prevY))

                if area > maxArea {
                    maxArea = area
                    maxIndex = j
                }
            }

            sampled.append(data[maxIndex])
            prevIndex = maxIndex
        }

        sampled.append(data[data.count - 1])
        return sampled
    }

    private func colorForEta(_ eta: Double) -> Color {
        if eta < 10 { return Theme.Colors.available }
        if eta < 20 { return Theme.Colors.busy }
        return Theme.Colors.highDemand
    }

    private func chartYValue(for point: ChartPoint) -> Double {
        guard point.isAvailable, let eta = point.etaMinutes else { return 0 }
        return max(0, eta)
    }

    private func statusForPoint(_ point: ChartPoint) -> WaitTimeStatus {
        guard let eta = point.etaMinutes else { return .highDemand }
        if eta < 10 { return .available }
        if eta < 30 { return .busy }
        return .highDemand
    }

    private func formatTime(_ date: Date) -> String {
        Self.axisTimeFormatter.string(from: date).lowercased()
    }

    private func formatTooltipTime(_ date: Date) -> String {
        Self.tooltipTimeFormatter.string(from: date)
    }

    // MARK: - Chart Interaction

    private func handleChartInteraction(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard !chartData.isEmpty, let plotFrame = proxy.plotFrame else { return }

        let frame = geometry[plotFrame]
        let xPosition = location.x - frame.origin.x

        guard xPosition >= 0, xPosition <= frame.width else { return }
        guard let touchDate: Date = proxy.value(atX: xPosition) else { return }
        guard let point = findNearestPoint(to: touchDate) else { return }

        if lastSelectedPointId != point.date {
            Haptics.impact(.light, intensity: 0.8)
            lastSelectedPointId = point.date
            selectedPoint = point
        }
    }

    private func findNearestPoint(to date: Date) -> ChartPoint? {
        guard !chartData.isEmpty else { return nil }

        // Binary search for nearest timestamp in sorted data.
        var low = 0
        var high = chartData.count
        let target = date.timeIntervalSince1970

        while low < high {
            let mid = (low + high) / 2
            let value = chartData[mid].date.timeIntervalSince1970
            if value < target {
                low = mid + 1
            } else {
                high = mid
            }
        }

        if low == 0 { return chartData[0] }
        if low >= chartData.count { return chartData[chartData.count - 1] }

        let left = chartData[low - 1]
        let right = chartData[low]
        let leftDiff = abs(left.date.timeIntervalSince1970 - target)
        let rightDiff = abs(right.date.timeIntervalSince1970 - target)

        return leftDiff <= rightDiff ? left : right
    }

    private func clearSelectionAfterDelay(_ delay: TimeInterval) {
        clearSelectionTask?.cancel()
        clearSelectionTask = Task { @MainActor in
            let nanos = UInt64(delay * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.2)) {
                selectedPoint = nil
                lastSelectedPointId = nil
            }
        }
    }

    private func selectedPointTooltip(for point: ChartPoint) -> some View {
        let status = statusForPoint(point)

        return VStack(spacing: 6) {
            Text(formatTooltipTime(point.date))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))

            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(status.color)
                        .frame(width: 8, height: 8)
                    Text(point.etaMinutes.map { $0 < 1 ? "<1m" : String(format: "%.0fm", $0) } ?? "Unavailable")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }

                Rectangle()
                    .fill(.white.opacity(0.2))
                    .frame(width: 1, height: 24)

                HStack(spacing: 5) {
                    Circle()
                        .fill(point.isAvailable ? Theme.Colors.available : Theme.Colors.highDemand)
                        .frame(width: 8, height: 8)
                    Text(point.isAvailable ? "Available" : "Unavailable")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hex: "1a1a1a"))
                .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.15), .white.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        }
    }
}

// MARK: - Chart Point Model

private struct ChartPoint: Identifiable {
    var id: Date { date }
    let date: Date
    let etaMinutes: Double?
    let isAvailable: Bool
}

#Preview {
    VStack {
        PointWaitTimeChartView(
            data: [],
            isLoading: false
        )
    }
    .padding()
    .background(Theme.Colors.background)
}
