//
//  CachedAsyncImage.swift
//  kebab
//

import CryptoKit
import ImageIO
import SwiftUI
import UIKit

/// In-memory image cache shared by all feed imagery. AsyncImage refetches
/// every time a lazy row recycles, which made link previews flicker in and
/// out of the feed; a cache makes an image load once and render instantly
/// forever after.
enum ImageCache {
    static let shared: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    /// The ONE cost metric for this cache: the decoded bitmap footprint.
    /// Every insertion goes through here so the 64MB budget means what it
    /// says (JPEG byte counts undercounted real memory ~10x).
    static func insert(_ image: UIImage, for url: URL) {
        let cost = Int(image.size.width * image.scale * image.size.height * image.scale * 4)
        shared.setObject(image, forKey: url as NSURL, cost: cost)
    }
}

/// Downsampled decoding via ImageIO: never materializes more pixels than the
/// cap (the 2048pt upload ceiling — entry images lose nothing, oversized
/// og:images stop costing ~16MB+ each). Pure function, safe off-main; call
/// it from a detached task so row decodes never touch the main thread.
nonisolated enum ImageDecode {
    static func downsampled(_ data: Data, maxPixel: CGFloat = 2048) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

/// Disk layer under the memory cache: downloaded image bytes persist across
/// launches (in Caches, so the system may purge under pressure), keyed by a
/// hash of the URL. A cold launch renders yesterday's images from disk
/// instead of redownloading every visible row. Pure functions, safe off-main.
nonisolated enum ImageDiskCache {
    private static let directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kebab-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    private static func fileURL(for remote: URL) -> URL {
        let digest = SHA256.hash(data: Data(remote.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name)
    }

    static func read(for remote: URL) -> Data? {
        try? Data(contentsOf: fileURL(for: remote))
    }

    private static func write(_ data: Data, for remote: URL) {
        guard data.count <= perImageLimit else { return }
        try? data.write(to: fileURL(for: remote), options: .atomic)
        trim(directory: directory)
    }

    static let perImageLimit = 24 * 1024 * 1024

    static func trim(directory: URL, budget: Int = 128 * 1024 * 1024, fileLimit: Int = 1024) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles) else { return }
        let dated = files.compactMap { url -> (URL, Int, Date)? in
            guard let info = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, info.fileSize ?? 0, info.contentModificationDate ?? .distantPast)
        }.sorted { $0.2 > $1.2 }
        let cutoff = Date().addingTimeInterval(-30 * 86400)
        var kept = 0
        for (index, item) in dated.enumerated() {
            if index >= fileLimit || item.2 < cutoff || kept + item.1 > budget {
                try? FileManager.default.removeItem(at: item.0)
            } else {
                kept += item.1
            }
        }
    }

    // Order journal writes against entry deletion and sign-out without doing JPEG I/O on the UI thread.
    private static let journalWrites = DispatchQueue(label: "kebab.journal-image-cache", qos: .utility)

    static func enqueueJournalWrite(_ data: Data, for remote: URL) {
        journalWrites.async { write(data, for: remote) }
    }

    static func remove(for remote: URL) {
        journalWrites.sync { try? FileManager.default.removeItem(at: fileURL(for: remote)) }
    }

    /// Deletes every cached image byte. Called when a session definitively
    /// ends so one account's entry/avatar imagery cannot linger on disk into
    /// the next account (the memory cache and URLCache are cleared alongside).
    static func removeAll() {
        journalWrites.sync {} // Finish accepted writes before the session purge.
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
    }
}

/// Briefly suppress repeated requests for missing resources in the current session.
enum ImageLoadFailures {
    private static var misses: [URL: Date] = [:]
    private(set) static var generation = UUID()

    static func reset() {
        generation = UUID()
        misses.removeAll()
    }

    static func contains(_ url: URL) -> Bool { (misses[url] ?? .distantPast) > Date() }

    static func record(_ url: URL, status: Int) {
        guard status == 404 || status == 410 else { return }
        recordMiss(url, for: 60)
    }

    static func recordMiss(_ url: URL, for duration: TimeInterval) {
        if misses.count >= 1024 { misses.removeAll() }
        misses[url] = Date().addingTimeInterval(duration)
    }
}

