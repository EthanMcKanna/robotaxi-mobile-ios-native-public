//
//  RobotaxiWidgetIntent.swift
//  RobotaxiWidgetsExtension
//
//  App Intent for widget configuration (service area selection)
//

import AppIntents
import WidgetKit

// MARK: - Widget Configuration Intent
struct RobotaxiWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Configure Widget"
    static var description = IntentDescription("Select the service area to display.")

    @Parameter(title: "Service Area")
    var serviceArea: ServiceAreaOption?

    init() {}

    init(serviceArea: ServiceAreaOption) {
        self.serviceArea = serviceArea
    }

    // Resolved value with default
    var resolvedServiceArea: ServiceAreaOption {
        serviceArea ?? .austin
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Show \(\.$serviceArea)")
    }
}

// MARK: - Service Area Option (Tesla only for now)
enum ServiceAreaOption: String, AppEnum, CaseIterable {
    case austin
    case bayArea

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Service Area"

    static var caseDisplayRepresentations: [ServiceAreaOption: DisplayRepresentation] = [
        .austin: DisplayRepresentation(
            title: "Austin",
            image: .init(systemName: "mappin.circle.fill")
        ),
        .bayArea: DisplayRepresentation(
            title: "Bay Area",
            image: .init(systemName: "mappin.circle.fill")
        )
    ]

    var toServiceAreaConfig: ServiceAreaConfig {
        switch self {
        case .austin:
            return ServiceAreaConfig(id: "austin", name: "Austin", slug: "austin", provider: .tesla)
        case .bayArea:
            return ServiceAreaConfig(id: "bay_area", name: "Bay Area", slug: "bay_area", provider: .tesla)
        }
    }

    var provider: VehicleProviderWidget {
        .tesla
    }
}
