//
//  FleetGrowthChartView.swift
//  Robotaxi Tracker
//

import SwiftUI
import Charts

// Flattened data point for chart series
struct ChartSeriesPoint: Identifiable {
    let id = UUID()
    let date: Date
    let count: Int
    let areaSlug: String
    let areaName: String
}

struct FleetChartArea: Identifiable {
    let id: String
    let slug: String
    let name: String
}

private enum FleetGrowthRange: String, CaseIterable, Identifiable {
    case all = "All"
    case days180 = "180d"
    case days90 = "90d"
    case days30 = "30d"

    var id: String { rawValue }

    var dayCount: Int? {
        switch self {
        case .all: return nil
        case .days180: return 180
        case .days90: return 90
        case .days30: return 30
        }
    }
}

// Flow layout for wrapping legend items
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)

        for (index, position) in result.positions.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                proposal: .unspecified
            )
        }
    }

    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)

            if currentX + size.width > maxWidth && currentX > 0 {
                // Move to next line
                currentX = 0
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }

            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
        }

        return (CGSize(width: totalWidth, height: currentY + lineHeight), positions)
    }
}

struct FleetGrowthChartView: View {
    let data: [FleetGrowthDataPoint]
    let serviceAreas: [ServiceArea]
    let isLoading: Bool
    var provider: VehicleProvider = .tesla

    // MARK: - State for interactive selection
    @State private var selectedDataPoint: FleetGrowthDataPoint?
    @State private var lastSelectedDate: Date?
    @State private var selectedRange: FleetGrowthRange = .all
    @Namespace private var rangeAnimation

    private var chartAreas: [FleetChartArea] {
        if isWaymo {
            return [
                FleetChartArea(
                    id: WaymoOfficialFleet.totalSlug,
                    slug: WaymoOfficialFleet.totalSlug,
                    name: WaymoOfficialFleet.totalName
                )
            ]
        }

        return serviceAreas
            .filter { area in data.last?.count(for: area.slug) ?? 0 > 0 }
            .map { area in FleetChartArea(id: area.id, slug: area.slug, name: area.name) }
    }

    // Flatten data for proper chart series
    private var chartSeriesData: [ChartSeriesPoint] {
        var points: [ChartSeriesPoint] = []

        for point in displayedData {
            for area in chartAreas {
                points.append(ChartSeriesPoint(
                    date: point.date,
                    count: point.count(for: area.slug),
                    areaSlug: area.slug,
                    areaName: area.name
                ))
            }
        }
        return points
    }

    private var displayedData: [FleetGrowthDataPoint] {
        guard let dayCount = selectedRange.dayCount else { return data }
        guard let endDate = data.last?.date else { return [] }

        let calendar = Calendar.current
        let normalizedEndDate = calendar.startOfDay(for: endDate)
        guard let startDate = calendar.date(byAdding: .day, value: -(dayCount - 1), to: normalizedEndDate) else {
            return data
        }

        return data.filter { $0.date >= startDate }
    }

    private var isWaymo: Bool {
        provider == .waymo
    }

    private var officialMilestones: [FleetGrowthDataPoint] {
        displayedData.filter(\.isOfficial)
    }

    private var latestDateString: String {
        guard let date = data.last?.date else { return "N/A" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }

    private var providerTint: Color {
        isWaymo ? Theme.Colors.waymoTeal : Theme.Colors.teslaRed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            // Header
            HStack(alignment: .center) {
                HStack(spacing: Theme.Spacing.sm) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 13))
                        .foregroundStyle(providerTint)
                        .frame(width: 24, height: 24)
                        .background(providerTint.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Text("Fleet Growth")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.Colors.textPrimary)
                }

                Spacer()

