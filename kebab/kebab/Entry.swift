import Foundation

nonisolated struct EntryAttachment: Codable, Sendable, Equatable {
    let type: String
    let url: String
    let title: String?
    let favicon_url: String?
    let image_url: String?
    /// Rich-source enrichment for this attachment, when Kebab knows what the
    /// URL points at. Absent on every attachment written before this feature
    /// and on every generic link — those keep the existing preview treatment
    /// untouched. See `SourceMetadata`.
    let source: SourceMetadata?
    /// Present on `"file"` attachments. Older builds ignore the key, and the
    /// unknown `type` gives them a nil `attachmentType`, so these entries
    /// still decode there; they just don't show the file.
    let file: FileMetadata?

    /// Explicit rather than synthesized so `source` can default to nil and
    /// every existing construction site keeps compiling unchanged.
    init(
        type: String,
        url: String,
        title: String?,
        favicon_url: String?,
        image_url: String?,
        source: SourceMetadata? = nil,
        file: FileMetadata? = nil
    ) {
        self.type = type
        self.url = url
        self.title = title
        self.favicon_url = favicon_url
        self.image_url = image_url
        self.source = source
        self.file = file
    }

    enum AttachmentType: String {
        case link
        case image
        case file
    }

    var attachmentType: AttachmentType? {
        AttachmentType(rawValue: type)
    }

    /// The resolved X post behind this attachment, or nil when it isn't one,
    /// isn't enriched yet, or was resolved as permanently unavailable. The
    /// single gate every render site uses to choose the native card.
    var xPostSource: XPostSource? {
        guard let source,
              source.kind == SourceKind.xPost.rawValue,
              source.status == SourceStatus.resolved.rawValue
        else { return nil }
        return source.x_post
    }

    /// True once enrichment reached a durable verdict — resolved or
    /// permanently unavailable. Nothing re-asks X about these.
    var isSourceSettled: Bool {
        source != nil
    }

    func withSource(_ newSource: SourceMetadata?) -> EntryAttachment {
        EntryAttachment(
            type: type,
            url: url,
            title: title,
            favicon_url: favicon_url,
            image_url: image_url,
            source: newSource,
            file: file
        )
    }
}

