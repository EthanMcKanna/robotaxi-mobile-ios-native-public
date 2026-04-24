//
//  APIClient.swift
//  Robotaxi Tracker
//

import Foundation
import UIKit

// MARK: - API Error
enum APIError: Error, LocalizedError {
    case invalidURL
    case requestFailed(statusCode: Int)
    case decodingFailed(Error)
    case networkError(Error)
    case unauthorized
    case notFound
    case serverError

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .requestFailed(let statusCode):
            if statusCode == 413 {
                return "The selected photo is too large to upload. Please try a smaller image."
            }
            return "Request failed with status code: \(statusCode)"
        case .decodingFailed(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .unauthorized:
            return "Unauthorized access"
        case .notFound:
            return "Resource not found"
        case .serverError:
            return "Server error occurred"
        }
    }
}

// MARK: - HTTP Method
enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
    case patch = "PATCH"
}

// MARK: - API Client
final class APIClient: NSObject, @unchecked Sendable, URLSessionTaskDelegate {
    static let shared = APIClient()

    private let baseURL: String
    private var session: URLSession!
    private let decoder: JSONDecoder
    private var authToken: String?
    private let lock = NSLock()
    private enum ImagePayloadConfig {
        static let targetMaxBytes = 3_500_000 // Keep below upstream request size limits
        static let maxDimension: CGFloat = 2048
        static let minDimension: CGFloat = 640
        static let initialQuality: CGFloat = 0.85
        static let minimumQuality: CGFloat = 0.45
        static let qualityStep: CGFloat = 0.1
        static let resizeScale: CGFloat = 0.85
    }

    override init() {
        self.baseURL = AppConfig.apiURL
        self.decoder = JSONDecoder()
        super.init()
        // Create session with self as delegate to handle redirects
        self.session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        configureDecoder()
    }

    private func configureDecoder() {
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateString = try container.decode(String.self)

            // Try ISO8601 with fractional seconds
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: dateString) {
                return date
            }

            // Try ISO8601 without fractional seconds
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: dateString) {
                return date
            }

            // Try simple date format
            let simpleFormatter = DateFormatter()
            simpleFormatter.dateFormat = "yyyy-MM-dd"
            if let date = simpleFormatter.date(from: dateString) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Cannot decode date: \(dateString)"
            )
        }
    }

    // MARK: - Auth Token Management
    func setAuthToken(_ token: String?) {
        lock.lock()
        defer { lock.unlock() }
        self.authToken = token
    }

    private func getAuthToken() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return authToken
    }

    private func prepareImagePayload(
        imageData: Data,
        fallbackMimeType: String
    ) -> (data: Data, mimeType: String) {
        guard let originalImage = UIImage(data: imageData) else {
            return (imageData, fallbackMimeType)
        }

        var workingImage = originalImage.scaledDownIfNeeded(maxDimension: ImagePayloadConfig.maxDimension)
        var quality = ImagePayloadConfig.initialQuality
        var encodedData = workingImage.jpegData(compressionQuality: quality)

        while let data = encodedData,
              data.count > ImagePayloadConfig.targetMaxBytes,
              quality > ImagePayloadConfig.minimumQuality {
            quality -= ImagePayloadConfig.qualityStep
            encodedData = workingImage.jpegData(compressionQuality: quality)
        }

        while let data = encodedData,
              data.count > ImagePayloadConfig.targetMaxBytes,
              min(workingImage.size.width, workingImage.size.height) > ImagePayloadConfig.minDimension {
            let nextSize = CGSize(
                width: max(ImagePayloadConfig.minDimension, workingImage.size.width * ImagePayloadConfig.resizeScale),
                height: max(ImagePayloadConfig.minDimension, workingImage.size.height * ImagePayloadConfig.resizeScale)
            )
            workingImage = workingImage.resized(to: nextSize)
            quality = max(ImagePayloadConfig.minimumQuality, 0.7)
            encodedData = workingImage.jpegData(compressionQuality: quality)

            while let resizedData = encodedData,
                  resizedData.count > ImagePayloadConfig.targetMaxBytes,
                  quality > ImagePayloadConfig.minimumQuality {
                quality -= ImagePayloadConfig.qualityStep
                encodedData = workingImage.jpegData(compressionQuality: quality)
            }
        }

        guard let finalData = encodedData else {
            return (imageData, fallbackMimeType)
        }

        return (finalData, "image/jpeg")
    }

    func debugTokenStatus() {
        print("[APIClient] Auth token present: \(getAuthToken() != nil)")
    }

    // MARK: - URLSessionTaskDelegate (Redirect Handling)

    /// Preserve Authorization header across redirects
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        var newRequest = request
        if let token = getAuthToken() {
            newRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        completionHandler(newRequest)
    }

    // MARK: - Request Building
    private func buildRequest(
        endpoint: String,
        method: HTTPMethod = .get,
        queryItems: [URLQueryItem]? = nil,
        body: Encodable? = nil
    ) throws -> URLRequest {
        var urlString = baseURL + endpoint

        if let queryItems = queryItems, !queryItems.isEmpty {
            var components = URLComponents(string: urlString)
            components?.queryItems = queryItems
            urlString = components?.url?.absoluteString ?? urlString
        }

        guard let url = URL(string: urlString) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let token = getAuthToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if let body = body {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            request.httpBody = try encoder.encode(body)
        }

        return request
    }

    // MARK: - Request Execution
    func request<T: Decodable>(
        endpoint: String,
        method: HTTPMethod = .get,
        queryItems: [URLQueryItem]? = nil,
        body: Encodable? = nil
    ) async throws -> T {
        let request = try buildRequest(
            endpoint: endpoint,
            method: method,
            queryItems: queryItems,
            body: body
        )

        print("[APIClient] Request: \(request.url?.absoluteString ?? "nil")")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.networkError(URLError(.badServerResponse))
        }

        print("[APIClient] Response status: \(httpResponse.statusCode), bytes: \(data.count)")

        switch httpResponse.statusCode {
        case 200...299:
            do {
                let result = try decoder.decode(T.self, from: data)
                print("[APIClient] Decode success for \(T.self)")
                return result
            } catch {
                print("[APIClient] Decode FAILED: \(error)")
                throw APIError.decodingFailed(error)
            }
        case 401:
            throw APIError.unauthorized
        case 404:
            throw APIError.notFound
        case 500...599:
            throw APIError.serverError
        default:
            throw APIError.requestFailed(statusCode: httpResponse.statusCode)
        }
    }

    // MARK: - Convenience Methods
    func get<T: Decodable>(
        _ endpoint: String,
        queryItems: [URLQueryItem]? = nil
    ) async throws -> T {
        try await request(endpoint: endpoint, method: .get, queryItems: queryItems)
    }

    func post<T: Decodable, B: Encodable>(
        _ endpoint: String,
        body: B
    ) async throws -> T {
        try await request(endpoint: endpoint, method: .post, body: body)
    }
}

