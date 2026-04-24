//
//  ServiceArea.swift
//  Robotaxi Tracker
//

import Foundation
import CoreLocation

// MARK: - GeoJSON Boundary
struct GeoJSONPolygon: Codable, Hashable {
    let type: String
    let coordinates: [[[Double]]] // [ring][point][lng, lat]

    var polygonCoordinates: [CLLocationCoordinate2D] {
        guard let ring = coordinates.first else { return [] }
        return ring.map { CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) }
    }
}

struct GeoJSONFeature: Codable, Hashable {
    let type: String
    let geometry: GeoJSONPolygon

    var polygonCoordinates: [CLLocationCoordinate2D] {
        geometry.polygonCoordinates
    }
}

// MARK: - Service Area
struct ServiceArea: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let slug: String
    let provider: VehicleProvider
    let centerLat: Double?
    let centerLng: Double?
    let defaultZoom: Double?
    let boundary: GeoJSONFeature?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case slug
        case provider
        case centerLat = "center_lat"
        case centerLng = "center_lng"
        case defaultZoom = "default_zoom"
        case boundary
    }

    enum ConvexCodingKeys: String, CodingKey {
        case centerLat
        case centerLng
        case defaultZoom
    }

    // Custom decoder to handle potentially null fields
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let convexContainer = try decoder.container(keyedBy: ConvexCodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        slug = try container.decodeIfPresent(String.self, forKey: .slug) ?? ""
        provider = try container.decode(VehicleProvider.self, forKey: .provider)
        centerLat = try container.decodeIfPresent(Double.self, forKey: .centerLat)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .centerLat)
        centerLng = try container.decodeIfPresent(Double.self, forKey: .centerLng)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .centerLng)
        defaultZoom = try container.decodeIfPresent(Double.self, forKey: .defaultZoom)
            ?? convexContainer.decodeIfPresent(Double.self, forKey: .defaultZoom)
        boundary = try container.decodeIfPresent(GeoJSONFeature.self, forKey: .boundary)
    }

    // Memberwise initializer
    init(id: String, name: String, slug: String, provider: VehicleProvider, centerLat: Double?, centerLng: Double?, defaultZoom: Double?, boundary: GeoJSONFeature? = nil) {
        self.id = id
        self.name = name
        self.slug = slug
        self.provider = provider
        self.centerLat = centerLat
        self.centerLng = centerLng
        self.defaultZoom = defaultZoom
        self.boundary = boundary
    }

    // Convenience for getting zoom as Int when needed
    var zoomLevel: Int {
        Int(defaultZoom ?? 10)
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let lat = centerLat, let lng = centerLng else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    var boundaryCoordinates: [CLLocationCoordinate2D] {
        boundary?.polygonCoordinates ?? []
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: ServiceArea, rhs: ServiceArea) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Service Areas Response
struct ServiceAreasResponse: Codable {
    let data: [ServiceArea]
}

// MARK: - Predefined Service Areas
extension ServiceArea {
    static let austin = ServiceArea(
        id: "austin",
        name: "Austin",
        slug: "austin",
        provider: .tesla,
        centerLat: 30.2672,
        centerLng: -97.7431,
        defaultZoom: 12
    )

    static let bayArea = ServiceArea(
        id: "bay-area",
        name: "Bay Area",
        slug: "bay_area",
        provider: .tesla,
        centerLat: 37.7749,
        centerLng: -122.4194,
        defaultZoom: 10
    )

    static let losAngeles = ServiceArea(
        id: "los-angeles",
        name: "Los Angeles",
        slug: "los-angeles",
        provider: .waymo,
        centerLat: 34.0522,
        centerLng: -118.2437,
        defaultZoom: 11
    )

    static let phoenix = ServiceArea(
        id: "phoenix",
        name: "Phoenix",
        slug: "phoenix",
        provider: .waymo,
        centerLat: 33.4484,
        centerLng: -112.0740,
        defaultZoom: 11
    )
}
