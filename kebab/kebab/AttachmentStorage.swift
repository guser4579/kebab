//
//  AttachmentStorage.swift
//  kebab
//

import Foundation
import UIKit
import Supabase

/// Journal images and file originals keep stable object keys; readers sign on demand.
final class AttachmentStorage {

    nonisolated static let imagesBucket = "entry-images"
    nonisolated static let filesBucket = "entry-files"
    nonisolated static let editorImagePrefix = "editor:"
    /// How long a signed URL to an original lasts.
    nonisolated static let signedURLLifetime = 3600

    private let supabase: SupabaseClient
    var currentUserID: UUID? { supabase.auth.currentSession?.user.id }

    init(supabase: SupabaseClient) {
        self.supabase = supabase
    }

    /// Uploads already-encoded JPEG payloads sequentially (max 4 per entry)
    /// and returns image attachments with their object keys, in the order
    /// given. The outbox stages bytes in exactly this format, so there is no
    /// second decode/encode (and no second lossy generation) at upload time.
    /// Safe to call again for the same entry: images that already landed on an
    /// earlier attempt count as uploaded.
    func uploadImageData(_ payloads: [Data], entryId: UUID, userId: UUID, privateMedia: Bool = false) async throws -> [EntryAttachment] {
        var attachments: [EntryAttachment] = []
        for (index, data) in payloads.enumerated() {
            guard supabase.auth.currentSession?.user.id == userId else { throw CancellationError() }
            let path = Self.imagePath(entryId: entryId, index: index, userId: userId)
            do {
                _ = try await supabase.storage
                    .from(privateMedia ? Self.filesBucket : Self.imagesBucket)
                    .upload(path, data: data, options: FileOptions(contentType: "image/jpeg"))
            } catch where Self.isDuplicateUpload(error) {
                // Landed on an earlier attempt, before a later step failed.
            }
            attachments.append(EntryAttachment(
                type: "image",
                url: privateMedia ? Self.editorImagePrefix + path : path,
                title: nil,
                favicon_url: nil,
                image_url: nil
            ))
        }
        return attachments
    }

    /// Derives from the pending entry and the image's position, so a retry lands
    /// on the same objects rather than leaving orphans. Lowercased to match the
    /// RLS folder check: Swift renders UUIDs uppercase but Postgres's
    /// auth.uid()::text is lowercase.
    nonisolated static func imagePath(entryId: UUID, index: Int, userId: UUID) -> String {
        "\(userId.uuidString.lowercased())/\(entryId.uuidString.lowercased())-\(index).jpg"
    }

    /// The SDK's form of `uploadSucceeded`'s duplicate: its error decoded from the
    /// body when that parses, a bare HTTP error when it doesn't.
    nonisolated static func isDuplicateUpload(_ error: Error) -> Bool {
        if let storage = error as? StorageError {
            return storage.statusCode == "409" || storage.error == "Duplicate"
        }
        if let http = error as? HTTPError {
            return http.response.statusCode == 409
        }
        return false
    }

    // MARK: - Files

    /// Object paths derive from the staged file's id, so a retry after a dropped
    /// connection or a failed insert lands on the same objects rather than
    /// leaving orphans. Lowercased to match the RLS folder check: Swift renders
    /// UUIDs uppercase but Postgres's auth.uid()::text is lowercase.
    nonisolated static func filePath(fileId: UUID, name: String, userId: UUID) -> String {
        let cleaned = (name as NSString).pathExtension.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let ext = cleaned.isEmpty ? "bin" : cleaned
        return "\(userId.uuidString.lowercased())/\(fileId.uuidString.lowercased()).\(ext)"
    }

    nonisolated static func thumbnailPath(fileId: UUID, userId: UUID) -> String {
        "\(userId.uuidString.lowercased())/\(fileId.uuidString.lowercased())-thumb.jpg"
    }

