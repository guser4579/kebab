import Foundation

// MARK: - Stable demo identities

/// Deterministic identities used only by the explicit multiplayer demo adapter.
/// Production identity always comes from Supabase Auth.
nonisolated enum MultiplayerDemoIdentity {
    static let userA = UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA")!
    static let userB = UUID(uuidString: "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB")!
    static let userC = UUID(uuidString: "CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCCC")!

    static let shareContext = UUID(uuidString: "C0000000-0000-4000-8000-000000000001")!
    static let rootEntry = UUID(uuidString: "E0000000-0000-4000-8000-000000000001")!
    static let existingReply = UUID(uuidString: "E0000000-0000-4000-8000-000000000002")!
    static let privateEntry = UUID(uuidString: "E0000000-0000-4000-8000-000000000003")!
    static let reference = UUID(uuidString: "F0000000-0000-4000-8000-000000000001")!
    static let sharedAttachment = UUID(uuidString: "A0000000-0000-4000-8000-000000000001")!
    static let privateAttachment = UUID(uuidString: "A0000000-0000-4000-8000-000000000002")!

    static let fixtureDate = Date(timeIntervalSince1970: 1_798_483_200)
}

// MARK: - Collaboration boundary

nonisolated enum MultiplayerMembershipState: String, Codable, Sendable {
    case active
    case left
    case revoked
}

nonisolated struct MultiplayerShareContext: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let rootEntryID: UUID
    let creatorID: UUID
    let createdAt: Date
    let revision: Int
}

nonisolated struct MultiplayerMembership: Codable, Equatable, Sendable, Identifiable {
    let shareContextID: UUID
    let userID: UUID
    let state: MultiplayerMembershipState
    let joinedAt: Date?
    let updatedAt: Date

    var id: String { "\(shareContextID.uuidString):\(userID.uuidString)" }
}

/// Feed visibility is deliberately separate from canonical membership.
/// Hiding removes a shared root from one person's All feed without removing
/// thread access or changing anyone else's view.
nonisolated struct MultiplayerPerUserState: Codable, Equatable, Sendable, Identifiable {
    let shareContextID: UUID
    let userID: UUID
    let hiddenAt: Date?

    var id: String { "\(shareContextID.uuidString):\(userID.uuidString)" }
    var isHidden: Bool { hiddenAt != nil }
}

nonisolated struct MultiplayerMembershipChange: Codable, Equatable, Sendable {
    let membership: MultiplayerMembership
    let applied: Bool
}

// MARK: - Invites

nonisolated struct MultiplayerInviteLink: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let url: URL
    let expiresAt: Date

    /// The URL intentionally contains only an opaque token. Canonical entry,
    /// context, user, and private metadata never appear in an invite link.
    var opaqueToken: String { url.lastPathComponent }
}

nonisolated enum MultiplayerInviteState: String, Codable, Sendable {
    case pending
    case accepted
    case revoked
    case expired
}

nonisolated struct MultiplayerInviteSummary: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let shareContextID: UUID
    let recipientID: UUID
    let expiresAt: Date
    let state: MultiplayerInviteState
}

// MARK: - References and access requests

nonisolated enum MultiplayerReferenceState: String, Codable, Sendable {
    case accessible
    case locked
}

/// A locked value contains no target id, owner id, title, text, preview, or
/// attachment metadata. `referenceID` is the only handle needed to request
/// access without disclosing what sits behind it.
nonisolated struct MultiplayerReferenceView: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let sourceEntryID: UUID
    let state: MultiplayerReferenceState
    let accessibleTargetEntryID: UUID?

    static func locked(id: UUID, sourceEntryID: UUID) -> Self {
        Self(id: id, sourceEntryID: sourceEntryID, state: .locked, accessibleTargetEntryID: nil)
    }
}

nonisolated enum MultiplayerAccessRequestState: String, Codable, Sendable {
    case pending
    case approved
    case denied
    case revoked
}

nonisolated struct MultiplayerAccessRequest: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let referenceID: UUID
    let requesterID: UUID
    let state: MultiplayerAccessRequestState
    let createdAt: Date
}

// MARK: - Activity and notifications

