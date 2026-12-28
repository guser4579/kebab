import Foundation

nonisolated struct MultiplayerPendingReply: Codable, Equatable, Sendable, Identifiable {
    let mutationID: UUID
    let entryID: UUID
    let authorID: UUID
    let parentID: UUID
    let rootID: UUID
    let shareContextID: UUID
    let depth: Int
    let content: String
    let createdAt: Date
    var attempts: Int

    var id: UUID { mutationID }

    var request: MultiplayerReplyRequest {
        MultiplayerReplyRequest(
            mutationID: mutationID,
            entryID: entryID,
            authorID: authorID,
            parentID: parentID,
            rootID: rootID,
            shareContextID: shareContextID,
            depth: depth,
            content: content,
            createdAt: createdAt
        )
    }
}

/// One atomic JSON record per pending reply. Records are bound to an author,
/// excluded from backups, and removed only after the server acknowledges the
/// stable mutation/entry identity. Failed text therefore survives relaunches,
/// offline periods and lost acknowledgements.
nonisolated final class MultiplayerReplyOutbox: @unchecked Sendable {
    private let directory: URL
    private let writeAtomically: (Data, URL) throws -> Void
    private let lock = NSLock()

    convenience init() {
        self.init(directory: FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent("kebab-multiplayer-outbox", isDirectory: true))
    }

    init(
        directory: URL,
        writeAtomically: @escaping (Data, URL) throws -> Void = { data, url in
            try data.write(to: url, options: .atomic)
        }
    ) {
        self.directory = directory
        self.writeAtomically = writeAtomically
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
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

    func save(_ pending: MultiplayerPendingReply) throws {
        try lock.withLock {
            let folder = ownerDirectory(pending.authorID)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try writeAtomically(encoder.encode(pending), recordURL(pending.mutationID, owner: pending.authorID))
        }
    }

    func load(owner: UUID) -> [MultiplayerPendingReply] {
        lock.withLock {
            let folder = ownerDirectory(owner)
            let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            return urls.compactMap { url in
                guard url.pathExtension == "json",
                      let data = try? Data(contentsOf: url),
                      let pending = try? decoder.decode(MultiplayerPendingReply.self, from: data),
                      pending.authorID == owner,
                      url.deletingPathExtension().lastPathComponent == pending.mutationID.uuidString
                else { return nil }
                return pending
            }.sorted {
                if $0.createdAt == $1.createdAt { return $0.mutationID.uuidString < $1.mutationID.uuidString }
                return $0.createdAt < $1.createdAt
            }
        }
    }

    func remove(_ pending: MultiplayerPendingReply) {
        lock.withLock {
            try? FileManager.default.removeItem(at: recordURL(pending.mutationID, owner: pending.authorID))
        }
    }

    func purge(owner: UUID) {
        lock.withLock {
            try? FileManager.default.removeItem(at: ownerDirectory(owner))
        }
    }

    private func ownerDirectory(_ owner: UUID) -> URL {
        directory.appendingPathComponent("replies", isDirectory: true)
            .appendingPathComponent(owner.uuidString, isDirectory: true)
    }

    private func recordURL(_ mutationID: UUID, owner: UUID) -> URL {
        ownerDirectory(owner).appendingPathComponent(mutationID.uuidString).appendingPathExtension("json")
    }
}
