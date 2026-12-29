// Legacy images and avatars use entry-images. Editor discussion images use private Storage.
import Supabase
import SwiftUI

struct JournalImageObject: Equatable {
    let path: String
    let cacheURL: URL
    private let legacyURL: URL?
    private let bucket: String
    private let reference: String

    init?(reference: String, storageURL: URL, owner: String, allowsPrivateEditorImages: Bool = false) {
        if allowsPrivateEditorImages, let privatePath = AttachmentStorage.editorPath(reference) {
            self.reference = reference
            path = privatePath
            legacyURL = nil
            bucket = AttachmentStorage.filesBucket
            cacheURL = storageURL.appendingPathComponent("object/authenticated/\(bucket)/\(privatePath)")
            return
        }
        let publicBase = storageURL.appendingPathComponent("object/public/\(AttachmentStorage.imagesBucket)")
        let prefix = publicBase.absoluteString + "/"
        let key: String
        if reference.hasPrefix(prefix) {
            let encoded = reference.dropFirst(prefix.count).prefix { $0 != "?" && $0 != "#" }
            guard let decoded = String(encoded).removingPercentEncoding else { return nil }
            key = decoded
        } else {
            key = reference
        }
        let parts = key.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].lowercased() == owner.lowercased(), !parts[1].isEmpty,
              parts[1] != ".", parts[1] != "..",
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) })
        else { return nil }
        path = key
        self.reference = key
        bucket = AttachmentStorage.imagesBucket
        legacyURL = publicBase.appendingPathComponent(key)
        cacheURL = storageURL.appendingPathComponent("object/authenticated/\(AttachmentStorage.imagesBucket)/\(key)")
    }

    enum LoadResult {
        case image(UIImage)
        case missing
        case retryable

        var image: UIImage? {
            if case let .image(value) = self { return value }
            return nil
        }
    }

    private static var loads: [URL: Task<LoadResult, Never>] = [:]

    static func cancelPendingLoads() {
        for task in loads.values { task.cancel() }
        loads.removeAll()
    }

    func evict() {
        Self.loads.removeValue(forKey: cacheURL)?.cancel()
        for url in [cacheURL, legacyURL].compactMap({ $0 }) {
            ImageCache.shared.removeObject(forKey: url as NSURL)
            ImageDiskCache.remove(for: url)
            URLCache.shared.removeCachedResponse(for: URLRequest(url: url))
        }
    }

    // Transport URLs are ephemeral. Only the stable, owner-scoped identity is cached.
    private static let transport: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    func load(using client: SupabaseClient) async -> LoadResult {
        await loadResult(using: client, profileAvatar: false)
    }

    func loadAvatar(using client: SupabaseClient) async -> LoadResult {
        await loadResult(using: client, profileAvatar: true)
    }

    private func loadResult(using client: SupabaseClient, profileAvatar: Bool) async -> LoadResult {
        guard let viewer = client.auth.currentSession?.user.id,
              canLoad(using: client, viewer: viewer, profileAvatar: profileAvatar) else { return .retryable }
        if let cached = ImageCache.shared.object(forKey: cacheURL as NSURL) { return .image(cached) }
        if profileAvatar, ImageLoadFailures.contains(cacheURL) { return .missing }
        if let running = Self.loads[cacheURL] { return await running.value }
        let task = Task {
            let result = await read(using: client, viewer: viewer, profileAvatar: profileAvatar)
            if !Task.isCancelled {
                if profileAvatar, case .missing = result, canLoad(using: client, viewer: viewer, profileAvatar: true) {
                    ImageLoadFailures.recordMiss(cacheURL, for: 15)
                }
                Self.loads[cacheURL] = nil
            }
            return result
        }
        Self.loads[cacheURL] = task
        return await task.value
    }

    private func canLoad(using client: SupabaseClient, viewer: UUID, profileAvatar: Bool) -> Bool {
        guard client.auth.currentSession?.user.id == viewer else { return false }
        let storage = AttachmentStorage(supabase: client)
        return (profileAvatar ? storage.profileAvatarObject(reference) : storage.imageObject(reference)) == self
    }

    private func read(using client: SupabaseClient, viewer: UUID, profileAvatar: Bool) async -> LoadResult {
        func current() -> Bool {
            !Task.isCancelled && canLoad(using: client, viewer: viewer, profileAvatar: profileAvatar)
        }
        let disk = await Task.detached(priority: .userInitiated) {
            (ImageDiskCache.read(for: cacheURL) ?? legacyURL.flatMap(ImageDiskCache.read(for:))).flatMap {
                ImageDecode.downsampled($0)
            }
        }.value
        guard current() else { return .retryable }
        if let disk {
            ImageCache.insert(disk, for: cacheURL)
            return .image(disk)
        }
        do {
            for attempt in 0..<2 {
                let signed = try await client.storage.from(bucket)
                    .createSignedURL(path: path, expiresIn: AttachmentStorage.signedURLLifetime)
                guard current() else { return .retryable }
                let (bytes, response) = try await Self.transport.data(from: signed)
                guard current(), let http = response as? HTTPURLResponse else { return .retryable }
                if attempt == 0, [400, 401, 403].contains(http.statusCode) { continue }
                switch http.statusCode {
                case 403, 404, 410: return .missing
                case 200..<300: break
                default: return .retryable
                }
                let decoded = await Task.detached(priority: .userInitiated) {
                    ImageDecode.downsampled(bytes)
                }.value
                guard current() else { return .retryable }
                guard let decoded else { return .missing }
                ImageDiskCache.enqueueJournalWrite(bytes, for: cacheURL)
                ImageCache.insert(decoded, for: cacheURL)
                return .image(decoded)
            }
        } catch let error as StorageError {
            if ["403", "404", "410"].contains(error.statusCode ?? "") ||
                error.message.lowercased() == "object not found" { return .missing }
        } catch { }
        return .retryable
    }
}

