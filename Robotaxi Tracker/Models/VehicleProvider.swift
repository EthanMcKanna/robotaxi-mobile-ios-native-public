//
//  VehicleProvider.swift
//  Robotaxi Tracker
//

import SwiftUI

// MARK: - Vehicle Provider
enum VehicleProvider: String, CaseIterable, Identifiable, Codable {
    case tesla
    case waymo

    var id: String { rawValue }

    // Custom decoder to handle case-insensitive matching
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self).lowercased()
        guard let provider = VehicleProvider(rawValue: rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown provider: \(rawValue)"
            )
        }
        self = provider
    }

    var displayName: String {
        switch self {
        case .tesla: return "Tesla"
        case .waymo: return "Waymo"
        }
    }

    var primaryColor: Color {
        switch self {
        case .tesla: return Theme.Colors.teslaRed
        case .waymo: return Theme.Colors.waymoTeal
        }
    }

    /// Color used for service area boundaries on the map
    var mapBoundaryColor: Color {
        switch self {
        case .tesla: return Theme.Colors.goldPrimary
        case .waymo: return Color(hex: "00A3FF") // Waymo blue
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .tesla: return Theme.Gradients.tesla
        case .waymo: return Theme.Gradients.waymo
        }
    }

    var iconName: String {
        switch self {
        case .tesla: return "bolt.car.fill"
        case .waymo: return "car.side.fill"
        }
    }
}

// MARK: - Tesla Vehicle Model
enum TeslaVehicleModel: String, Codable, CaseIterable {
    case modelY = "model_y"
    case cybercab = "cybercab"

    var displayName: String {
        switch self {
        case .modelY: return "Model Y"
        case .cybercab: return "Cybercab"
        }
    }
}

// MARK: - Distance Unit
enum DistanceUnit: String, Codable, CaseIterable {
    case miles
    case kilometers

    var displayName: String {
        switch self {
        case .miles: return "Miles"
        case .kilometers: return "Kilometers"
        }
    }

    var abbreviation: String {
        switch self {
        case .miles: return "mi"
        case .kilometers: return "km"
        }
    }

    func convert(_ miles: Double) -> Double {
        switch self {
        case .miles: return miles
        case .kilometers: return miles * 1.60934
        }
    }

    func format(_ miles: Double) -> String {
        let value = convert(miles)
        return String(format: "%.1f %@", value, abbreviation)
    }
}

// MARK: - Auth Provider
enum AuthProvider: String, Codable {
    case twitter
    case google
    case apple
}

// MARK: - Avatar Source
enum AvatarSource: String, Codable {
    case auth
    case none
}
