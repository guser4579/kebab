import Foundation
import Supabase

nonisolated enum RootDeletionDisposition: String, Decodable {
    case removed
    case tombstone
}

final class EntryRepository {

    private let supabase: SupabaseClient
    private let multiplayerEnabled: Bool

    init(supabase: SupabaseClient, multiplayerEnabled: Bool = false) {
        self.supabase = supabase
        self.multiplayerEnabled = multiplayerEnabled
    }

    private var readTable: String { multiplayerEnabled ? "multiplayer_entries_102" : "entries" }

    private var columns: String {
        let base = "id,user_id,parent_id,root_id,depth,content,created_at,pinned_at,is_content_hidden,resurface_count,fire_count,attachments"
        return multiplayerEnabled ? base + ",share_context_id,revision,updated_at,deleted_at,deleted_by,mutation_id,identity,viewer_resurface_count,editor_media" : base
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
        return entries.first
    }

    /// Fetch only the exact authorized entries requested by the caller.
    func fetchEntries(ids: [UUID]) async throws -> [Entry] {
        var entries: [Entry] = []
        for start in stride(from: 0, to: ids.count, by: 50) {
            try Task.checkCancellation()
            let batch = ids[start..<min(start + 50, ids.count)]
            let rows: [Entry] = try await supabase.from(readTable)
                .select(columns)
                .in("id", values: batch.map(\.uuidString))
                .execute().value
            entries.append(contentsOf: rows)
        }
        return entries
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

    func saveEditorUpdate(_ entry: Entry, content: String, attachments: [EntryAttachment], mutationID: UUID) async throws -> Int {
        try await supabase.rpc("kebab_editor_update_107", params: EditorUpdate(
            p_entry_id: entry.id, p_expected_revision: entry.revision, p_content: content,
            p_mutation_id: mutationID, p_attachments: attachments
        )).execute().value
    }

    private nonisolated struct EditorUpdate: Encodable {
        let p_entry_id: UUID
        let p_expected_revision: Int
        let p_content: String
        let p_mutation_id: UUID
        let p_attachments: [EntryAttachment]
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

    /// Read the author's media before the parent_id cascade removes the rows.
    func storedAttachmentsInSubtree(of id: UUID) async throws -> [EntryAttachment] {
        guard let target = try await fetchEntry(id: id), target.share_context_id == nil else { return [] }
        let replies = try await fetchComments(rootId: target.root_id ?? id)
        let children = Dictionary(grouping: replies.filter { $0.user_id == target.user_id && $0.share_context_id == nil },
                                  by: \.parent_id)
        var subtree = [target]
        var attachments: [EntryAttachment] = []
        while let row = subtree.popLast() {
            attachments += (row.attachments ?? []).filter { $0.attachmentType == .image || $0.attachmentType == .file }
            subtree += children[row.id] ?? []
        }
        return attachments
    }

    /// The author-only RPC decides from the current tree under the root lock.
    func deletePrivateRoot(id: UUID, mutationID: UUID) async throws -> RootDeletionDisposition {
        try await supabase.rpc("delete_private_root_146", params: [
            "p_entry_id": id, "p_mutation_id": mutationID
        ]).execute().value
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
    func insertComment(id: UUID? = nil, userId: UUID, parentId: UUID, rootId: UUID, depth: Int, content: String, attachments: [EntryAttachment]? = nil) async throws {
        let payload = InsertCommentPayload(
            id: id,
            user_id: userId,
            parent_id: parentId,
            root_id: rootId,
            depth: depth,
            content: content,
            is_content_hidden: false,
            attachments: attachments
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
        let attachments: [EntryAttachment]?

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
            try container.encodeIfPresent(attachments, forKey: .attachments)
        }

        enum CodingKeys: String, CodingKey {
            case id, user_id, parent_id, root_id, depth, content, is_content_hidden, attachments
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
