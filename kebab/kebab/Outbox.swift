//
//  Outbox.swift
//  kebab
//

import Foundation
import UIKit

/// A file staged for sending. Its bytes and thumbnail live in the outbox, next
/// to the pending JSON, so they keep the same durability promise as images.
/// `id` also names its Storage objects, which is what makes retries idempotent.
nonisolated struct PendingFile: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let localFilename: String
    /// The original filename.
    let name: String
    let mime: String
    let size: Int64
    let kind: FileKind
    var thumbnailFilename: String? = nil
    var duration: Double? = nil
    var pageCount: Int? = nil
}

/// An entry composed on-device that hasn't reached the server yet.
///
/// `id` is client-generated and becomes the entry's server id on sync, which
/// makes retries idempotent: if a previous attempt actually landed before the
/// connection dropped, the duplicate-key rejection is treated as success.
nonisolated struct PendingEntry: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let content: String
    let collectionId: UUID?
    let imageFilenames: [String]
    /// Explicitly staged link (composer chip). Optional so entries queued by
    /// older builds still decode.
    var linkURL: String? = nil
    /// Optional so entries queued by older builds still decode.
    var files: [PendingFile]? = nil
    let createdAt: Date
    /// Present once a collection-targeted root is acknowledged. An empty
    /// array is a saved text-only root; nil also decodes older queue records.
    var savedAttachments: [EntryAttachment]? = nil
    var discussion: PendingDiscussionWrite? = nil
    var attachmentOrder: [UUID]? = nil
    var attempts: Int = 0
    /// True after repeated server rejections (not mere connectivity loss);
    /// surfaces the tappable warning state in the feed.
    var failed: Bool = false
    /// The account that authored this entry. Optional so entries queued by
    /// older builds still decode (nil = legacy, pre-binding). The flush
    /// refuses to upload an item whose author differs from the signed-in
    /// user, so a queued entry can never post into another account even if
    /// the sign-out purge races an in-flight flush.
    var authorUserId: UUID? = nil
}

enum OutboxPhotoError: Error {
    case unreadable
}

