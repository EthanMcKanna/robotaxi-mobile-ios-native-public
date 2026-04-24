//
//  CachedAsyncImage.swift
//  Robotaxi Tracker
//
//  Cached image loader for vehicle images with explicit caching support
//  Drop-in replacement for AsyncImage with better cache control
//

import SwiftUI

// MARK: - In-Memory Image Cache

/// Fast in-memory cache for decoded UIImages to avoid repeated decoding
final class ImageMemoryCache: @unchecked Sendable {
    static let shared = ImageMemoryCache()

    private let cache = NSCache<NSString, UIImage>()
    private let lock = NSLock()

    private init() {
        cache.countLimit = 100 // Max 100 images
        cache.totalCostLimit = 50 * 1024 * 1024 // 50MB
    }

    func get(_ key: String) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        return cache.object(forKey: key as NSString)
    }

    func set(_ key: String, image: UIImage) {
        lock.lock()
        defer { lock.unlock() }
        let cost = Int(image.size.width * image.size.height * 4)
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }
}

// MARK: - Cached Async Image

struct CachedAsyncImage<Content: View>: View {
    let url: URL?
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @State private var phase: AsyncImagePhase = .empty

    var body: some View {
        content(phase)
            .task(id: url) {
                await loadImage()
            }
    }

    private func loadImage() async {
        guard let url = url else {
            phase = .failure(URLError(.badURL))
            return
        }

        let cacheKey = url.absoluteString

        // 1. Check in-memory cache first (fastest - already decoded)
        if let cachedImage = ImageMemoryCache.shared.get(cacheKey) {
            phase = .success(Image(uiImage: cachedImage))
            return
        }

        // 2. Check URLCache (disk cache)
        let request = URLRequest(url: url)
        if let cachedResponse = URLCache.shared.cachedResponse(for: request) {
            // Decode on background thread to avoid blocking UI
            if let image = await decodeImage(from: cachedResponse.data) {
                ImageMemoryCache.shared.set(cacheKey, image: image)
                phase = .success(Image(uiImage: image))
                return
            }
        }

        // 3. Load from network
        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            // Cache the response
            if let httpResponse = response as? HTTPURLResponse {
                let cachedResponse = CachedURLResponse(response: httpResponse, data: data)
                URLCache.shared.storeCachedResponse(cachedResponse, for: request)
            }

            if let image = await decodeImage(from: data) {
                ImageMemoryCache.shared.set(cacheKey, image: image)
                phase = .success(Image(uiImage: image))
            } else {
                phase = .failure(URLError(.badServerResponse))
            }
        } catch {
            phase = .failure(error)
        }
    }

    /// Decode image data on a background thread
    private func decodeImage(from data: Data) async -> UIImage? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                // Downscale large images for better performance
                let options: [CFString: Any] = [
                    kCGImageSourceShouldCache: false,
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 400 // Max dimension for thumbnails
                ]

                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                    // Fall back to regular decoding if thumbnail fails
                    continuation.resume(returning: UIImage(data: data))
                    return
                }

                let image = UIImage(cgImage: cgImage)
                continuation.resume(returning: image)
            }
        }
    }
}