                // Total count badge
                if isWaymo {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(latestTotal)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .shadow(color: providerTint.opacity(0.2), radius: 6)
                        Text(latestDateString)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(latestTotal)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .shadow(color: providerTint.opacity(0.2), radius: 6)
                        Text("vehicles")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.Colors.textMuted)
                    }
                }
            }

            if !data.isEmpty {
                rangeSelector
            }

            if isLoading {
                RoundedRectangle(cornerRadius: Theme.CornerRadius.medium)
                    .fill(Theme.Colors.mutedBackground)
                    .frame(height: 200)
                    .skeleton()
            } else if data.isEmpty {
                VStack(spacing: Theme.Spacing.md) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 32))
                        .foregroundStyle(Theme.Colors.textMuted)

                    Text("No fleet data available")
                        .font(Theme.Typography.subheadline)
                        .foregroundStyle(Theme.Colors.textMuted)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 200)
            } else {
                // Chart - using LineMark with area gradient
                Chart {
                    ForEach(chartSeriesData) { point in
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("Vehicles", point.count)
                        )
                        .foregroundStyle(by: .value("Area", point.areaName))
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .interpolationMethod(.catmullRom)
                    }

                    if isWaymo {
                        ForEach(officialMilestones) { point in
                            RuleMark(x: .value("Milestone", point.date))
                                .foregroundStyle(Color(hex: "14b8a6").opacity(0.35))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }

                        ForEach(officialMilestones) { point in
                            PointMark(
                                x: .value("Milestone Date", point.date),
                                y: .value("Milestone Fleet", point.total)
                            )
                            .foregroundStyle(Color(hex: "14b8a6"))
                            .symbolSize(70)
                        }
                    }

                    // Selection indicator
                    if let selected = selectedDataPoint {
                        RuleMark(x: .value("Selected", selected.date))
                            .foregroundStyle(Theme.Colors.textPrimary.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 2]))

                        // Point markers for each area
                        ForEach(chartAreas) { area in
                            let count = selected.count(for: area.slug)
                            if count > 0 {
                                PointMark(
                                    x: .value("Date", selected.date),
                                    y: .value("Vehicles", count)
                                )
                                .foregroundStyle(colorForArea(area.slug))
                                .symbolSize(80)
                            }
                        }
                    }
                }
                .chartForegroundStyleScale { (areaName: String) -> Color in
                    if let area = chartAreas.first(where: { $0.name == areaName }) {
                        return colorForArea(area.slug)
                    }
                    return Theme.Colors.goldPrimary
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Theme.Colors.glassBorder)
                        AxisValueLabel {
                            if let date = value.as(Date.self) {
                                Text(formatAxisDate(date))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Theme.Colors.glassBorder)
                        AxisValueLabel {
                            if let count = value.as(Int.self) {
                                Text("\(count)")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(Theme.Colors.textMuted)
                            }
                        }
                    }
                }
                .chartLegend(.hidden)
                .chartPlotStyle { plotArea in
                    plotArea
                        .background(Theme.Colors.glass)
                        .cornerRadius(Theme.CornerRadius.medium)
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
                                        // Clear selection after a short delay
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                            withAnimation(.easeOut(duration: 0.2)) {
                                                selectedDataPoint = nil
                                                lastSelectedDate = nil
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
                                        selectedDataPoint = nil
                                        lastSelectedDate = nil
                                    }
                                }
                            }
                    }
                }
                .frame(height: 200)
                .overlay(alignment: .bottom) {
                    // Tooltip for selected point
                    if let selected = selectedDataPoint {
                        fleetGrowthTooltip(for: selected)
                            .padding(.bottom, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.95)))
                    }
                }

                // Custom Legend
                FlowLayout(spacing: Theme.Spacing.sm, lineSpacing: Theme.Spacing.xs) {
                    ForEach(chartAreas) { area in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(colorForArea(area.slug))
                                .frame(width: 6, height: 6)

                            Text(area.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .lineLimit(1)

                            Text("\(latestCount(for: area.slug))")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(colorForArea(area.slug))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(colorForArea(area.slug).opacity(0.06))
                        .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .onChange(of: selectedRange) {
            selectedDataPoint = nil
            lastSelectedDate = nil
        }
        .liquidGlass()
    }

    // MARK: - Computed Properties

    private var latestTotal: Int {
        data.last?.total ?? 0
    }

    private func latestCount(for slug: String) -> Int {
        data.last?.count(for: slug) ?? 0
    }

    private var rangeSelector: some View {
        HStack(spacing: 0) {
            ForEach(FleetGrowthRange.allCases) { range in
                Button {
                    Haptics.impact(.light)
                    selectedRange = range
                } label: {
                    Text(range.rawValue)
                        .font(.system(size: 12, weight: range == selectedRange ? .bold : .medium))
                        .padding(.horizontal, Theme.Spacing.md)
                        .padding(.vertical, 7)
                        .background {
                            if range == selectedRange {
                                Capsule()
                                    .fill(Color.white.opacity(0.12))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
                                    }
                                    .matchedGeometryEffect(id: "fleetGrowthRangeSelector", in: rangeAnimation)
                            }
                        }
                        .foregroundStyle(range == selectedRange ? Theme.Colors.textPrimary : Theme.Colors.textMuted)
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
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedRange)
    }

    private func formatAxisDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        if isWaymo {
            formatter.dateFormat = "MMM yyyy"
        } else {
            formatter.dateFormat = "M/d"
        }
        return formatter.string(from: date)
    }

    // Extended color palette for many cities
    private static let areaColors: [Color] = [
        Color(hex: "3b82f6"), // blue
        Color(hex: "ef4444"), // red
        Color(hex: "10b981"), // green
        Color(hex: "a855f7"), // purple
        Color(hex: "f59e0b"), // amber
        Color(hex: "06b6d4"), // cyan
        Color(hex: "ec4899"), // pink
        Color(hex: "8b5cf6"), // violet
        Color(hex: "14b8a6"), // teal
        Color(hex: "f97316"), // orange
        Color(hex: "84cc16"), // lime
        Color(hex: "6366f1"), // indigo
    ]

    private func colorForArea(_ slug: String) -> Color {
        // Known areas with specific colors for consistency
        switch slug.lowercased() {
        case "austin": return Theme.Colors.teslaAmber
        case "bay-area", "bayarea", "bay_area", "san-francisco": return Color(hex: "3b82f6") // blue
        case "los-angeles", "losangeles", "la": return Color(hex: "a855f7") // purple
        case "phoenix": return Color(hex: "ef4444") // red
        case "atlanta": return Color(hex: "10b981") // green
        case "san-diego", "sandiego": return Color(hex: "06b6d4") // cyan
        case "miami": return Color(hex: "ec4899") // pink
        case "austin-suburb", "austin_suburb": return Color(hex: "f97316") // orange
        case "waymo-official-total": return Color(hex: "14b8a6") // teal
        default:
            // Generate consistent color from slug hash for unknown areas
            let index = abs(slug.hashValue) % Self.areaColors.count
            return Self.areaColors[index]
        }
    }

    // MARK: - Chart Interaction

    private func handleChartInteraction(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard !displayedData.isEmpty else { return }

        let plotFrame = geometry[proxy.plotFrame!]
        let xPosition = location.x - plotFrame.origin.x

        guard xPosition >= 0, xPosition <= plotFrame.width else { return }

        // Find the date at the touch position
        guard let touchDate: Date = proxy.value(atX: xPosition) else { return }

        // Find the nearest data point
        guard let nearestPoint = findNearestDataPoint(to: touchDate) else { return }

        // Only trigger haptic if we selected a different point
        if lastSelectedDate != nearestPoint.date {
            Haptics.impact(.light)

            lastSelectedDate = nearestPoint.date

            withAnimation(.easeOut(duration: 0.1)) {
                selectedDataPoint = nearestPoint
            }
        }
    }

    private func findNearestDataPoint(to date: Date) -> FleetGrowthDataPoint? {
        guard !displayedData.isEmpty else { return nil }

        var nearestPoint = displayedData[0]
        var smallestDifference = abs(date.timeIntervalSince(nearestPoint.date))

        for point in displayedData {
            let difference = abs(date.timeIntervalSince(point.date))
            if difference < smallestDifference {
                smallestDifference = difference
                nearestPoint = point
            }
        }

        return nearestPoint
    }

    private func fleetGrowthTooltip(for point: FleetGrowthDataPoint) -> some View {
        VStack(spacing: 6) {
            // Date header
            Text(formatTooltipDate(point.date))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))

            // Stats row with area counts
            HStack(spacing: 14) {
                // Total
                VStack(spacing: 2) {
                    Text("\(point.total)")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Total")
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

                // Area breakdown
                HStack(spacing: 10) {
                    ForEach(chartAreas) { area in
                        let count = point.count(for: area.slug)
                        if count > 0 {
                            VStack(spacing: 2) {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(colorForArea(area.slug))
                                        .frame(width: 6, height: 6)
                                        .shadow(color: colorForArea(area.slug).opacity(0.5), radius: 3)
                                    Text("\(count)")
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                }
                                Text(area.name)
                                    .font(.system(size: 8, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.4))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }

            if let source = point.source, !source.isEmpty {
                Text(source)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color(hex: "14b8a6"))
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

    private func formatTooltipDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }
}

#Preview {
    let sampleData: [FleetGrowthDataPoint] = {
        var data: [FleetGrowthDataPoint] = []
        let calendar = Calendar.current
        let today = Date()

        for dayOffset in stride(from: -60, through: 0, by: 1) {
            let date = calendar.date(byAdding: .day, value: dayOffset, to: today)!
            let austinCount = max(0, 10 + dayOffset + Int.random(in: 0...3))
            let bayAreaCount = max(0, 5 + (dayOffset / 2) + Int.random(in: 0...2))
            data.append(FleetGrowthDataPoint(
                date: date,
                areaCounts: ["austin": austinCount, "bay-area": bayAreaCount],
                total: austinCount + bayAreaCount
            ))
        }
        return data
    }()

    let sampleAreas = [
        ServiceArea(id: "1", name: "Austin", slug: "austin", provider: .tesla, centerLat: 30.2, centerLng: -97.7, defaultZoom: 10),
        ServiceArea(id: "2", name: "Bay Area", slug: "bay-area", provider: .tesla, centerLat: 37.7, centerLng: -122.4, defaultZoom: 10)
    ]

    ScrollView {
        FleetGrowthChartView(
            data: sampleData,
            serviceAreas: sampleAreas,
            isLoading: false
        )
        .padding()
    }
    .background(Color.black)
}