// MARK: - Fleet Service
extension APIClient {
    func fetchFleet(provider: VehicleProvider? = nil) async throws -> FleetResponse {
        var queryItems: [URLQueryItem]? = nil
        if let provider = provider {
            queryItems = [URLQueryItem(name: "provider", value: provider.rawValue)]
        }
        return try await get(AppConfig.Endpoints.fleet, queryItems: queryItems)
    }

    func fetchVehicle(id: String) async throws -> Vehicle {
        try await get("\(AppConfig.Endpoints.vehicles)/\(id)")
    }

    func fetchTrips(
        provider: VehicleProvider? = nil,
        serviceArea: String? = nil,
        limit: Int? = nil
    ) async throws -> TripsResponse {
        var queryItems: [URLQueryItem] = []
        if let provider = provider {
            queryItems.append(URLQueryItem(name: "provider", value: provider.rawValue))
        }
        if let serviceArea = serviceArea {
            queryItems.append(URLQueryItem(name: "area", value: serviceArea))
        }
        if let limit = limit {
            queryItems.append(URLQueryItem(name: "limit", value: String(limit)))
        }
        return try await get(AppConfig.Endpoints.trips, queryItems: queryItems.isEmpty ? nil : queryItems)
    }
}

// MARK: - Wait Time Service
extension APIClient {
    func fetchWaitTimes(provider: VehicleProvider? = nil) async throws -> WaitTimeUnifiedResponse {
        var queryItems: [URLQueryItem]? = nil
        if let provider {
            queryItems = [URLQueryItem(name: "provider", value: provider.rawValue)]
        }
        return try await get(AppConfig.Endpoints.waitTimeUnified, queryItems: queryItems)
    }

    func fetchWaitTimeHistory(
        area: String,
        hours: Int = 24,
        provider: VehicleProvider? = nil
    ) async throws -> WaitTimeHistoryResponse {
        var queryItems = [
            URLQueryItem(name: "area", value: area),
            URLQueryItem(name: "hours", value: String(hours))
        ]
        if let provider {
            queryItems.append(URLQueryItem(name: "provider", value: provider.rawValue))
        }
        return try await get(AppConfig.Endpoints.waitTimeHistory, queryItems: queryItems)
    }

