//
//  RobotaxiLockScreenWidget.swift
//  RobotaxiWidgetsExtension
//
//  Lock screen widgets for iOS 16+
//

import WidgetKit
import SwiftUI

struct RobotaxiLockScreenWidget: Widget {
    let kind: String = "RobotaxiLockScreenWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: RobotaxiWidgetIntent.self,
            provider: RobotaxiTimelineProvider()
        ) { entry in
            LockScreenWidgetView(entry: entry)
        }
        .configurationDisplayName("Robotaxi")
        .description("Quick glance at wait times.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

// MARK: - Lock Screen Widget View
struct LockScreenWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: RobotaxiWidgetEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            CircularView(entry: entry)
        case .accessoryRectangular:
            RectangularView(entry: entry)
        case .accessoryInline:
            InlineView(entry: entry)
        default:
            CircularView(entry: entry)
        }
    }
}

// MARK: - Circular Widget (Lock Screen / Watch)
struct CircularView: View {
    let entry: RobotaxiWidgetEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()

            VStack(spacing: 0) {
                Image("tesla-logo")
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 10, height: 12)
                    .foregroundStyle(.secondary)

                if let waitTime = entry.data.waitTime,
                   let eta = waitTime.avgEtaMinutes {
                    Text(eta < 1 ? "<1" : String(format: "%.0f", eta))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)

                    Text("min")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    Text("--")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(for: .widget) {
            AccessoryWidgetBackground()
        }
    }
}

// MARK: - Rectangular Widget (Lock Screen)
struct RectangularView: View {
    let entry: RobotaxiWidgetEntry

    var body: some View {
        HStack(spacing: 8) {
            // Wait time section
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image("tesla-logo")
                        .renderingMode(.template)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 8, height: 10)

                    Text(entry.data.serviceAreaName)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    if let waitTime = entry.data.waitTime,
                       let eta = waitTime.avgEtaMinutes {
                        Text(eta < 1 ? "<1" : String(format: "%.0f", eta))
                            .font(.system(size: 24, weight: .bold, design: .rounded))

                        Text("min wait")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("--")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)

                        Text("unavailable")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            // Vehicle count
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(entry.data.vehicleCount)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))

                Text("vehicles")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .containerBackground(for: .widget) { }
    }
}

// MARK: - Inline Widget (Lock Screen / Watch Complication)
struct InlineView: View {
    let entry: RobotaxiWidgetEntry

    var body: some View {
        if let waitTime = entry.data.waitTime,
           let eta = waitTime.avgEtaMinutes {
            let etaText = eta < 1 ? "<1" : String(format: "%.0f", eta)
            Text("\(entry.data.serviceAreaName): \(etaText) min wait")
        } else {
            Text("\(entry.data.serviceAreaName): Unavailable")
        }
    }
}

// MARK: - Previews
#Preview("Circular", as: .accessoryCircular) {
    RobotaxiLockScreenWidget()
} timeline: {
    RobotaxiWidgetEntry(
        date: .now,
        data: .placeholder,
        configuration: RobotaxiWidgetIntent()
    )
}

#Preview("Rectangular", as: .accessoryRectangular) {
    RobotaxiLockScreenWidget()
} timeline: {
    RobotaxiWidgetEntry(
        date: .now,
        data: .placeholder,
        configuration: RobotaxiWidgetIntent()
    )
}

#Preview("Inline", as: .accessoryInline) {
    RobotaxiLockScreenWidget()
} timeline: {
    RobotaxiWidgetEntry(
        date: .now,
        data: .placeholder,
        configuration: RobotaxiWidgetIntent()
    )
}
