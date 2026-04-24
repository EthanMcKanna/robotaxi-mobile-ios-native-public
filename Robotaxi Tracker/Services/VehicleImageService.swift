//
//  VehicleImageService.swift
//  Robotaxi Tracker
//

import Foundation

// MARK: - Vehicle Image Service
enum VehicleImageService {

    private static let baseURL = AppConfig.apiURL

    // MARK: - Tesla Model Y Exterior Color Codes
    private static let exteriorColorCodes: [String: String] = [
        "Unknown": "$PPSW",
        "Pearl White": "$PPSW",
        "White": "$PPSW",
        "Diamond Black": "$PBSB",
        "Solid Black": "$PBSB",
        "Black": "$PBSB",
        "Deep Blue": "$PPSB",
        "Blue": "$PPSB",
        "Stealth Grey": "$PN01",
        "Grey": "$PN01",
        "Gray": "$PN01",
        "Quicksilver": "$PN00",
        "Silver": "$PN00",
        "Ultra Red": "$PR01",
        "Red": "$PR01",
    ]

    // MARK: - Tesla Model Y Interior Color Codes
    private static let interiorColorCodes: [String: String] = [
        "Unknown": "$IPW8",
        "White": "$IPW8",
        "Black": "$IPB8",
    ]

    // MARK: - Legacy Color Name Mappings
    private static let legacyColorNames: [String: String] = [
        "Solid Black": "Diamond Black",
    ]

    // MARK: - Static Vehicle Images
    static let waymoVehicleImage = "\(baseURL)/vehicles/waymo_vehicle.png"
    static let cybercabVehicleImage = "\(baseURL)/vehicles/cybercab.png"

    // MARK: - Get Exterior Color Display Name
    static func getExteriorColorDisplayName(_ color: String?) -> String {
        guard let color = color?.trimmingCharacters(in: .whitespacesAndNewlines), !color.isEmpty else {
            return "Unknown"
        }

        // Check legacy name mappings
        if let legacyName = legacyColorNames[color] {
            return legacyName
        }

        // Check for "solid black" variant
        if color.lowercased().contains("solid black") {
            return "Diamond Black"
        }

        return color
    }

    // MARK: - Generate Tesla Model Y Image URL
    private static func generateModelYImageUrl(exteriorCode: String, interiorCode: String, size: Int = 1280) -> String {
        return "https://static-assets.tesla.com/configurator/compositor?context=design_studio_2&options=$MTY60,\(exteriorCode),$WY19P,\(interiorCode)&view=FRONT34&model=my&size=\(size)&bkba_opt=1&crop=0,0,0,0&overlay=0&"
    }

    // MARK: - Get Tesla Vehicle Image URL
    static func getTeslaVehicleImageUrl(exteriorColor: String?, interiorColor: String? = nil, size: Int = 1280) -> String {
        let normalizedExterior = getExteriorColorDisplayName(exteriorColor)
        let normalizedInterior = interiorColor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown"

        // Get exterior code
        var exteriorCode = exteriorColorCodes[normalizedExterior]
        if exteriorCode == nil {
            // Try fuzzy matching
            let lowerExterior = normalizedExterior.lowercased()
            if lowerExterior.contains("solid black") || lowerExterior.contains("black") {
                exteriorCode = exteriorColorCodes["Diamond Black"]
            } else if lowerExterior.contains("stealth") || lowerExterior.contains("grey") || lowerExterior.contains("gray") {
                exteriorCode = exteriorColorCodes["Stealth Grey"]
            } else if lowerExterior.contains("white") {
                exteriorCode = exteriorColorCodes["Pearl White"]
            } else if lowerExterior.contains("blue") {
                exteriorCode = exteriorColorCodes["Deep Blue"]
            } else if lowerExterior.contains("red") {
                exteriorCode = exteriorColorCodes["Ultra Red"]
            } else if lowerExterior.contains("silver") || lowerExterior.contains("quicksilver") {
                exteriorCode = exteriorColorCodes["Quicksilver"]
            } else {
                // Default to Pearl White
                exteriorCode = exteriorColorCodes["Pearl White"]
            }
        }

        // Get interior code
        var interiorCode = interiorColorCodes[normalizedInterior]
        if interiorCode == nil {
            let lowerInterior = normalizedInterior.lowercased()
            if lowerInterior.contains("black") {
                interiorCode = interiorColorCodes["Black"]
            } else {
                interiorCode = interiorColorCodes["White"]
            }
        }

        return generateModelYImageUrl(exteriorCode: exteriorCode!, interiorCode: interiorCode!, size: size)
    }

    // MARK: - Get Provider Vehicle Image URL
    static func getVehicleImageUrl(
        provider: VehicleProvider,
        exteriorColor: String?,
        interiorColor: String? = nil,
        size: Int = 1280,
        vehicleModel: String? = nil
    ) -> String {
        // Waymo vehicles use static image
        if provider == .waymo {
            return waymoVehicleImage
        }

        // Cybercab uses static image
        if vehicleModel?.lowercased() == "cybercab" {
            return cybercabVehicleImage
        }

        // Tesla Model Y uses configurator
        return getTeslaVehicleImageUrl(exteriorColor: exteriorColor, interiorColor: interiorColor, size: size)
    }

    // MARK: - Get Vehicle Image URL from Vehicle Model
    static func getImageUrl(for vehicle: Vehicle, size: Int = 1280) -> String {
        return getVehicleImageUrl(
            provider: vehicle.provider,
            exteriorColor: vehicle.color,
            interiorColor: vehicle.interiorColor,
            size: size,
            vehicleModel: vehicle.vehicleModel
        )
    }
}

// MARK: - URL Extension for Vehicle Images
extension URL {
    static func vehicleImage(for vehicle: Vehicle, size: Int = 1280) -> URL? {
        let urlString = VehicleImageService.getImageUrl(for: vehicle, size: size)
        return URL(string: urlString)
    }
}