nonisolated enum MultiplayerActivityKind: String, Codable, Sendable {
    case entryShared = "entry_shared"
    case inviteAccepted = "invite_accepted"
    case replyAdded = "reply_added"
    case accessRequested = "access_requested"
    case membershipRevoked = "membership_revoked"
    case entryEdited = "entry_edited"
    case entryDeleted = "entry_deleted"
}

/// Immutable, content-free activity. Presentation copy is derived locally
/// from `kind`; entry text and private metadata are never copied into events.
nonisolated struct MultiplayerActivityEvent: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let shareContextID: UUID?
    let actorID: UUID
    let kind: MultiplayerActivityKind
    let targetEntryID: UUID?
    let occurredAt: Date
}

nonisolated struct MultiplayerNotification: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let eventID: UUID
    let recipientID: UUID
    let createdAt: Date
    let readAt: Date?

    var isUnread: Bool { readAt == nil }
}

// MARK: - Attachments

nonisolated enum MultiplayerAttachmentKind: String, Codable, Sendable {
    case image
    case file
}

/// Safe metadata returned with an authorized entry. Storage object paths and
/// signed URLs are intentionally absent until an explicit access request.
nonisolated struct MultiplayerAttachmentDescriptor: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let entryID: UUID
    let kind: MultiplayerAttachmentKind
    let displayName: String
}

nonisolated struct MultiplayerAttachmentAccess: Codable, Equatable, Sendable {
    let attachmentID: UUID
    let signedURL: URL
    let expiresAt: Date
}

// MARK: - Deep links

nonisolated enum MultiplayerDeepLinkRoute: Equatable, Sendable {
    case invite(opaqueToken: String)
    case entry(id: UUID)
    case activity(notificationID: UUID)

    static func parse(_ url: URL) throws -> Self {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.host?.lowercased() == "kebab.example",
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.query == nil,
              components.fragment == nil else {
            throw MultiplayerError.invalidDeepLink
        }
        let parts = components.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count == 2 else { throw MultiplayerError.invalidDeepLink }
        switch parts[0] {
        case "invite":
            // A 32-byte random token encoded as unpadded base64url is always
            // exactly 43 characters. Keep this identical in iOS, web and SQL.
            guard parts[1].count == 43,
                  parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
            else { throw MultiplayerError.invalidDeepLink }
            return .invite(opaqueToken: parts[1])
        case "entry":
            guard let id = UUID(uuidString: parts[1]) else { throw MultiplayerError.invalidDeepLink }
            return .entry(id: id)
        case "activity":
            guard let id = UUID(uuidString: parts[1]) else { throw MultiplayerError.invalidDeepLink }
            return .activity(notificationID: id)
        default:
            throw MultiplayerError.invalidDeepLink
        }
    }
}

nonisolated enum MultiplayerDeepLinkDestination: Codable, Equatable, Sendable {
    case pendingInvite(opaqueToken: String)
    case entry(rootID: UUID, contextEntryID: UUID)

    private enum CodingKeys: String, CodingKey { case kind, token, rootID, contextEntryID }
    private enum Kind: String, Codable { case pendingInvite, entry }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .pendingInvite:
            self = .pendingInvite(opaqueToken: try container.decode(String.self, forKey: .token))
        case .entry:
            self = .entry(
                rootID: try container.decode(UUID.self, forKey: .rootID),
                contextEntryID: try container.decode(UUID.self, forKey: .contextEntryID)
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .pendingInvite(let token):
            try container.encode(Kind.pendingInvite, forKey: .kind)
            try container.encode(token, forKey: .token)
        case .entry(let rootID, let contextEntryID):
            try container.encode(Kind.entry, forKey: .kind)
            try container.encode(rootID, forKey: .rootID)
            try container.encode(contextEntryID, forKey: .contextEntryID)
        }
    }
}

// MARK: - Requests and snapshots

nonisolated struct MultiplayerReplyRequest: Codable, Equatable, Sendable {
    let mutationID: UUID
    let entryID: UUID
    let authorID: UUID
    let parentID: UUID
    let rootID: UUID
    let shareContextID: UUID
    let depth: Int
    let content: String
    let createdAt: Date
}