/// File-backed outbox: one JSON per pending entry plus its image files, with
/// attached files and their thumbnails in a `files` folder alongside.
/// Everything survives force-quit and reboot — the durability promise is
/// "nothing composed can be lost between your thumb and the server."
nonisolated final class OutboxStore: @unchecked Sendable {

    private let directory: URL
    private let writeAtomically: (Data, URL) throws -> Void

    private var filesDirectory: URL {
        directory.appendingPathComponent("files", isDirectory: true)
    }

    convenience init() {
        self.init(directory: FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent("kebab-outbox", isDirectory: true))
    }

    init(directory: URL, writeAtomically: @escaping (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }) {
        self.directory = directory
        self.writeAtomically = writeAtomically
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Unsent private drafts (and their staged JPEGs) must not travel to
        // iCloud/Finder backups: a restore onto another device could re-post
        // them, and they are cleartext personal content. They re-derive from
        // nothing — losing them on restore is the correct outcome.
        LocalStore.excludeFromBackup(directory)
    }

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    func loadAll() -> [PendingEntry] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        return files
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                (try? Data(contentsOf: url)).flatMap { try? decoder.decode(PendingEntry.self, from: $0) }
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // Reply records have their own directory. The root-entry drain never sees them.
    private func replyDirectory(owner: UUID) -> URL {
        directory.appendingPathComponent("replies", isDirectory: true)
            .appendingPathComponent(owner.uuidString, isDirectory: true)
    }

    func saveReply(_ reply: Entry) throws {
        let folder = replyDirectory(owner: reply.user_id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try writeAtomically(encoder.encode(reply), folder.appendingPathComponent("\(reply.id).json"))
    }

    func loadReplies(owner: UUID) -> [Entry] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: replyDirectory(owner: owner), includingPropertiesForKeys: nil
        )) ?? []
        return files.compactMap { url -> Entry? in
            guard let bytes = try? Data(contentsOf: url),
                  let reply = try? decoder.decode(Entry.self, from: bytes),
                  reply.user_id == owner, reply.parent_id != nil, reply.root_id != nil,
                  url.lastPathComponent == "\(reply.id).json" else { return nil }
            return reply
        }.sorted { ($0.created_at, $0.id.uuidString) < ($1.created_at, $1.id.uuidString) }
    }

    func removeConfirmedReply(_ reply: Entry) throws {
        try FileManager.default.removeItem(at: replyDirectory(owner: reply.user_id)
            .appendingPathComponent("\(reply.id).json"))
    }

    private func checklistURL(owner: UUID) -> URL {
        directory.appendingPathComponent("checklists", isDirectory: true)
            .appendingPathComponent(owner.uuidString + ".json")
    }

    func loadChecklistChanges(owner: UUID) -> [SharedChecklistChange] {
        guard let data = try? Data(contentsOf: checklistURL(owner: owner)) else { return [] }
        return (try? decoder.decode([SharedChecklistChange].self, from: data)) ?? []
    }

    func saveChecklistChanges(_ changes: [SharedChecklistChange], owner: UUID) throws {
        let file = checklistURL(owner: owner)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writeAtomically(encoder.encode(changes), file)
    }

    private func resurfaceURL(owner: UUID) -> URL {
        directory.appendingPathComponent("resurfaces", isDirectory: true)
            .appendingPathComponent(owner.uuidString + ".json")
    }

    func loadResurfaces(owner: UUID) -> [PendingResurface] {
        guard let data = try? Data(contentsOf: resurfaceURL(owner: owner)) else { return [] }
        return (try? decoder.decode([PendingResurface].self, from: data)) ?? []
    }

    func saveResurfaces(_ actions: [PendingResurface], owner: UUID) throws {
        let file = resurfaceURL(owner: owner)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writeAtomically(encoder.encode(actions), file)
    }

    // Draft records share the queue format and directory. Only .json records
    // drain. Renaming an owner's .draft is the commit point for a photo send.
    private func draftURL(owner: UUID, scope: String? = nil) -> URL {
        directory.appendingPathComponent(draftName(owner: owner, scope: scope) + ".draft")
    }

    func loadPhotoDraft(owner: UUID, scope: String? = nil) throws -> PendingEntry? {
        let data: Data
        do { data = try Data(contentsOf: draftURL(owner: owner, scope: scope)) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        let draft = try decoder.decode(PendingEntry.self, from: data)
        guard draft.authorUserId == owner else { throw CocoaError(.fileReadCorruptFile) }
        return draft
    }

    func writePhotoDraft(_ draft: PendingEntry, owner: UUID, scope: String? = nil) throws {
        let url = draftURL(owner: owner, scope: scope)
        if draft.imageFilenames.isEmpty {
            try FileManager.default.removeItem(at: url)
        } else {
            try writeAtomically(encoder.encode(draft), url)
        }
    }

    /// Stages pre-encoded images: attach time already produced upload-ready
    /// JPEG bytes, so send-time staging is just small file writes — no
    /// resize, no encode, no main-thread image work.
    /// Files were staged at attach time, so they're only referenced here.
    @MainActor
    func enqueue(content: String, images: [PendingImage], files: [PendingFile] = [], linkURL: String?, collectionId: UUID?, authorUserId: UUID?, photoDraft: PendingEntry? = nil, photoScope: String? = nil,
                 discussion: PendingDiscussionWrite? = nil, attachmentOrder: [UUID]? = nil) throws -> PendingEntry {
        if let photoDraft {
            guard images.isEmpty, !photoDraft.imageFilenames.isEmpty, let owner = authorUserId,
                  owner == photoDraft.authorUserId, let saved = try loadPhotoDraft(owner: owner, scope: photoScope),
                  saved.id == photoDraft.id, saved.imageFilenames == photoDraft.imageFilenames else {
                throw OutboxPhotoError.unreadable
            }
        }
        let id = photoDraft?.id ?? UUID()
        var filenames: [String] = []
        do {
            for (index, image) in images.enumerated() {
                let filename = "\(id.uuidString)-\(index).jpg"
                try writeAtomically(image.jpegData, imageURL(for: filename))
                filenames.append(filename)
            }
            var pending = PendingEntry(
                id: id,
                content: content,
                collectionId: collectionId,
                imageFilenames: photoDraft?.imageFilenames ?? filenames,
                linkURL: linkURL,
                files: files.isEmpty ? nil : files,
                createdAt: Date(),
                authorUserId: authorUserId
            )
            pending.discussion = discussion
            pending.attachmentOrder = attachmentOrder
            if photoDraft != nil, let owner = authorUserId {
                try writePhotoDraft(pending, owner: owner, scope: photoScope)
                try FileManager.default.moveItem(at: draftURL(owner: owner, scope: photoScope), to: jsonURL(for: id))
            } else {
                try persist(pending)
            }
            for (image, filename) in zip(images, filenames) {
                ImageCache.insert(image.image, for: imageURL(for: filename))
            }
            return pending
        } catch {
            // These JPEGs belong to this attempt. The editable draft still owns its staged files.
            for filename in filenames {
                try? FileManager.default.removeItem(at: imageURL(for: filename))
            }
            throw error
        }
    }

    func remove(_ pending: PendingEntry) {
        try? removeRecord(pending)
        removePayloads(pending)
    }

    func removeRecord(_ pending: PendingEntry) throws {
        try FileManager.default.removeItem(at: jsonURL(for: pending.id))
    }

    func removePayloads(_ pending: PendingEntry) {
        for filename in pending.imageFilenames {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(filename))
        }
        for file in pending.files ?? [] {
            removeStaged(file)
        }
    }

    /// The staged bytes, exactly as written at enqueue — already resized and
    /// JPEG-encoded, i.e. the upload payload itself.
    func loadImageDatas(for pending: PendingEntry) throws -> [Data] {
        try pending.imageFilenames.map { filename in
            guard let data = try? Data(contentsOf: imageURL(for: filename)), !data.isEmpty else {
                throw OutboxPhotoError.unreadable
            }
            return data
        }
    }

    /// file:// URL for a pending image — CachedAsyncImage renders these
    /// directly, so offline entries show their photos at full parity.
    func imageURL(for filename: String) -> URL {
        directory.appendingPathComponent(filename)
    }

    // MARK: Files

    /// Where a staged file's bytes live. The filename is `{id}.{ext}`, so the
    /// original name can't collide or reach outside the folder, and an attached
    /// `.json` can't be mistaken for a pending entry.
    func stagedFileURL(id: UUID, name: String) -> URL {
        let ext = (name as NSString).pathExtension
        let base = filesDirectory.appendingPathComponent(id.uuidString)
        return ext.isEmpty ? base : base.appendingPathExtension(ext)
    }

    /// file:// URL of a staged file or thumbnail.
    func fileURL(for filename: String) -> URL {
        filesDirectory.appendingPathComponent(filename)
    }

    /// Copies into the outbox and returns the size. `copyItem` clones or streams,
    /// so a 50 MB file is never held in memory. The caller keeps any security
    /// scope open until this returns.
    func stageCopy(of source: URL, id: UUID, name: String) throws -> Int64 {
        try FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
        let destination = stagedFileURL(id: id, name: name)
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { readable in
            do {
                try FileManager.default.copyItem(at: readable, to: destination)
            } catch {
                copyError = error
            }
        }
        if let failure = coordinationError ?? copyError { throw failure }
        return try fileSize(at: destination)
    }

    /// Size of a file already written to `stagedFileURL`.
    func adoptStaged(at url: URL, id: UUID, name: String) throws -> Int64 {
        try fileSize(at: url)
    }

    func prepareFilesDirectory() {
        try? FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
    }

    func writeThumbnail(_ jpeg: Data, id: UUID) throws -> String {
        try FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)
        let filename = "\(id.uuidString)-thumb.jpg"
        try jpeg.write(to: fileURL(for: filename), options: .atomic)
        return filename
    }

    func removeStaged(_ file: PendingFile) {
        try? FileManager.default.removeItem(at: fileURL(for: file.localFilename))
        if let thumbnail = file.thumbnailFilename {
            try? FileManager.default.removeItem(at: fileURL(for: thumbnail))
        }
    }

    /// Removes a file whose staging never finished, by its id prefix.
    func removeStaged(id: UUID) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: filesDirectory.path)) ?? []
        for name in names where name.hasPrefix(id.uuidString) {
            try? FileManager.default.removeItem(at: fileURL(for: name))
        }
    }

    private func draftName(owner: UUID, scope: String?) -> String {
        [owner.uuidString, scope].compactMap { $0 }.joined(separator: "-")
    }

    private func draftFilesURL(owner: UUID, scope: String?) -> URL {
        directory.appendingPathComponent(draftName(owner: owner, scope: scope) + ".draftfiles")
    }

    func draftFiles(owner: UUID, scope: String?) -> [PendingFile] {
        let committedFiles = Set(loadAll().filter { $0.authorUserId == owner }.flatMap { $0.files ?? [] }.map(\.id))
        return readDraftFiles(draftFilesURL(owner: owner, scope: scope)).filter {
            !committedFiles.contains($0.id) && FileManager.default.fileExists(atPath: fileURL(for: $0.localFilename).path)
        }
    }

    private func readDraftFiles(_ url: URL) -> [PendingFile] {
        guard let bytes = try? Data(contentsOf: url) else { return [] }
        return (try? decoder.decode([PendingFile].self, from: bytes)) ?? []
    }

    func writeDraftFiles(_ files: [PendingFile], owner: UUID, scope: String?) throws {
        let url = draftFilesURL(owner: owner, scope: scope)
        if files.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        } else {
            try writeAtomically(encoder.encode(files), url)
        }
    }

    private func draftRecords(withExtension ext: String) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == ext }
    }

    /// Retain staged bytes referenced by either an editable draft or a committed write.
    func sweepOrphanedFiles(keeping pending: [PendingEntry]) {
        var referenced = Set<String>()
        for file in pending.flatMap({ $0.files ?? [] }) + draftRecords(withExtension: "draftfiles").flatMap(readDraftFiles) {
            referenced.insert(file.localFilename)
            if let thumbnail = file.thumbnailFilename { referenced.insert(thumbnail) }
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: filesDirectory.path)) ?? []
        for name in names where !referenced.contains(name) {
            try? FileManager.default.removeItem(at: fileURL(for: name))
        }
    }

    private func fileSize(at url: URL) throws -> Int64 {
        Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
    }

    /// Retire only records attributed to the account whose session ended.
    /// Mirror purge's scope, including media-only drafts and mutations.
    func hasPendingWork(owner: UUID) -> Bool {
        if loadAll().contains(where: { $0.authorUserId == owner }) ||
            !loadReplies(owner: owner).isEmpty || !loadChecklistChanges(owner: owner).isEmpty ||
            !loadResurfaces(owner: owner).isEmpty { return true }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return true }
        return names.contains {
            $0.hasPrefix(owner.uuidString) && ($0.hasSuffix(".draft") || $0.hasSuffix(".draftfiles"))
        }
    }

    func purge(owner: UUID) {
        for entry in loadAll() where entry.authorUserId == owner { remove(entry) }
        for url in draftRecords(withExtension: "draft") where url.lastPathComponent.hasPrefix(owner.uuidString) {
            if let bytes = try? Data(contentsOf: url), let draft = try? decoder.decode(PendingEntry.self, from: bytes),
               draft.authorUserId == owner { removePayloads(draft) }
            try? FileManager.default.removeItem(at: url)
        }
        for url in draftRecords(withExtension: "draftfiles") where url.lastPathComponent.hasPrefix(owner.uuidString) {
            for file in readDraftFiles(url) { removeStaged(file) }
            try? FileManager.default.removeItem(at: url)
        }
        try? FileManager.default.removeItem(at: replyDirectory(owner: owner))
        try? FileManager.default.removeItem(at: checklistURL(owner: owner))
        try? FileManager.default.removeItem(at: resurfaceURL(owner: owner))
    }

    /// Reset an entire outbox, including unowned legacy records.
    func purgeAll() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
    }

    func persist(_ pending: PendingEntry) throws {
        let data = try encoder.encode(pending)
        try writeAtomically(data, jsonURL(for: pending.id))
    }

    private func jsonURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }
}

/// Irreversible user intent is separated from the editable draft. An edit
/// targets the original entry even though its upload and receipt have a new ID.
nonisolated struct PendingDiscussionWrite: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case reply, edit }
    let kind: Kind
    var entry: Entry
    var retained: [EntryAttachment] = []
}