    func fetchWaitTimePoints(
        area: String,
        provider: VehicleProvider? = nil
    ) async throws -> WaitTimePointsResponse {
        var queryItems = [URLQueryItem(name: "area", value: area)]
        if let provider {
            queryItems.append(URLQueryItem(name: "provider", value: provider.rawValue))
        }
        return try await get(AppConfig.Endpoints.waitTimePoints, queryItems: queryItems)
    }

    /// Fetch wait time history for a specific point
    func fetchPointWaitTimeHistory(
        area: String,
        pointLabel: String,
        hours: Int = 24,
        granularity: String = "points",
        provider: VehicleProvider? = nil
    ) async throws -> PointWaitTimeHistoryResponse {
        var queryItems = [
            URLQueryItem(name: "area", value: area),
            URLQueryItem(name: "hours", value: String(hours)),
            URLQueryItem(name: "granularity", value: granularity),
            URLQueryItem(name: "pointLabel", value: pointLabel)
        ]
        if let provider {
            queryItems.append(URLQueryItem(name: "provider", value: provider.rawValue))
        }
        return try await get(AppConfig.Endpoints.waitTimeHistory, queryItems: queryItems)
    }

    func fetchWaymoDetections(range: String = "24h") async throws -> WaymoDetectionsResponse {
        let queryItems = [URLQueryItem(name: "range", value: range)]
        return try await get(AppConfig.Endpoints.waymoDetections, queryItems: queryItems)
    }

    func fetchWaymoCameras() async throws -> WaymoCamerasResponse {
        try await get(AppConfig.Endpoints.cameras)
    }

    func fetchCameraDetections(
        cameraId: String,
        limit: Int = 50,
        cursor: String? = nil
    ) async throws -> WaymoCameraDetectionsResponse {
        var queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor, !cursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        return try await get(
            "\(AppConfig.Endpoints.cameras)/\(cameraId)/detections",
            queryItems: queryItems
        )
    }

    func fetchCameraImageTime(cameraId: String) async throws -> WaymoCameraImageTimeResponse {
        try await get("\(AppConfig.Endpoints.cameras)/\(cameraId)/image-time")
    }
}

// MARK: - Service Areas
extension APIClient {
    func fetchServiceAreas() async throws -> [ServiceArea] {
        let response: ServiceAreasResponse = try await get(AppConfig.Endpoints.serviceAreas)
        return response.data
    }
}

// MARK: - Leaderboards & Badges
extension APIClient {
    func fetchLeaderboards(
        category: String = "vehicles",
        timeframe: String = "all-time",
        vehiclesMode: String? = nil
    ) async throws -> LeaderboardResponse {
        var queryItems = [
            URLQueryItem(name: "category", value: category),
            URLQueryItem(name: "timeframe", value: timeframe)
        ]
        if let vehiclesMode, category == "vehicles" {
            queryItems.append(URLQueryItem(name: "vehicles_mode", value: vehiclesMode))
        }
        return try await get(AppConfig.Endpoints.leaderboards, queryItems: queryItems)
    }

    func fetchBadges() async throws -> [Badge] {
        try await get(AppConfig.Endpoints.badges)
    }
}

// MARK: - User Settings & Profile
extension APIClient {
    /// Fetch current user's settings (requires authentication)
    func fetchSettings() async throws -> UserSettings {
        let response: UserSettingsResponse = try await get(AppConfig.Endpoints.settings)
        return response.user
    }

    /// Update current user's settings (requires authentication)
    func updateSettings(_ updates: UserSettingsUpdate) async throws -> UserSettings {
        let response: UserSettingsResponse = try await request(
            endpoint: AppConfig.Endpoints.settings,
            method: .patch,
            body: updates
        )
        return response.user
    }

    /// Check if a username is available
    func checkUsernameAvailability(_ username: String) async throws -> UsernameAvailability {
        let queryItems = [URLQueryItem(name: "username", value: username)]
        return try await get(AppConfig.Endpoints.usernameCheck, queryItems: queryItems)
    }

    /// Fetch a user's public profile by username
    func fetchUserProfile(username: String) async throws -> UserProfile {
        try await get("\(AppConfig.Endpoints.userProfile)/\(username)")
    }

    /// Fetch user stats for a specific user
    func fetchUserStats(userId: String) async throws -> UserStats {
        try await get("\(AppConfig.Endpoints.userProfile)/\(userId)/stats")
    }

    /// Fetch user badges for a specific user
    func fetchUserBadges(userId: String) async throws -> [UserBadgeWithDetails] {
        try await get("\(AppConfig.Endpoints.userProfile)/\(userId)/badges")
    }
}

// MARK: - Submissions