    /// Uploads a staged file (and its thumbnail) and returns its attachment.
    /// Safe to call again for the same file: objects that already landed on an
    /// earlier attempt count as uploaded.
    func uploadFile(_ file: PendingFile, fileURL: URL, thumbnailURL: URL?, userId: UUID, privateMedia: Bool = false) async throws -> EntryAttachment {
        let path = Self.filePath(fileId: file.id, name: file.name, userId: userId)
        try await upload(fileURL, owner: userId, to: Self.filesBucket, path: path, mime: file.mime)

        var thumbnailKey: String?
        if let thumbnailURL {
            let thumbPath = Self.thumbnailPath(fileId: file.id, userId: userId)
            try await upload(thumbnailURL, owner: userId, to: privateMedia ? Self.filesBucket : Self.imagesBucket,
                             path: thumbPath, mime: "image/jpeg")
            thumbnailKey = privateMedia ? Self.editorImagePrefix + thumbPath : thumbPath
        }

        return EntryAttachment(
            type: "file",
            url: path,
            title: nil,
            favicon_url: nil,
            image_url: nil,
            file: FileMetadata(
                path: path,
                name: file.name,
                mime: file.mime,
                size: file.size,
                kind: file.kind.rawValue,
                thumb_url: thumbnailKey,
                duration: file.duration,
                page_count: file.pageCount
            )
        )
    }

    /// Streams from disk. The SDK's file-URL upload encodes the whole multipart
    /// body into memory first, and it has no resumable upload, so this posts the
    /// raw bytes itself with `upload(for:fromFile:)`. There's no resuming a
    /// dropped upload: the next flush sends it again to the same path.
    private func upload(_ fileURL: URL, owner: UUID, to bucket: String, path: String, mime: String) async throws {
        let storage = supabase.storage.configuration
        var request = URLRequest(url: storage.url.appendingPathComponent("object/\(bucket)/\(path)"))
        request.httpMethod = "POST"
        for (field, value) in storage.headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let session = try await supabase.auth.session
        guard session.user.id == owner else { throw CancellationError() }
        let token = session.accessToken
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(mime, forHTTPHeaderField: "Content-Type")
        request.setValue("max-age=3600", forHTTPHeaderField: "Cache-Control")
        request.setValue("false", forHTTPHeaderField: "x-upsert")

        let (body, response) = try await URLSession.shared.upload(for: request, fromFile: fileURL)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard !Self.uploadSucceeded(status: status, body: body) else { return }
        // Status only: the path carries the user id.
        throw NSError(
            domain: "AttachmentStorage",
            code: status,
            userInfo: [NSLocalizedDescriptionKey: "Upload failed with status \(status)."]
        )
    }

    /// A duplicate means an earlier attempt landed. Storage reports it either as
    /// a real 409 or as a 400 with `"statusCode":"409"` in the body, depending on
    /// the route.
    nonisolated static func uploadSucceeded(status: Int, body: Data) -> Bool {
        if (200..<300).contains(status) || status == 409 { return true }
        struct Failure: Decodable { let statusCode: String? }
        return (try? JSONDecoder().decode(Failure.self, from: body))?.statusCode == "409"
    }

    /// A fresh short-lived URL to an original. Only ever created when the user
    /// opens a file or plays a video, never at render time.
    func signedURL(forPath path: String) async throws -> URL {
        try await supabase.storage
            .from(Self.filesBucket)
            .createSignedURL(path: path, expiresIn: Self.signedURLLifetime)
    }

    // MARK: - Cleanup

    func imageObject(_ reference: String) -> JournalImageObject? {
        guard let owner = supabase.auth.currentSession?.user.id else { return nil }
        return JournalImageObject(reference: reference, storageURL: supabase.storage.configuration.url,
                                  owner: owner.uuidString.lowercased(), allowsPrivateEditorImages: true)
    }

    // Other accounts' paths are supplied only by the authorized identity
    // projections. Keep this path parser separate from entry attachments.
    func profileAvatarObject(_ reference: String) -> JournalImageObject? {
        guard supabase.auth.currentSession != nil else { return nil }
        guard !reference.hasPrefix(Self.editorImagePrefix) else { return nil }
        if let own = imageObject(reference) { return own }
        let parts = reference.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let owner = UUID(uuidString: String(parts[0])),
              parts[1].hasPrefix("avatar-"), parts[1].hasSuffix(".jpg"),
              UUID(uuidString: String(parts[1].dropFirst(7).dropLast(4))) != nil else { return nil }
        return JournalImageObject(reference: reference, storageURL: supabase.storage.configuration.url,
                                  owner: owner.uuidString.lowercased())
    }