enum JournalImagePhase {
    case loading
    case result(JournalImageObject.LoadResult)
}

struct JournalImage<Content: View>: View {
    let reference: String
    @ViewBuilder let content: (JournalImagePhase, @escaping () -> Void) -> Content
    @Environment(\.supabase) private var client
    @State private var attempt = 0
    @State private var loaded: (request: Request, result: JournalImageObject.LoadResult)?

    private struct Request: Equatable {
        let key: URL?
        let viewer: UUID?
        let attempt: Int
    }

    var body: some View {
        let object = client.flatMap { AttachmentStorage(supabase: $0).imageObject(reference) }
        let local = URL(string: reference).flatMap { $0.isFileURL ? $0 : nil }
        let key = object?.cacheURL ?? local
        let request = Request(key: key, viewer: client?.auth.currentSession?.user.id, attempt: attempt)
        let cached = key.flatMap { ImageCache.shared.object(forKey: $0 as NSURL) }
        let phase: JournalImagePhase = if let cached { .result(.image(cached)) }
            else if let loaded, loaded.request == request { .result(loaded.result) }
            else if key == nil { .result(.missing) }
            else { .loading }
        content(phase) { attempt += 1 }
            .task(id: request) {
                let result: JournalImageObject.LoadResult
                if let object, let client {
                    result = await object.load(using: client)
                } else if let local {
                    result = await CachedAsyncImage.fetch(local).map(JournalImageObject.LoadResult.image) ?? .missing
                } else { return }
                guard !Task.isCancelled, client?.auth.currentSession?.user.id == request.viewer else { return }
                loaded = (request, result)
            }
    }
}

struct JournalThumbnail: View {
    let reference: String
    var showsFailure = false

    var body: some View {
        JournalImage(reference: reference) { phase, _ in
            switch phase {
            case .result(.image(let image)):
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            case .result where showsFailure:
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.system(size: 22))
                    .foregroundStyle(Style.Color.icon)
                    .accessibilityHidden(true)
            default:
                Color.clear
            }
        }
    }
}
