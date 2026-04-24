//
//  VehicleTimeline.swift
//  Robotaxi Tracker
//

import Foundation

struct VehicleTimelineServiceArea: Decodable, Identifiable {
    let id: String
    let name: String
    let slug: String
}

struct VehicleTimelineVehicle: Decodable {
    let id: String
    let plateNumber: String
    let firstSpotted: Date?
    let lastSpotted: Date?
    let serviceAreaId: String?

    enum CodingKeys: String, CodingKey {
        case id
        case plateNumber = "plate_number"
        case firstSpotted = "first_spotted"
        case lastSpotted = "last_spotted"
        case serviceAreaId = "service_area_id"
    }

    enum ConvexCodingKeys: String, CodingKey {
        case id
        case plateNumber
        case firstSpotted
        case lastSpotted
        case serviceAreaId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        plateNumber = try container.decodeIfPresent(String.self, forKey: .plateNumber)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .plateNumber)
            ?? ""
        serviceAreaId = try container.decodeIfPresent(String.self, forKey: .serviceAreaId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .serviceAreaId)

        if let firstSpottedString = (try? container.decodeIfPresent(String.self, forKey: .firstSpotted))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .firstSpotted)) {
            firstSpotted = TimelineDateParser.parseDate(firstSpottedString)
        } else if let firstSpottedTimestamp = (try? container.decodeIfPresent(Double.self, forKey: .firstSpotted))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .firstSpotted)) {
            firstSpotted = TimelineDateParser.parseTimestamp(firstSpottedTimestamp)
        } else {
            firstSpotted = nil
        }

        if let lastSpottedString = (try? container.decodeIfPresent(String.self, forKey: .lastSpotted))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .lastSpotted)) {
            lastSpotted = TimelineDateParser.parseDate(lastSpottedString)
        } else if let lastSpottedTimestamp = (try? container.decodeIfPresent(Double.self, forKey: .lastSpotted))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .lastSpotted)) {
            lastSpotted = TimelineDateParser.parseTimestamp(lastSpottedTimestamp)
        } else {
            lastSpotted = nil
        }
    }
}

struct VehicleTimelineTransfer: Decodable, Identifiable {
    let id: String
    let fromServiceAreaId: String?
    let toServiceAreaId: String
    let transferredAt: Date
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case id
        case fromServiceAreaId = "from_service_area_id"
        case toServiceAreaId = "to_service_area_id"
        case transferredAt = "transferred_at"
        case notes
    }

    enum ConvexCodingKeys: String, CodingKey {
        case id
        case fromServiceAreaId
        case toServiceAreaId
        case transferredAt
        case notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        fromServiceAreaId = try container.decodeIfPresent(String.self, forKey: .fromServiceAreaId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .fromServiceAreaId)
        toServiceAreaId = try container.decodeIfPresent(String.self, forKey: .toServiceAreaId)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .toServiceAreaId)
            ?? ""
        notes = try container.decodeIfPresent(String.self, forKey: .notes)
            ?? convexContainer.decodeIfPresent(String.self, forKey: .notes)

        if let transferredAtString = (try? container.decodeIfPresent(String.self, forKey: .transferredAt))
            ?? (try? convexContainer.decodeIfPresent(String.self, forKey: .transferredAt)) {
            transferredAt = TimelineDateParser.parseDate(transferredAtString) ?? Date()
        } else if let transferredAtTimestamp = (try? container.decodeIfPresent(Double.self, forKey: .transferredAt))
            ?? (try? convexContainer.decodeIfPresent(Double.self, forKey: .transferredAt)) {
            transferredAt = TimelineDateParser.parseTimestamp(transferredAtTimestamp)
        } else {
            transferredAt = Date()
        }
    }
}

struct VehicleTimelineResponse: Decodable {
    let vehicle: VehicleTimelineVehicle
    let trips: [Trip]
    let transfers: [VehicleTimelineTransfer]
    let serviceAreas: [VehicleTimelineServiceArea]
}

private enum TimelineDateParser {
    static func parseDate(_ string: String) -> Date? {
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
        return simpleDateFormatter.date(from: string)
    }

    static func parseTimestamp(_ value: Double) -> Date {
        if value > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: value / 1000.0)
        }
        if value > 1_000_000_000 {
            return Date(timeIntervalSince1970: value)
        }
        return Date(timeIntervalSinceReferenceDate: value)
    }
}
