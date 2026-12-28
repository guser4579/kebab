import Foundation
import Supabase

final class EntryRepository {

    private let supabase: SupabaseClient
    private let multiplayerEnabled: Bool

    init(supabase: SupabaseClient, multiplayerEnabled: Bool = false) {
        self.supabase = supabase
        self.multiplayerEnabled = multiplayerEnabled
    }

    private var readTable: String { multiplayerEnabled ? "multiplayer_entries_with_identity" : "entries" }

    private var columns: String {
        let base = "id,user_id,parent_id,root_id,depth,content,created_at,pinned_at,is_content_hidden,resurface_count,fire_count,attachments"
        return multiplayerEnabled ? base + ",share_context_id,revision,updated_at,deleted_at,deleted_by,mutation_id,identity" : base
    }

    /// Returns entries belonging to `collectionId` ordered by when they were added to the collection.
    /// Requires the `get_collection_entries` Postgres function (see backend/query contract notes).
    func fetchCollectionEntries(collectionId: UUID) async throws -> [Entry] {
        let entries: [Entry] = try await supabase
            .rpc("get_collection_entries", params: ["p_collection_id": collectionId.uuidString])
            .execute()
            .value
        return entries
    }

    /// One entry by id — the reminder deep link's last resort when the
    /// target isn't in any warm scope or the on-device corpus (e.g. an old
    /// entry on a fresh install). RLS scopes this to the signed-in user.
    func fetchEntry(id: UUID) async throws -> Entry? {
        let entries: [Entry] = try await supabase
            .from(readTable)
            .select(columns)
            .eq("id", value: id)
            .limit(1)
            .execute()
            .value
        guard let entry = entries.first else { return nil }
        guard let contextID = entry.share_context_id, entry.parent_id == nil else { return entry }

        let personal: [ViewerResurface] = try await supabase.from("multiplayer_viewer_resurfaces")
            .select("resurface_count")
            .eq("context_id", value: contextID)
            .limit(1)
            .execute()
            .value
        guard let count = personal.first?.resurface_count else { return entry }
        return entry.withResurfaceCount(entry.resurface_count + count)
    }

    private nonisolated struct ViewerResurface: Decodable {
        let resurface_count: Int
    }

    func fetchComments(rootId: UUID) async throws -> [Entry] {
        // Preserve the server's timestamp precision in the keyset cursor.
        struct Row: Decodable {
            let entry: Entry
            let timestamp: String

            enum CodingKeys: String, CodingKey { case created_at }

            init(from decoder: Decoder) throws {
                entry = try Entry(from: decoder)
                timestamp = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .created_at)
            }
        }

