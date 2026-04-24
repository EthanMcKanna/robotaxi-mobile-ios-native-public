//
//  WaymoSyncModels.swift
//  Robotaxi Tracker
//

import Foundation

struct WaymoRidePreview: Identifiable, Sendable {
    let id: String
    let tripID: String
    let title: String
    let startName: String
    let endName: String
    let startTime: Date?
    let endTime: Date?
    let fareText: String?
    let summary: String
}

struct WaymoFetchAttempt: Identifiable, Sendable {
    let id = UUID()
    let method: String
    let path: String
    let page: Int?
    let continuationToken: String?
    let httpStatus: Int
    let grpcStatus: Int?
    let grpcMessage: String?
    let frameCount: Int
    let parsedTrips: Int
    let requestPayloadBase64: String?
    let responseBase64: String?
    let decodedProtoDebug: String?
}

struct WaymoRideFetchResult: Sendable {
    let host: String
    let method: String?
    let path: String?
    let rides: [WaymoRidePreview]
    let attempts: [WaymoFetchAttempt]
    let debugDump: String
}

struct WaymoAuthenticatedUser: Sendable {
    let email: String?
    let name: String?
}

struct WaymoAuthSession: Sendable {
    let accessToken: String
    let user: WaymoAuthenticatedUser?
}