    static func objectPaths(for attachments: [EntryAttachment], storageURL: URL, owner: String) -> (images: [String], files: [String]) {
        var images: [String] = []
        var files: [String] = []
        for attachment in attachments {
            switch attachment.attachmentType {
            case .image:
                if let path = editorPath(attachment.url, owner: owner) { files.append(path) }
                else if let path = JournalImageObject(reference: attachment.url, storageURL: storageURL, owner: owner)?.path {
                    images.append(path)
                }
            case .file:
                guard let file = attachment.file else { continue }
                files.append(file.path)
                if let thumb = file.thumb_url {
                    if let path = editorPath(thumb, owner: owner) { files.append(path) }
                    else if let path = JournalImageObject(reference: thumb, storageURL: storageURL, owner: owner)?.path {
                        images.append(path)
                    }
                }
            case .link, nil:
                continue
            }
        }
        return (images, files)
    }

    nonisolated static func editorPath(_ reference: String, owner: String? = nil) -> String? {
        guard reference.hasPrefix(editorImagePrefix) else { return nil }
        let key = String(reference.dropFirst(editorImagePrefix.count))
        let parts = key.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, UUID(uuidString: String(parts[0])) != nil, parts[1].hasSuffix(".jpg"),
              owner.map({ parts[0].lowercased() == $0.lowercased() }) ?? true,
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-.".contains($0)) })
        else { return nil }
        return key
    }

    /// Discards local bytes after the server withdraws access to a thread.
    func evictDownloadedAttachments(for entry: Entry) {
        for attachment in entry.attachments ?? [] {
            if let file = attachment.file {
                FileCache.shared.evict(path: file.path)
                if let thumbnail = file.thumb_url { imageObject(thumbnail)?.evict() }
            } else if attachment.attachmentType == .image {
                imageObject(attachment.url)?.evict()
            }
        }
    }

    /// Physically removes the Storage objects behind a set of attachments. Call
    /// this ONLY once the database rows that referenced them are confirmed
    /// deleted — the bytes are the last copy, and a row that still exists must
    /// always resolve to a live object.
    ///
    /// Best-effort by design: the database is the source of truth, so a bucket
    /// failure here leaves an unreachable orphan rather than resurrecting content
    /// the user already deleted. Failures are logged, never thrown.
    func removeObjects(for attachments: [EntryAttachment]) async {
        guard let owner = supabase.auth.currentSession?.user.id else { return }
        let paths = Self.objectPaths(for: attachments, storageURL: supabase.storage.configuration.url, owner: owner.uuidString.lowercased())
        for path in paths.images { imageObject(path)?.evict() }
        for path in paths.files {
            FileCache.shared.evict(path: path)
            imageObject(Self.editorImagePrefix + path)?.evict()
        }
        await remove(paths.images, from: Self.imagesBucket)
        await remove(paths.files, from: Self.filesBucket)
    }

    private func remove(_ paths: [String], from bucket: String) async {
        guard !paths.isEmpty else { return }
        do {
            // An entry carries a handful of attachments at most, so this is
            // always one small request — no batching needed (unlike the
            // account-wide purge).
            let removed = try await supabase.storage
                .from(bucket)
                .remove(paths: paths)
            // Storage answers 200 with a SHORT list (often empty) when RLS
            // filters the DELETE — the call "succeeds" while removing nothing.
            // Without this check, cleanup silently no-ops forever.
            if removed.count < paths.count {
                print("Attachment cleanup removed \(removed.count)/\(paths.count) object(s) — check the \(bucket) select+delete policies on storage.objects")
            }
        } catch {
            // Observable but harmless. Deliberately logs the count and the
            // transport error only — never entry content.
            print("Attachment cleanup failed for \(paths.count) object(s) in \(bucket):", error.localizedDescription)
        }
    }

    nonisolated static func jpegData(
        from image: UIImage,
        maxDimension: CGFloat = 2048,
        quality: CGFloat = 0.8
    ) throws -> Data {
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let resized: UIImage
        if scale < 1 {
            let target = CGSize(width: size.width * scale, height: size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: target)
            resized = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
        } else {
            resized = image
        }
        guard let data = resized.jpegData(compressionQuality: quality) else {
            throw NSError(
                domain: "ImageStorage",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Couldn't encode image."]
            )
        }
        return data
    }
}