nonisolated struct Entry: Identifiable, Sendable, Equatable {
    let id: UUID
    let user_id: UUID
    let parent_id: UUID?
    let root_id: UUID?
    let depth: Int
    let content: String
    let created_at: Date
    let pinned_at: Date?
    let isContentHidden: Bool
    let comment_count: Int?
    let resurface_count: Int
    let viewer_resurface_count: Int?
    let fire_count: Int
    let attachments: [EntryAttachment]?
    let collection_id: UUID?
    let collection_name: String?
    let collection_parent_id: UUID?
    let collection_parent_name: String?
    /// Explicit collaboration boundary. Nil keeps every pre-multiplayer row
    /// private and on the legacy single-player path.
    let share_context_id: UUID?
    /// Server mutation revision. Shared edits compare an expected value and
    /// reject stale intent instead of silently overwriting it.
    let revision: Int
    let updated_at: Date?
    /// Shared deletion clears authored content and attachments but keeps this
    /// canonical row as a minimal thread tombstone.
    let deleted_at: Date?
    let deleted_by: UUID?
    /// Last accepted client mutation, used only for reconciliation/debugging.
    /// The authoritative idempotency receipt remains server-side.
    let last_mutation_id: UUID?
    var identity: EntryIdentity?
    /// True for entries still in the local outbox (composed offline, not yet
    /// synced). Display-only — never encoded or sent to the server.
    var isPending: Bool = false
    /// True when the outbox gave up after repeated server rejections; shows
    /// the tappable warning glyph.
    var pendingFailed: Bool = false

    init(
        id: UUID,
        user_id: UUID,
        parent_id: UUID?,
        root_id: UUID?,
        depth: Int,
        content: String,
        created_at: Date,
        pinned_at: Date?,
        isContentHidden: Bool,
        comment_count: Int?,
        resurface_count: Int,
        viewer_resurface_count: Int? = nil,
        fire_count: Int,
        attachments: [EntryAttachment]?,
        collection_id: UUID?,
        collection_name: String?,
        collection_parent_id: UUID?,
        collection_parent_name: String?,
        share_context_id: UUID? = nil,
        revision: Int = 0,
        updated_at: Date? = nil,
        deleted_at: Date? = nil,
        deleted_by: UUID? = nil,
        last_mutation_id: UUID? = nil,
        identity: EntryIdentity? = nil,
        isPending: Bool = false,
        pendingFailed: Bool = false
    ) {
        self.id = id
        self.user_id = user_id
        self.parent_id = parent_id
        self.root_id = root_id
        self.depth = depth
        self.content = content
        self.created_at = created_at
        self.pinned_at = pinned_at
        self.isContentHidden = isContentHidden
        self.comment_count = comment_count
        self.resurface_count = resurface_count
        self.viewer_resurface_count = viewer_resurface_count
        self.fire_count = fire_count
        self.attachments = attachments
        self.collection_id = collection_id
        self.collection_name = collection_name
        self.collection_parent_id = collection_parent_id
        self.collection_parent_name = collection_parent_name
        self.share_context_id = share_context_id
        self.revision = revision
        self.updated_at = updated_at
        self.deleted_at = deleted_at
        self.deleted_by = deleted_by
        self.last_mutation_id = last_mutation_id
        self.identity = identity
        self.isPending = isPending
        self.pendingFailed = pendingFailed
    }

    var isTombstone: Bool { deleted_at != nil }

    /// Use only after the root-deletion RPC confirms redaction, if the
    /// response for the immediate readback was interrupted.
    func privateRootTombstone() -> Entry {
        Entry(id: id, user_id: user_id, parent_id: nil, root_id: root_id, depth: depth,
              content: "", created_at: created_at, pinned_at: nil, isContentHidden: false,
              comment_count: comment_count, resurface_count: resurface_count, fire_count: fire_count,
              attachments: nil, collection_id: collection_id, collection_name: collection_name,
              collection_parent_id: collection_parent_id, collection_parent_name: collection_parent_name,
              revision: revision + 1, updated_at: .now, deleted_at: .now, deleted_by: user_id, identity: identity)
    }

    var linkAttachment: EntryAttachment? {
        attachments?.first { $0.attachmentType == .link }
    }

    /// Root capture still owns canonical link attachments and their metadata.
    /// The editor can add an ordinary URL paragraph through the existing
    /// authorized body update, including on shared roots.
    var displayedRootLink: EntryAttachment? {
        let existing = linkAttachment
        guard parent_id == nil, revision > 0,
              let paragraph = content.split(separator: "\n").last,
              let url = URL(string: Markup.plainText(String(paragraph)))?.webDestination,
              existing?.url != url.absoluteString else { return existing }
        return EntryAttachment(type: "link", url: url.absoluteString, title: nil, favicon_url: nil, image_url: nil)
    }

    var imageAttachments: [EntryAttachment] {
        attachments?.filter { $0.attachmentType == .image } ?? []
    }

    var fileAttachments: [EntryAttachment] {
        attachments?.filter { $0.attachmentType == .file && $0.file != nil } ?? []
    }

    /// What may be shown: a hidden thought hides its files, like its images.
    var visibleFileAttachments: [EntryAttachment] {
        isContentHidden ? [] : fileAttachments
    }

    /// The resolved X post this entry's link attachment carries, if any.
    /// Everything else about the entry — comments, collections, reminders,
    /// edit, delete, hide, search — is untouched by its presence.
    var xPostSource: XPostSource? {
        linkAttachment?.xPostSource
    }

    enum CodingKeys: String, CodingKey {
        case id
        case user_id
        case parent_id
        case root_id
        case depth
        case content
        case created_at
        case pinned_at
        case isContentHidden = "is_content_hidden"
        case comment_count
        case resurface_count
        case viewer_resurface_count
        case fire_count
        case attachments
        case collection_id
        case collection_name
        case collection_parent_id
        case collection_parent_name
        case share_context_id
        case revision
        case updated_at
        case deleted_at
        case deleted_by
        case last_mutation_id = "mutation_id"
        case identity
    }
}

