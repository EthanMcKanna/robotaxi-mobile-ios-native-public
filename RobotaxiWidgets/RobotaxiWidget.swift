//
//  RobotaxiWidget.swift
//  RobotaxiWidgetsExtension
//
//  Small home screen widget showing wait time and vehicle count
//

import WidgetKit
import SwiftUI

struct RobotaxiWidget: Widget {
    let kind: String = "RobotaxiWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: RobotaxiWidgetIntent.self,
            provider: RobotaxiTimelineProvider()
        ) { entry in
            RobotaxiWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    // Background gradient based on provider
                    LinearGradient(
                        colors: entry.data.providerName == "Tesla"
                            ? [Color(hex: "1a0a0a"), Color(hex: "0d0505")]
                            : [Color(hex: "0a1a1a"), Color(hex: "050d0d")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("Robotaxi Status")
        .description("View current wait time and vehicle count for your selected service area.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Widget View
struct RobotaxiWidgetView: View {
    let entry: RobotaxiWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header with Tesla logo and area
            HStack(spacing: 5) {
                Image("tesla-logo")
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 10, height: 12)
                    .foregroundStyle(providerColor)

                Text(entry.data.serviceAreaName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()
            }

            Spacer()

            // Wait time display
            VStack(alignment: .leading, spacing: 2) {
                Text("Wait Time")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let waitTime = entry.data.waitTime {
                        Text(waitTimeValue(waitTime))
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        Text(waitTimeUnit(waitTime))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7))
                    } else {
                        Text("--")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.5))
                    }

                    Spacer()

                    // Status indicator
                    statusIndicator
                }
            }

            // Divider
            Rectangle()
                .fill(.white.opacity(0.15))
                .frame(height: 1)

            // Vehicle count
            HStack(spacing: 4) {
                Image(systemName: "car.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))

                Text("\(entry.data.vehicleCount)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("vehicles")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))

                Spacer()
            }
        }
        .padding(12)
    }

    // MARK: - Computed Properties
    private var providerColor: Color {
        entry.data.providerName == "Tesla"
            ? Color(hex: "cc0000")
            : Color(hex: "00a896")
    }

    private var statusIndicator: some View {
        Circle()
            .fill(statusColor)
            .frame(width: 8, height: 8)
            .shadow(color: statusColor.opacity(0.5), radius: 4)
    }

    private var statusColor: Color {
        guard let waitTime = entry.data.waitTime else {
            return Color(hex: "71717a") // gray
        }

        switch waitTime.status {
        case .available:
            return Color(hex: "10b981") // green
        case .busy:
            return Color(hex: "f59e0b") // amber
        case .highDemand:
            return Color(hex: "ef4444") // red
        }
    }

    private func waitTimeValue(_ waitTime: ServiceAreaWaitTimeWidget) -> String {
        guard let eta = waitTime.avgEtaMinutes else { return "--" }
        if eta < 1 { return "<1" }
        return String(format: "%.0f", eta)
    }

    private func waitTimeUnit(_ waitTime: ServiceAreaWaitTimeWidget) -> String {
        guard waitTime.avgEtaMinutes != nil else { return "" }
        return "min"
    }
}


// MARK: - Color Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Preview
#Preview(as: .systemSmall) {
    RobotaxiWidget()
} timeline: {
    RobotaxiWidgetEntry(
        date: .now,
        data: .placeholder,
        configuration: RobotaxiWidgetIntent()
    )
}
