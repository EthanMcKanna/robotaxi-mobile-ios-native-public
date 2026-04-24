//
//  Cybercab.swift
//  Robotaxi Tracker
//

import Foundation

struct CybercabResponse: Codable {
    let totalCybercabs: Int
    let regions: [CybercabRegion]
}

struct CybercabRegion: Codable, Identifiable, Hashable {
    let regionId: String?
    let name: String
    let slug: String
    let isTestRegion: Bool
    let cybercabs: [Cybercab]

    var id: String {
        regionId ?? slug
    }

    enum CodingKeys: String, CodingKey {
        case regionId = "id"
        case name
        case slug
        case isTestRegion
        case cybercabs
    }
}

struct Cybercab: Codable, Identifiable, Hashable {
    let id: String
    let plateNumber: String
    let color: String?
    let interiorColor: String?
    let firstSpotted: Date?
    let lastSpotted: Date?
    let isTestVehicle: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case plateNumber = "plate_number"
        case color
        case interiorColor = "interior_color"
        case firstSpotted = "first_spotted"
        case lastSpotted = "last_spotted"
        case isTestVehicle = "is_test_vehicle"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        plateNumber = try container.decode(String.self, forKey: .plateNumber)
        color = try container.decodeIfPresent(String.self, forKey: .color)
        interiorColor = try container.decodeIfPresent(String.self, forKey: .interiorColor)
        isTestVehicle = try container.decodeIfPresent(Bool.self, forKey: .isTestVehicle) ?? false

        if let dateString = try? container.decodeIfPresent(String.self, forKey: .firstSpotted) {
            firstSpotted = Cybercab.parseDate(dateString)
        } else if let timestamp = try? container.decodeIfPresent(Double.self, forKey: .firstSpotted) {
            firstSpotted = Cybercab.parseTimestamp(timestamp)
        } else {
            firstSpotted = nil
        }

        if let dateString = try? container.decodeIfPresent(String.self, forKey: .lastSpotted) {
            lastSpotted = Cybercab.parseDate(dateString)
        } else if let timestamp = try? container.decodeIfPresent(Double.self, forKey: .lastSpotted) {
            lastSpotted = Cybercab.parseTimestamp(timestamp)
        } else {
            lastSpotted = nil
        }
    }

    private static func parseDate(_ string: String) -> Date? {
        let iso8601Formatter = ISO8601DateFormatter()
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso8601Formatter.date(from: string) {
            return date
        }

        iso8601Formatter.formatOptions = [.withInternetDateTime]
        if let date = iso8601Formatter.date(from: string) {
            return date
        }

        let simpleDateFormatter = DateFormatter()
        simpleDateFormatter.dateFormat = "yyyy-MM-dd"
        if let date = simpleDateFormatter.date(from: string) {
            return date
        }

        return nil
    }

    private static func parseTimestamp(_ value: Double) -> Date {
        if value > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: value / 1000.0)
        }
        if value > 1_000_000_000 {
            return Date(timeIntervalSince1970: value)
        }
        return Date(timeIntervalSinceReferenceDate: value)
    }
}