/// Drop-in AsyncImage replacement backed by ImageCache, with one retry on
/// transient network failure. Renders synchronously from cache when possible
/// (no placeholder flash on recycled rows).
struct CachedAsyncImage: View {

    let url: URL?
    var contentMode: ContentMode = .fill
    /// Show a spinner while loading (full-screen viewer); rows keep a quiet
    /// placeholder.
    var showsSpinner: Bool = false

    // Cache only through the session-fenced image stores. A retired network
    // request must not repopulate the shared URL cache after logout.
    private static let transport: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    @State private var loaded: (url: URL, image: UIImage)?

    init(url: URL?, contentMode: ContentMode = .fill, showsSpinner: Bool = false) {
        self.url = url
        self.contentMode = contentMode
        self.showsSpinner = showsSpinner
    }

    var body: some View {
        Group {
            if let url, let image = loaded?.url == url ? loaded?.image : ImageCache.shared.object(forKey: url as NSURL) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if showsSpinner {
                ProgressView()
                    .tint(Style.Color.secondary)
            } else {
                Color.clear
            }
        }
        .task(id: url) {
            await load()
        }
    }

    private func load() async {
        guard let url else { loaded = nil; return }
        let image = await Self.fetch(url)
        guard !Task.isCancelled else { return }
        loaded = image.map { (url, $0) }
    }

    /// Cache-through fetch shared with LinkFavicon: memory cache → disk
    /// cache → network (one retry on transient failure). Returns nil on
    /// definitive failure or cancellation; definitive failures are recorded
    /// in ImageLoadFailures so they aren't re-requested this session.
    static func fetch(_ url: URL) async -> UIImage? {
        let generation = ImageLoadFailures.generation
        func current() -> Bool { !Task.isCancelled && generation == ImageLoadFailures.generation }
        if let cached = ImageCache.shared.object(forKey: url as NSURL) {
            return cached
        }
        if ImageLoadFailures.contains(url) { return nil }

        // Local file (pending outbox images): plain read + downsampled decode
        // off-main. File URLs never produce HTTPURLResponse, so they must not
        // go through the network branch below.
        if url.isFileURL {
            let loaded = await Task.detached(priority: .userInitiated) {
                (try? Data(contentsOf: url)).flatMap { ImageDecode.downsampled($0) }
            }.value
            guard current() else { return nil }
            if let loaded {
                ImageCache.insert(loaded, for: url)
            }
            return loaded
        }

        // Disk layer: bytes fetched in an earlier session decode off-main —
        // a cold launch never redownloads what it already has.
        let diskLoaded = await Task.detached(priority: .userInitiated) {
            ImageDiskCache.read(for: url).flatMap { ImageDecode.downsampled($0) }
        }.value
        guard current() else { return nil }
        if let diskLoaded {
            ImageCache.insert(diskLoaded, for: url)
            return diskLoaded
        }

        for attempt in 0..<2 {
            do {
                let (file, response) = try await transport.download(from: url)
                defer { try? FileManager.default.removeItem(at: file) }
                guard current(), let http = response as? HTTPURLResponse else { return nil }
                guard (200..<300).contains(http.statusCode) else {
                    ImageLoadFailures.record(url, status: http.statusCode)
                    return nil
                }
                let decoded = await Task.detached(priority: .userInitiated) { () -> (Data, UIImage)? in
                    guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                          size <= ImageDiskCache.perImageLimit,
                          let data = try? Data(contentsOf: file, options: .mappedIfSafe),
                          let image = ImageDecode.downsampled(data) else { return nil }
                    return (data, image)
                }.value
                guard current(), let (data, loaded) = decoded else { return nil }
                ImageDiskCache.enqueueJournalWrite(data, for: url)
                ImageCache.insert(loaded, for: url)
                return loaded
            } catch is CancellationError {
                // Fast scrolling cancels row tasks — not a failure, no retry.
                return nil
            } catch let error as URLError where error.code == .cancelled {
                return nil
            } catch {
                if attempt == 0 {
                    try? await Task.sleep(for: .milliseconds(400))
                    if Task.isCancelled { return nil }
                }
            }
        }
        return nil
    }
}