nonisolated struct MultiplayerMutationReceipt: Codable, Equatable, Sendable {
    let mutationID: UUID
    let entityID: UUID
    let applied: Bool
    let revision: Int?
}

nonisolated struct MultiplayerThreadSnapshot: Codable, Equatable, Sendable {
    let root: Entry
    let replies: [Entry]
}

nonisolated struct MultiplayerSnapshot: Codable, Equatable, Sendable {
    let userID: UUID
    /// Root entries visible in the normal chronological All feed.
    let feedEntries: [Entry]
    /// Every entry the user may still read, including hidden shared threads.
    /// Revocation purging compares this set rather than the feed set.
    let accessibleEntries: [Entry]
    let memberships: [MultiplayerMembership]
    let perUserStates: [MultiplayerPerUserState]
    let notifications: [MultiplayerNotification]
    let activityEvents: [MultiplayerActivityEvent]
    let references: [MultiplayerReferenceView]
    let attachments: [MultiplayerAttachmentDescriptor]

    static func empty(userID: UUID) -> Self {
        Self(
            userID: userID,
            feedEntries: [],
            accessibleEntries: [],
            memberships: [],
            perUserStates: [],
            notifications: [],
            activityEvents: [],
            references: [],
            attachments: []
        )
    }
}

// MARK: - Errors

nonisolated enum MultiplayerError: Error, Equatable, Sendable {
    case featureDisabled
    case offline
    case unauthorized
    case authorRequired
    case notFound
    case invalidInvite
    case inviteExpired
    case inviteRevoked
    case inviteRecipientMismatch
    case alreadyLeft
    case staleRevision(current: Int)
    case duplicateMutationMismatch
    case invalidDeepLink
    case invalidRequest
}

extension MultiplayerError: LocalizedError {
    nonisolated var errorDescription: String? {
        switch self {
        case .featureDisabled: "Multiplayer is not enabled."
        case .offline: "You are offline."
        case .unauthorized: "You do not have access."
        case .authorRequired: "Only the author can make that change."
        case .notFound: "That item is unavailable."
        case .invalidInvite: "That invitation is invalid."
        case .inviteExpired: "That invitation has expired."
        case .inviteRevoked: "That invitation was revoked."
        case .inviteRecipientMismatch: "That invitation belongs to another person."
        case .alreadyLeft: "You have already left this shared entry."
        case .staleRevision: "This entry changed elsewhere. Refresh and try again."
        case .duplicateMutationMismatch: "A mutation identifier was reused for different work."
        case .invalidDeepLink: "That link is invalid."
        case .invalidRequest: "That request is invalid."
        }
    }
}

// MARK: - Canonical Entry copying

extension Entry {
    /// Multiplayer mutations keep the existing canonical Entry identity and
    /// presentation fields while changing only collaboration metadata.
    nonisolated func multiplayerCopy(
        content: String? = nil,
        attachments: [EntryAttachment]?? = nil,
        shareContextID: UUID?? = nil,
        revision: Int? = nil,
        updatedAt: Date?? = nil,
        deletedAt: Date?? = nil,
        deletedBy: UUID?? = nil,
        lastMutationID: UUID?? = nil
    ) -> Entry {
        Entry(
            id: id,
            user_id: user_id,
            parent_id: parent_id,
            root_id: root_id,
            depth: depth,
            content: content ?? self.content,
            created_at: created_at,
            pinned_at: pinned_at,
            isContentHidden: isContentHidden,
            comment_count: comment_count,
            resurface_count: resurface_count,
            fire_count: fire_count,
            attachments: attachments ?? self.attachments,
            collection_id: collection_id,
            collection_name: collection_name,
            collection_parent_id: collection_parent_id,
            collection_parent_name: collection_parent_name,
            share_context_id: shareContextID ?? share_context_id,
            revision: revision ?? self.revision,
            updated_at: updatedAt ?? updated_at,
            deleted_at: deletedAt ?? deleted_at,
            deleted_by: deletedBy ?? deleted_by,
            last_mutation_id: lastMutationID ?? last_mutation_id
        )
    }
}