nonisolated extension Entry: Codable {
    private enum EditorMediaKey: String, CodingKey { case editor_media }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        user_id = try c.decode(UUID.self, forKey: .user_id)
        parent_id = try c.decodeIfPresent(UUID.self, forKey: .parent_id)
        root_id = try c.decodeIfPresent(UUID.self, forKey: .root_id)
        depth = try c.decodeIfPresent(Int.self, forKey: .depth) ?? 0
        content = try c.decode(String.self, forKey: .content)
        created_at = try c.decode(Date.self, forKey: .created_at)
        pinned_at = try c.decodeIfPresent(Date.self, forKey: .pinned_at)
        isContentHidden = try c.decode(Bool.self, forKey: .isContentHidden)
        comment_count = try c.decodeIfPresent(Int.self, forKey: .comment_count)
        resurface_count = try c.decodeIfPresent(Int.self, forKey: .resurface_count) ?? 0
        viewer_resurface_count = try c.decodeIfPresent(Int.self, forKey: .viewer_resurface_count)
        fire_count = try c.decodeIfPresent(Int.self, forKey: .fire_count) ?? 0
        let normalized = try decoder.container(keyedBy: EditorMediaKey.self)
            .decodeIfPresent([EntryAttachment].self, forKey: .editor_media)
        let legacy = try c.decodeIfPresent([EntryAttachment].self, forKey: .attachments)
        attachments = normalized.flatMap { $0.isEmpty ? nil : $0 } ?? legacy
        collection_id = try c.decodeIfPresent(UUID.self, forKey: .collection_id)
        collection_name = try c.decodeIfPresent(String.self, forKey: .collection_name)
        collection_parent_id = try c.decodeIfPresent(UUID.self, forKey: .collection_parent_id)
        collection_parent_name = try c.decodeIfPresent(String.self, forKey: .collection_parent_name)
        share_context_id = try c.decodeIfPresent(UUID.self, forKey: .share_context_id)
        revision = try c.decodeIfPresent(Int.self, forKey: .revision) ?? 0
        updated_at = try c.decodeIfPresent(Date.self, forKey: .updated_at)
        deleted_at = try c.decodeIfPresent(Date.self, forKey: .deleted_at)
        deleted_by = try c.decodeIfPresent(UUID.self, forKey: .deleted_by)
        last_mutation_id = try c.decodeIfPresent(UUID.self, forKey: .last_mutation_id)
        identity = try c.decodeIfPresent(EntryIdentity.self, forKey: .identity)
    }
}

extension Entry {
    func withContent(_ newContent: String, revision newRevision: Int? = nil) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: newContent,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: comment_count,
            resurface_count: resurface_count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: fire_count,
            attachments: attachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: share_context_id,
            revision: newRevision ?? revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }

    func withAttachments(_ newAttachments: [EntryAttachment]?) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: comment_count,
            resurface_count: resurface_count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: fire_count,
            attachments: newAttachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: share_context_id,
            revision: revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }

    func withIsContentHidden(_ hidden: Bool) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: hidden,
            comment_count: comment_count,
            resurface_count: resurface_count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: fire_count,
            attachments: attachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: share_context_id,
            revision: revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }

    func withCommentCount(_ count: Int?) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: count,
            resurface_count: resurface_count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: fire_count,
            attachments: attachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: share_context_id,
            revision: revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }

    func withResurfaceCount(_ count: Int) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: comment_count,
            resurface_count: count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: fire_count,
            attachments: attachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: share_context_id,
            revision: revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }

    /// Direct entry reads carry content and revision, while collection
    /// membership comes from the viewer's feed and collection projections.
    func mergingContentRead(_ fetched: Entry) -> Entry {
        guard id == fetched.id, fetched.revision >= revision else { return self }
        return fetched
            .withCollection(id: collection_id, name: collection_name,
                            parentId: collection_parent_id, parentName: collection_parent_name)
            .withCommentCount(fetched.comment_count ?? comment_count)
    }

    func withCollection(
        id newCollectionId: UUID?,
        name newCollectionName: String?,
        parentId newParentId: UUID?,
        parentName newParentName: String?
    ) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: comment_count,
            resurface_count: resurface_count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: fire_count,
            attachments: attachments,
            collection_id: newCollectionId,
            collection_name: newCollectionName,
            collection_parent_id: newParentId,
            collection_parent_name: newParentName,
            share_context_id: share_context_id,
            revision: revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }

    func withFireCount(_ count: Int) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: comment_count,
            resurface_count: resurface_count,
            viewer_resurface_count: viewer_resurface_count,
            fire_count: count,
            attachments: attachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: share_context_id,
            revision: revision,
            updated_at: updated_at,
            deleted_at: deleted_at,
            deleted_by: deleted_by,
            last_mutation_id: last_mutation_id,
            identity: identity
        )
    }
}