extension APIClient {
    /// Submit a new vehicle spotting
    func submitVehicle(_ submission: VehicleSubmissionRequest) async throws -> VehicleSubmissionResponse {
        try await request(
            endpoint: AppConfig.Endpoints.submissions,
            method: .post,
            body: submission
        )
    }

    /// Submit a trip report
    func submitTrip(_ report: TripReportRequest) async throws -> TripReportResponse {
        try await request(
            endpoint: AppConfig.Endpoints.trips,
            method: .post,
            body: report
        )
    }

    /// Check if a plate exists in the fleet or has a pending submission
    func checkPlate(_ plate: String, provider: VehicleProvider) async throws -> PlateCheckResponse {
        let queryItems = [
            URLQueryItem(name: "plate", value: plate),
            URLQueryItem(name: "provider", value: provider.rawValue)
        ]
        let result: PlateCheckResponse = try await get(AppConfig.Endpoints.submissionsCheck, queryItems: queryItems)
        return result
    }

    /// Submit a spotting for an existing vehicle in the fleet
    func submitSpotting(_ spotting: SpottingRequest) async throws -> SpottingResponse {
        try await request(
            endpoint: AppConfig.Endpoints.spottings,
            method: .post,
            body: spotting
        )
    }
}

// MARK: - AI Analysis & Image Upload

extension APIClient {
    /// Analyze an image using AI to extract vehicle information
    func analyzeImage(_ imageData: Data, mimeType: String = "image/jpeg") async throws -> AnalysisResponse {
        let processedPayload = prepareImagePayload(imageData: imageData, fallbackMimeType: mimeType)
        let boundary = UUID().uuidString

        guard let url = URL(string: baseURL + AppConfig.Endpoints.analyze) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30 // 30 second timeout for AI analysis

        if let token = getAuthToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"image.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(processedPayload.mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(processedPayload.data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        print("[APIClient] Analyzing image: \(imageData.count) -> \(processedPayload.data.count) bytes")

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw APIError.networkError(URLError(.badServerResponse))
            }

            print("[APIClient] Analysis response status: \(httpResponse.statusCode)")

            switch httpResponse.statusCode {
            case 200...299:
                return try decoder.decode(AnalysisResponse.self, from: data)
            case 401:
                throw APIError.unauthorized
            case 503:
                // AI not available - return empty result
                return AnalysisResponse(success: false, data: nil, error: "AI analysis not available")
            default:
                throw APIError.requestFailed(statusCode: httpResponse.statusCode)
            }
        } catch let error as APIError {
            throw error
        } catch {
            print("[APIClient] Analysis network error: \(error)")
            throw APIError.networkError(error)
        }
    }

    /// Upload an image for submission storage
    func uploadImage(_ imageData: Data, mimeType: String = "image/jpeg") async throws -> ImageUploadResponse {
        let processedPayload = prepareImagePayload(imageData: imageData, fallbackMimeType: mimeType)
        let boundary = UUID().uuidString

        guard let url = URL(string: baseURL + AppConfig.Endpoints.upload) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        if let token = getAuthToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"image.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(processedPayload.mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(processedPayload.data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        print("[APIClient] Uploading image: \(imageData.count) -> \(processedPayload.data.count) bytes")

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw APIError.networkError(URLError(.badServerResponse))
            }

            print("[APIClient] Upload response status: \(httpResponse.statusCode)")

            switch httpResponse.statusCode {
            case 200...299:
                return try decoder.decode(ImageUploadResponse.self, from: data)
            case 401:
                throw APIError.unauthorized
            default:
                throw APIError.requestFailed(statusCode: httpResponse.statusCode)
            }
        } catch let error as APIError {
            throw error
        } catch {
            print("[APIClient] Upload network error: \(error)")
            throw APIError.networkError(error)
        }
    }
}

private extension UIImage {
    func scaledDownIfNeeded(maxDimension: CGFloat) -> UIImage {
        let largestSide = max(size.width, size.height)
        guard largestSide > maxDimension else { return self }

        let scale = maxDimension / largestSide
        let targetSize = CGSize(
            width: size.width * scale,
            height: size.height * scale
        )
        return resized(to: targetSize)
    }

    func resized(to size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

// MARK: - Tesla Import

extension APIClient {
    /// Import Tesla trips to the user's account
    func importTeslaTrips(_ trips: [TeslaRide]) async throws -> TeslaImportResult {
        struct ImportRequest: Encodable {
            let trips: [TeslaRide]
        }

        return try await request(
            endpoint: "/api/import-trips",
            method: .post,
            body: ImportRequest(trips: trips)
        )
    }
}