        var comments: [Entry] = []
        var cursor: Row?
        while true {
            try Task.checkCancellation()
            let query = supabase.from(readTable)
                .select(columns, count: .exact)
                .eq("root_id", value: rootId)
            if let cursor {
                _ = query.or("created_at.lt.\(cursor.timestamp),and(created_at.eq.\(cursor.timestamp),id.lt.\(cursor.entry.id.uuidString))")
            }
            let page: PostgrestResponse<[Row]> = try await query
                .order("created_at", ascending: false)
                .order("id", ascending: false)
                .limit(1000)
                .execute()
            guard let last = page.value.last else { return comments }
            guard last.entry.id != cursor?.entry.id else { throw URLError(.cannotParseResponse) }
            comments.append(contentsOf: page.value.map(\.entry).filter { $0.parent_id != nil })
            if page.count == page.value.count { return comments }
            cursor = last
        }
    }

    nonisolated static func isRetryableStatus(_ status: Int) -> Bool {
        status == 408 || status == 429 || (500...599).contains(status)
    }

    /// `id` lets the outbox supply a client-generated entry id so retries are
    /// idempotent — a duplicate-key rejection means a prior attempt landed.
    @discardableResult
    func insertEntry(id: UUID? = nil, owner: UUID, content: String, attachments: [EntryAttachment]? = nil) async throws -> UUID {
        do {
            let session = try await supabase.auth.session
            guard session.user.id == owner else { throw CancellationError() }

            let payload = InsertEntryPayload(
                id: id,
                user_id: owner,
                parent_id: nil,
                root_id: nil,
                content: content,
                attachments: attachments
            )

            let inserted: InsertedRow = try await supabase.outboxWriteClient
                .from("entries")
                .insert(payload)
                .select("id")
                .single()
                .execute()
                .value

            return inserted.id

        } catch {
            // Never log the error object: PostgrestError.detail can echo the
            // failing row, which includes the entry's full text. Rethrow so
            // the caller's outbox/UI handles it; the code is enough to triage.
            throw error
        }
    }

    func updateAttachments(entryId: UUID, attachments: [EntryAttachment]) async throws {
        let payload = AttachmentUpdatePayload(attachments: attachments)
        try await supabase
            .from("entries")
            .update(payload)
            .eq("id", value: entryId)
            .execute()
    }

    func updateEntryContent(id: UUID, content: String) async throws {
        let payload = ContentOnlyUpdatePayload(content: content)
        try await supabase
            .from("entries")
            .update(payload)
            .eq("id", value: id)
            .execute()
    }

    func resurfaceEntry(id: UUID) async throws {
        try await supabase
            .rpc("resurface_entry", params: ["entry_id": id.uuidString])
            .execute()
    }

    func fireEntry(id: UUID) async throws {
        try await supabase
            .rpc("fire_entry", params: ["entry_id": id.uuidString])
            .execute()
    }

    /// Every image attachment owned by the content a `deleteEntry(id:)` is
    /// about to destroy — read BEFORE the delete, because the rows that name
    /// the Storage objects are gone the instant the cascade runs.
    ///
    /// `root_id` is denormalized and server-authoritative (a root's `root_id`
    /// is its own id), so for a root entry `root_id = id` selects the root AND
    /// every descendant at any depth — the exact set Postgres is about to
    /// cascade, independent of what the UI happens to have loaded. For a
    /// comment, `root_id` names its thread rather than its own subtree, so the
    /// `id.eq` arm selects just that comment. That is complete today: comments
    /// cannot own images or files (`InsertCommentPayload` has no attachments column and
    /// both detail views compose replies with `attachments: nil`), so a
    /// comment's subtree owns no Storage objects. Revisit this query if replies
    /// ever gain uploads.
    ///
    /// RLS scopes the select to `user_id = auth.uid()`, so this only ever sees
    /// the caller's own rows.
    func storedAttachmentsInSubtree(of id: UUID) async throws -> [EntryAttachment] {
        struct AttachmentsRow: Decodable { let attachments: [EntryAttachment]? }
        let rows: [AttachmentsRow] = try await supabase
            .from("entries")
            .select("attachments")
            .or("id.eq.\(id.uuidString),root_id.eq.\(id.uuidString)")
            .execute()
            .value
        return rows.flatMap { ($0.attachments ?? []).filter { $0.attachmentType == .image || $0.attachmentType == .file } }
    }

    func deleteEntry(id: UUID) async throws {
        try await supabase
            .from("entries")
            .delete()
            .eq("id", value: id)
            .execute()
    }

    /// `id` lets callers supply the client-generated id of an optimistic
    /// comment, so the local row and the server row are the same object and
    /// reconciliation is a clean merge (same pattern as insertEntry).
    func insertComment(id: UUID? = nil, userId: UUID, parentId: UUID, rootId: UUID, depth: Int, content: String) async throws {
        let payload = InsertCommentPayload(
            id: id,
            user_id: userId,
            parent_id: parentId,
            root_id: rootId,
            depth: depth,
            content: content,
            is_content_hidden: false
        )
        try await supabase
            .from("entries")
            .insert(payload)
            .execute()
    }

    private struct InsertEntryPayload: Encodable {
        let id: UUID?
        let user_id: UUID
        let parent_id: UUID?
        let root_id: UUID?
        let content: String
        let attachments: [EntryAttachment]?

        // encodeIfPresent for id: encoding an explicit null would override the
        // column default and violate the primary key.
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encodeIfPresent(id, forKey: .id)
            try container.encode(user_id, forKey: .user_id)
            try container.encode(parent_id, forKey: .parent_id)
            try container.encode(root_id, forKey: .root_id)
            try container.encode(content, forKey: .content)
            try container.encode(attachments, forKey: .attachments)
        }

        enum CodingKeys: String, CodingKey {
            case id, user_id, parent_id, root_id, content, attachments
        }
    }

    private struct InsertCommentPayload: Encodable {
        let id: UUID?
        let user_id: UUID
        let parent_id: UUID
        let root_id: UUID
        let depth: Int
        let content: String
        let is_content_hidden: Bool

        // encodeIfPresent for id: an explicit null would override the column
        // default and violate the primary key (same as InsertEntryPayload).
        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encodeIfPresent(id, forKey: .id)
            try container.encode(user_id, forKey: .user_id)
            try container.encode(parent_id, forKey: .parent_id)
            try container.encode(root_id, forKey: .root_id)
            try container.encode(depth, forKey: .depth)
            try container.encode(content, forKey: .content)
            try container.encode(is_content_hidden, forKey: .is_content_hidden)
        }

        enum CodingKeys: String, CodingKey {
            case id, user_id, parent_id, root_id, depth, content, is_content_hidden
        }
    }

    private struct InsertedRow: Decodable {
        let id: UUID
    }

    private struct AttachmentUpdatePayload: Encodable {
        let attachments: [EntryAttachment]
    }

    private struct ContentOnlyUpdatePayload: Encodable {
        let content: String
    }

}

extension SupabaseClient {
    // A JSON PostgREST error normally loses its HTTP status in the SDK.
    // Keep transient statuses for the outbox. Other responses use the SDK's
    // normal decoding, including the duplicate-key acknowledgement.
    var outboxWriteClient: PostgrestClient {
        var config = schema("public").configuration
        let fetch = config.fetch
        config.fetch = { request in
            let (data, response) = try await fetch(request)
            if let http = response as? HTTPURLResponse, EntryRepository.isRetryableStatus(http.statusCode) {
                throw HTTPError(data: data, response: http)
            }
            return (data, response)
        }
        return PostgrestClient(configuration: config)
    }
}
