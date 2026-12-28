import CryptoKit
import Foundation

/// Deterministic, in-memory implementation used only when the explicit demo
/// feature flag selects it. It enforces the same identity, access, revision,
/// redaction and idempotency contract expected from the Supabase RPCs.
actor DemoMultiplayerClient: MultiplayerClient {
    private struct UserContextKey: Hashable {
        let contextID: UUID
        let userID: UUID
    }

    private struct InviteRecord {
        let id: UUID
        let contextID: UUID
        let recipientID: UUID
        let tokenHash: String
        let expiresAt: Date
        var state: MultiplayerInviteState
    }

    private struct ReferenceRecord {
        let id: UUID
        let sourceEntryID: UUID
        let targetEntryID: UUID
    }

    private struct AttachmentRecord {
        let descriptor: MultiplayerAttachmentDescriptor
        /// Intentionally private to the adapter. It is never returned to a client.
        let storageObjectPath: String
    }

    private enum MutationValue {
        case invite(MultiplayerInviteLink)
        case receipt(MultiplayerMutationReceipt)
        case membership(MultiplayerMembershipChange)
        case userState(MultiplayerPerUserState)
        case entry(Entry)
        case accessRequest(MultiplayerAccessRequest)
        case notification(MultiplayerNotification)
    }

    private struct MutationRecord {
        let fingerprint: String
        let value: MutationValue
    }

    private var entries: [UUID: Entry]
    private var contexts: [UUID: MultiplayerShareContext] = [:]
    private var memberships: [UserContextKey: MultiplayerMembership] = [:]
    private var perUserStates: [UserContextKey: MultiplayerPerUserState] = [:]
    private var invites: [UUID: InviteRecord] = [:]
    private var references: [UUID: ReferenceRecord]
    private var accessRequests: [UUID: MultiplayerAccessRequest] = [:]
    private var attachments: [UUID: AttachmentRecord]
    private var events: [UUID: MultiplayerActivityEvent] = [:]
    private var notificationsByID: [UUID: MultiplayerNotification] = [:]
    private var mutations: [UUID: MutationRecord] = [:]
    private var mutationApplicationCounts: [UUID: Int] = [:]
    private var loseNextReplyAcknowledgement = false

    init() {
        entries = Self.seedEntries()
        references = [
            MultiplayerDemoIdentity.reference: ReferenceRecord(
                id: MultiplayerDemoIdentity.reference,
                sourceEntryID: MultiplayerDemoIdentity.rootEntry,
                targetEntryID: MultiplayerDemoIdentity.privateEntry
            )
        ]
        attachments = [
            MultiplayerDemoIdentity.sharedAttachment: AttachmentRecord(
                descriptor: MultiplayerAttachmentDescriptor(
                    id: MultiplayerDemoIdentity.sharedAttachment,
                    entryID: MultiplayerDemoIdentity.rootEntry,
                    kind: .file,
                    displayName: "picnic-list.txt"
                ),
                storageObjectPath: "private/a/root/picnic-list.txt"
            ),
            MultiplayerDemoIdentity.privateAttachment: AttachmentRecord(
                descriptor: MultiplayerAttachmentDescriptor(
                    id: MultiplayerDemoIdentity.privateAttachment,
                    entryID: MultiplayerDemoIdentity.privateEntry,
                    kind: .file,
                    displayName: "private-notes.txt"
                ),
                storageObjectPath: "private/a/locked/private-notes.txt"
            )
        ]
    }

    // MARK: Demo controls

    func reset() {
        entries = Self.seedEntries()
        contexts.removeAll()
        memberships.removeAll()
        perUserStates.removeAll()
        invites.removeAll()
        accessRequests.removeAll()
        events.removeAll()
        notificationsByID.removeAll()
        mutations.removeAll()
        mutationApplicationCounts.removeAll()
        loseNextReplyAcknowledgement = false
    }

    func simulateLostAcknowledgementForNextReply() {
        loseNextReplyAcknowledgement = true
    }

    func applicationCount(for mutationID: UUID) -> Int {
        mutationApplicationCounts[mutationID, default: 0]
    }

    // MARK: Reads

    func snapshot(for userID: UUID) throws -> MultiplayerSnapshot {
        let readable = entries.values.filter { canRead(entry: $0, userID: userID) }
            .sorted(by: Self.entryOrder)
        let feed = readable.filter { entry in
            guard entry.parent_id == nil else { return false }
            guard let contextID = entry.share_context_id else { return entry.user_id == userID }
            return perUserStates[UserContextKey(contextID: contextID, userID: userID)]?.isHidden != true
        }
        let userMemberships = memberships.values.filter { $0.userID == userID }.sorted { $0.shareContextID.uuidString < $1.shareContextID.uuidString }
        let states = perUserStates.values.filter { $0.userID == userID }
        let userNotifications = visibleNotifications(for: userID)
        let eventIDs = Set(userNotifications.map(\.eventID))
        let userEvents = events.values.filter { eventIDs.contains($0.id) }.sorted { $0.occurredAt > $1.occurredAt }
        let visibleReferences = try references.values.compactMap { record -> MultiplayerReferenceView? in
            guard entries[record.sourceEntryID].map({ canRead(entry: $0, userID: userID) }) == true else { return nil }
            return try referenceView(record, viewerID: userID)
        }
        let visibleAttachments = attachments.values.compactMap { record in
            entries[record.descriptor.entryID].flatMap { canRead(entry: $0, userID: userID) ? record.descriptor : nil }
        }
        return MultiplayerSnapshot(
            userID: userID,
            feedEntries: feed,
            accessibleEntries: readable,
            memberships: userMemberships,
            perUserStates: states,
            notifications: userNotifications,
            activityEvents: userEvents,
            references: visibleReferences,
            attachments: visibleAttachments
        )
    }

    func thread(rootEntryID: UUID, viewerID: UUID) throws -> MultiplayerThreadSnapshot {
        guard let root = entries[rootEntryID] else { throw MultiplayerError.notFound }
        guard root.parent_id == nil, canRead(entry: root, userID: viewerID) else { throw MultiplayerError.unauthorized }
        let replies = entries.values.filter {
            $0.parent_id != nil && $0.root_id == rootEntryID && canRead(entry: $0, userID: viewerID)
        }.sorted(by: Self.entryOrderAscending)
        return MultiplayerThreadSnapshot(root: root, replies: replies)
    }

    func notifications(for userID: UUID) -> [MultiplayerNotification] {
        visibleNotifications(for: userID)
    }

    // MARK: Invite lifecycle

    func createInvite(
        rootEntryID: UUID,
        creatorID: UUID,
        recipientID: UUID,
        mutationID: UUID,
        now: Date
    ) throws -> MultiplayerInviteLink {
        let fingerprint = Self.fingerprint("create-invite", [rootEntryID, creatorID, recipientID], text: nil)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .invite(let link) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return link
        }
        guard recipientID != creatorID,
              [MultiplayerDemoIdentity.userA, MultiplayerDemoIdentity.userB, MultiplayerDemoIdentity.userC].contains(recipientID),
              let root = entries[rootEntryID], root.parent_id == nil else { throw MultiplayerError.invalidRequest }
        guard root.user_id == creatorID else { throw MultiplayerError.authorRequired }
        let contextID = root.share_context_id ?? MultiplayerDemoIdentity.shareContext
        guard !invites.values.contains(where: {
            $0.contextID == contextID && ($0.state == .pending || $0.state == .accepted)
        }) else {
            throw MultiplayerError.invalidRequest
        }

        if contexts[contextID] == nil {
            contexts[contextID] = MultiplayerShareContext(
                id: contextID,
                rootEntryID: rootEntryID,
                creatorID: creatorID,
                createdAt: now,
                revision: 1
            )
            let creatorKey = UserContextKey(contextID: contextID, userID: creatorID)
            memberships[creatorKey] = MultiplayerMembership(
                shareContextID: contextID,
                userID: creatorID,
                state: .active,
                joinedAt: now,
                updatedAt: now
            )
            for (id, entry) in entries where id == rootEntryID || entry.root_id == rootEntryID {
                entries[id] = entry.multiplayerCopy(shareContextID: contextID, updatedAt: now)
            }
        } else if contexts[contextID]?.creatorID != creatorID {
            throw MultiplayerError.unauthorized
        }

        let inviteID = UUID()
        let token = Self.opaqueToken()
        let expiresAt = now.addingTimeInterval(7 * 24 * 60 * 60)
        invites[inviteID] = InviteRecord(
            id: inviteID,
            contextID: contextID,
            recipientID: recipientID,
            tokenHash: Self.hash(token),
            expiresAt: expiresAt,
            state: .pending
        )
        let link = MultiplayerInviteLink(
            id: inviteID,
            url: URL(string: "https://kebab.example/invite/\(token)")!,
            expiresAt: expiresAt
        )
        recordMutation(mutationID, fingerprint: fingerprint, value: .invite(link))
        emit(kind: .entryShared, actorID: creatorID, contextID: contextID, targetEntryID: rootEntryID, recipients: [recipientID], now: now)
        return link
    }

    func revokeInvite(inviteID: UUID, actorID: UUID, mutationID: UUID, now: Date) throws -> MultiplayerMutationReceipt {
        let fingerprint = Self.fingerprint("revoke-invite", [inviteID, actorID], text: nil)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .receipt(let receipt) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return receipt
        }
        guard var invite = invites[inviteID], let context = contexts[invite.contextID] else { throw MultiplayerError.notFound }
        guard context.creatorID == actorID else { throw MultiplayerError.unauthorized }
        guard invite.state == .pending else { throw invite.state == .revoked ? MultiplayerError.inviteRevoked : MultiplayerError.invalidRequest }
        invite.state = .revoked
        invites[inviteID] = invite
        let receipt = MultiplayerMutationReceipt(mutationID: mutationID, entityID: inviteID, applied: true, revision: nil)
        recordMutation(mutationID, fingerprint: fingerprint, value: .receipt(receipt))
        return receipt
    }

    func acceptInvite(opaqueToken: String, userID: UUID, mutationID: UUID, now: Date) throws -> MultiplayerMembershipChange {
        let fingerprint = Self.fingerprint("accept-invite", [userID], text: opaqueToken)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .membership(let change) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return change
        }
        guard let inviteID = invites.first(where: { $0.value.tokenHash == Self.hash(opaqueToken) })?.key,
              var invite = invites[inviteID] else { throw MultiplayerError.invalidInvite }
        guard invite.recipientID == userID else { throw MultiplayerError.inviteRecipientMismatch }
        guard invite.state != .revoked else { throw MultiplayerError.inviteRevoked }
        guard now < invite.expiresAt else {
            invite.state = .expired
            invites[inviteID] = invite
            throw MultiplayerError.inviteExpired
        }
        let key = UserContextKey(contextID: invite.contextID, userID: userID)
        if let existing = memberships[key], existing.state == .active {
            let change = MultiplayerMembershipChange(membership: existing, applied: false)
            recordMutation(mutationID, fingerprint: fingerprint, value: .membership(change))
            return change
        }
        guard invite.state == .pending else { throw MultiplayerError.inviteRevoked }
        let membership = MultiplayerMembership(
            shareContextID: invite.contextID,
            userID: userID,
            state: .active,
            joinedAt: now,
            updatedAt: now
        )
        memberships[key] = membership
        perUserStates[key] = MultiplayerPerUserState(shareContextID: invite.contextID, userID: userID, hiddenAt: nil)
        invite.state = .accepted
        invites[inviteID] = invite
        let change = MultiplayerMembershipChange(membership: membership, applied: true)
        recordMutation(mutationID, fingerprint: fingerprint, value: .membership(change))
        if let creator = contexts[invite.contextID]?.creatorID {
            emit(kind: .inviteAccepted, actorID: userID, contextID: invite.contextID,
                 targetEntryID: contexts[invite.contextID]?.rootEntryID, recipients: [creator], now: now)
        }
        return change
    }

    // MARK: Membership and per-user visibility

    func setHidden(shareContextID: UUID, userID: UUID, hidden: Bool, mutationID: UUID, now: Date) throws -> MultiplayerPerUserState {
        let fingerprint = Self.fingerprint("set-hidden", [shareContextID, userID], text: hidden.description)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .userState(let state) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return state
        }
        guard hasActiveAccess(contextID: shareContextID, userID: userID) else { throw MultiplayerError.unauthorized }
        let key = UserContextKey(contextID: shareContextID, userID: userID)
        let state = MultiplayerPerUserState(shareContextID: shareContextID, userID: userID, hiddenAt: hidden ? now : nil)
        perUserStates[key] = state
        recordMutation(mutationID, fingerprint: fingerprint, value: .userState(state))
        return state
    }

    func leave(shareContextID: UUID, userID: UUID, mutationID: UUID, now: Date) throws -> MultiplayerMembershipChange {
        let fingerprint = Self.fingerprint("leave", [shareContextID, userID], text: nil)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .membership(let change) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return change
        }
        guard contexts[shareContextID]?.creatorID != userID else { throw MultiplayerError.unauthorized }
        let key = UserContextKey(contextID: shareContextID, userID: userID)
        guard let old = memberships[key] else { throw MultiplayerError.unauthorized }
        guard old.state == .active else { throw old.state == .left ? MultiplayerError.alreadyLeft : MultiplayerError.unauthorized }
        let membership = MultiplayerMembership(
            shareContextID: shareContextID, userID: userID, state: .left,
            joinedAt: old.joinedAt, updatedAt: now
        )
        memberships[key] = membership
        perUserStates[key] = nil
        let change = MultiplayerMembershipChange(membership: membership, applied: true)
        recordMutation(mutationID, fingerprint: fingerprint, value: .membership(change))
        return change
    }

    func revokeMember(shareContextID: UUID, memberID: UUID, actorID: UUID, mutationID: UUID, now: Date) throws -> MultiplayerMembershipChange {
        let fingerprint = Self.fingerprint("revoke-member", [shareContextID, memberID, actorID], text: nil)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .membership(let change) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return change
        }
        guard let context = contexts[shareContextID], context.creatorID == actorID, memberID != actorID else {
            throw MultiplayerError.unauthorized
        }
        let key = UserContextKey(contextID: shareContextID, userID: memberID)
        guard let old = memberships[key], old.state == .active else { throw MultiplayerError.unauthorized }
        let membership = MultiplayerMembership(
            shareContextID: shareContextID, userID: memberID, state: .revoked,
            joinedAt: old.joinedAt, updatedAt: now
        )
        memberships[key] = membership
        perUserStates[key] = nil
        for (id, var invite) in invites where invite.contextID == shareContextID && invite.recipientID == memberID {
            invite.state = .revoked
            invites[id] = invite
        }
        // Old notification projections can carry precise targets. Remove them
        // as part of the same revocation boundary.
        let contextEventIDs = Set(events.values.filter { $0.shareContextID == shareContextID }.map(\.id))
        notificationsByID = notificationsByID.filter { _, notification in
            notification.recipientID != memberID || !contextEventIDs.contains(notification.eventID)
        }
        let change = MultiplayerMembershipChange(membership: membership, applied: true)
        recordMutation(mutationID, fingerprint: fingerprint, value: .membership(change))
        emit(kind: .membershipRevoked, actorID: actorID, contextID: shareContextID,
             targetEntryID: nil, recipients: [], now: now)
        return change
    }

    // MARK: Entries and replies

    func addReply(_ request: MultiplayerReplyRequest) throws -> Entry {
        let fingerprint = Self.fingerprint(
            "add-reply",
            [request.entryID, request.authorID, request.parentID, request.rootID, request.shareContextID],
            text: request.content
        )
        if let previous = try previousMutation(request.mutationID, fingerprint: fingerprint) {
            guard case .entry(let entry) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return entry
        }
        guard !request.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              request.content.count <= 20_000,
              hasActiveAccess(contextID: request.shareContextID, userID: request.authorID),
              let root = entries[request.rootID], root.parent_id == nil,
              root.share_context_id == request.shareContextID,
              let parent = entries[request.parentID],
              parent.id == request.rootID || parent.root_id == request.rootID,
              parent.share_context_id == request.shareContextID else { throw MultiplayerError.unauthorized }
        guard entries[request.entryID] == nil else { throw MultiplayerError.duplicateMutationMismatch }
        let entry = Entry(
            id: request.entryID,
            user_id: request.authorID,
            parent_id: request.parentID,
            root_id: request.rootID,
            depth: request.depth,
            content: request.content,
            created_at: request.createdAt,
            pinned_at: nil,
            isContentHidden: false,
            comment_count: nil,
            resurface_count: 0,
            fire_count: 0,
            attachments: nil,
            collection_id: nil,
            collection_name: nil,
            collection_parent_id: nil,
            collection_parent_name: nil,
            share_context_id: request.shareContextID,
            revision: 1,
            updated_at: request.createdAt,
            deleted_at: nil,
            deleted_by: nil,
            last_mutation_id: request.mutationID
        )
        entries[entry.id] = entry
        recordMutation(request.mutationID, fingerprint: fingerprint, value: .entry(entry))
        let recipients = activeParticipantIDs(contextID: request.shareContextID).filter { $0 != request.authorID }
        emit(kind: .replyAdded, actorID: request.authorID, contextID: request.shareContextID,
             targetEntryID: entry.id, recipients: recipients, now: request.createdAt)
        if loseNextReplyAcknowledgement {
            loseNextReplyAcknowledgement = false
            throw URLError(.timedOut)
        }
        return entry
    }

    func editEntry(entryID: UUID, authorID: UUID, content: String, expectedRevision: Int, mutationID: UUID, now: Date) throws -> Entry {
        let fingerprint = Self.fingerprint("edit-entry", [entryID, authorID], text: "\(expectedRevision):\(content)")
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .entry(let entry) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return entry
        }
        guard let entry = entries[entryID], canRead(entry: entry, userID: authorID) else { throw MultiplayerError.unauthorized }
        guard entry.user_id == authorID else { throw MultiplayerError.authorRequired }
        guard entry.deleted_at == nil else { throw MultiplayerError.notFound }
        guard entry.revision == expectedRevision else { throw MultiplayerError.staleRevision(current: entry.revision) }
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MultiplayerError.invalidRequest }
        let updated = entry.multiplayerCopy(
            content: content,
            revision: entry.revision + 1,
            updatedAt: now,
            lastMutationID: mutationID
        )
        entries[entryID] = updated
        recordMutation(mutationID, fingerprint: fingerprint, value: .entry(updated))
        emit(kind: .entryEdited, actorID: authorID, contextID: entry.share_context_id,
             targetEntryID: entryID, recipients: otherActiveParticipants(for: entry, excluding: authorID), now: now)
        return updated
    }

    func deleteEntry(entryID: UUID, authorID: UUID, expectedRevision: Int, mutationID: UUID, now: Date) throws -> Entry {
        let fingerprint = Self.fingerprint("delete-entry", [entryID, authorID], text: String(expectedRevision))
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .entry(let entry) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return entry
        }
        guard let entry = entries[entryID], canRead(entry: entry, userID: authorID) else { throw MultiplayerError.unauthorized }
        guard entry.user_id == authorID else { throw MultiplayerError.authorRequired }
        guard entry.deleted_at == nil else { throw MultiplayerError.notFound }
        guard entry.revision == expectedRevision else { throw MultiplayerError.staleRevision(current: entry.revision) }
        let tombstone = entry.multiplayerCopy(
            content: "",
            attachments: .some(nil),
            revision: entry.revision + 1,
            updatedAt: now,
            deletedAt: now,
            deletedBy: authorID,
            lastMutationID: mutationID
        )
        entries[entryID] = tombstone
        recordMutation(mutationID, fingerprint: fingerprint, value: .entry(tombstone))
        emit(kind: .entryDeleted, actorID: authorID, contextID: entry.share_context_id,
             targetEntryID: entryID, recipients: otherActiveParticipants(for: entry, excluding: authorID), now: now)
        return tombstone
    }

    // MARK: References and attachments

    func reference(id: UUID, viewerID: UUID) throws -> MultiplayerReferenceView {
        guard let record = references[id] else { throw MultiplayerError.notFound }
        return try referenceView(record, viewerID: viewerID)
    }

    func requestAccess(referenceID: UUID, requesterID: UUID, mutationID: UUID, now: Date) throws -> MultiplayerAccessRequest {
        let fingerprint = Self.fingerprint("request-access", [referenceID, requesterID], text: nil)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .accessRequest(let request) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return request
        }
        guard let record = references[referenceID],
              let source = entries[record.sourceEntryID], canRead(entry: source, userID: requesterID),
              let target = entries[record.targetEntryID], !canRead(entry: target, userID: requesterID) else {
            throw MultiplayerError.invalidRequest
        }
        if let existing = accessRequests.values.first(where: {
            $0.referenceID == referenceID && $0.requesterID == requesterID && $0.state == .pending
        }) {
            recordMutation(mutationID, fingerprint: fingerprint, value: .accessRequest(existing))
            return existing
        }
        let request = MultiplayerAccessRequest(
            id: UUID(), referenceID: referenceID, requesterID: requesterID,
            state: .pending, createdAt: now
        )
        accessRequests[request.id] = request
        recordMutation(mutationID, fingerprint: fingerprint, value: .accessRequest(request))
        emit(kind: .accessRequested, actorID: requesterID, contextID: source.share_context_id,
             targetEntryID: nil, recipients: [target.user_id], now: now)
        return request
    }

    func requestAttachmentAccess(attachmentID: UUID, viewerID: UUID, now: Date) throws -> MultiplayerAttachmentAccess {
        guard let record = attachments[attachmentID],
              let entry = entries[record.descriptor.entryID], canRead(entry: entry, userID: viewerID),
              entry.deleted_at == nil else { throw MultiplayerError.unauthorized }
        // The secret object path is used only as signing material. It never
        // appears in the returned URL.
        let opaque = Self.hash("\(record.storageObjectPath)|\(viewerID.uuidString)|\(now.timeIntervalSince1970)")
        return MultiplayerAttachmentAccess(
            attachmentID: attachmentID,
            signedURL: URL(string: "https://demo.kebab.invalid/attachment/\(opaque.prefix(40))")!,
            expiresAt: now.addingTimeInterval(15 * 60)
        )
    }

    // MARK: Notifications and deep links

    func markNotificationRead(notificationID: UUID, userID: UUID, mutationID: UUID, now: Date) throws -> MultiplayerNotification {
        let fingerprint = Self.fingerprint("read-notification", [notificationID, userID], text: nil)
        if let previous = try previousMutation(mutationID, fingerprint: fingerprint) {
            guard case .notification(let notification) = previous else { throw MultiplayerError.duplicateMutationMismatch }
            return notification
        }
        guard let existing = notificationsByID[notificationID], existing.recipientID == userID,
              notificationIsStillAuthorized(existing, userID: userID) else { throw MultiplayerError.unauthorized }
        let updated = MultiplayerNotification(
            id: existing.id,
            eventID: existing.eventID,
            recipientID: existing.recipientID,
            createdAt: existing.createdAt,
            readAt: existing.readAt ?? now
        )
        notificationsByID[notificationID] = updated
        recordMutation(mutationID, fingerprint: fingerprint, value: .notification(updated))
        return updated
    }

    func resolveDeepLink(_ route: MultiplayerDeepLinkRoute, userID: UUID) throws -> MultiplayerDeepLinkDestination {
        switch route {
        case .invite(let opaqueToken):
            guard let invite = invites.values.first(where: { $0.tokenHash == Self.hash(opaqueToken) }) else {
                throw MultiplayerError.invalidInvite
            }
            guard invite.recipientID == userID else { throw MultiplayerError.inviteRecipientMismatch }
            guard invite.state != .revoked else { throw MultiplayerError.inviteRevoked }
            return .pendingInvite(opaqueToken: opaqueToken)
        case .entry(let id):
            return try entryDestination(id: id, userID: userID)
        case .activity(let notificationID):
            guard let notification = notificationsByID[notificationID], notification.recipientID == userID,
                  notificationIsStillAuthorized(notification, userID: userID),
                  let target = events[notification.eventID]?.targetEntryID else { throw MultiplayerError.unauthorized }
            return try entryDestination(id: target, userID: userID)
        }
    }

    // MARK: Helpers

    private func entryDestination(id: UUID, userID: UUID) throws -> MultiplayerDeepLinkDestination {
        guard let entry = entries[id], canRead(entry: entry, userID: userID) else { throw MultiplayerError.unauthorized }
        return .entry(rootID: entry.root_id ?? entry.id, contextEntryID: entry.id)
    }

    private func referenceView(_ record: ReferenceRecord, viewerID: UUID) throws -> MultiplayerReferenceView {
        guard let source = entries[record.sourceEntryID], canRead(entry: source, userID: viewerID) else {
            throw MultiplayerError.unauthorized
        }
        if let target = entries[record.targetEntryID], canRead(entry: target, userID: viewerID) {
            return MultiplayerReferenceView(
                id: record.id,
                sourceEntryID: record.sourceEntryID,
                state: .accessible,
                accessibleTargetEntryID: target.id
            )
        }
        return .locked(id: record.id, sourceEntryID: record.sourceEntryID)
    }

    private func canRead(entry: Entry, userID: UUID) -> Bool {
        if let contextID = entry.share_context_id {
            return hasActiveAccess(contextID: contextID, userID: userID)
        }
        return entry.user_id == userID
    }

    private func hasActiveAccess(contextID: UUID, userID: UUID) -> Bool {
        if contexts[contextID]?.creatorID == userID { return true }
        return memberships[UserContextKey(contextID: contextID, userID: userID)]?.state == .active
    }

    private func activeParticipantIDs(contextID: UUID) -> [UUID] {
        memberships.values.filter { $0.shareContextID == contextID && $0.state == .active }.map(\.userID)
    }

    private func otherActiveParticipants(for entry: Entry, excluding userID: UUID) -> [UUID] {
        guard let contextID = entry.share_context_id else { return [] }
        return activeParticipantIDs(contextID: contextID).filter { $0 != userID }
    }

    private func visibleNotifications(for userID: UUID) -> [MultiplayerNotification] {
        notificationsByID.values.filter {
            $0.recipientID == userID && notificationIsStillAuthorized($0, userID: userID)
        }.sorted { $0.createdAt > $1.createdAt }
    }

    private func notificationIsStillAuthorized(_ notification: MultiplayerNotification, userID: UUID) -> Bool {
        guard let event = events[notification.eventID] else { return false }
        guard let contextID = event.shareContextID else { return true }
        return hasActiveAccess(contextID: contextID, userID: userID)
    }

    private func emit(
        kind: MultiplayerActivityKind,
        actorID: UUID,
        contextID: UUID?,
        targetEntryID: UUID?,
        recipients: [UUID],
        now: Date
    ) {
        let event = MultiplayerActivityEvent(
            id: UUID(), shareContextID: contextID, actorID: actorID,
            kind: kind, targetEntryID: targetEntryID, occurredAt: now
        )
        events[event.id] = event
        for recipient in Set(recipients) where recipient != actorID {
            let notification = MultiplayerNotification(
                id: UUID(), eventID: event.id, recipientID: recipient,
                createdAt: now, readAt: nil
            )
            notificationsByID[notification.id] = notification
        }
    }

    private func previousMutation(_ id: UUID, fingerprint: String) throws -> MutationValue? {
        guard let previous = mutations[id] else { return nil }
        guard previous.fingerprint == fingerprint else { throw MultiplayerError.duplicateMutationMismatch }
        return previous.value
    }

    private func recordMutation(_ id: UUID, fingerprint: String, value: MutationValue) {
        mutations[id] = MutationRecord(fingerprint: fingerprint, value: value)
        mutationApplicationCounts[id, default: 0] += 1
    }

    private static func seedEntries() -> [UUID: Entry] {
        let created = MultiplayerDemoIdentity.fixtureDate
        let root = Entry(
            id: MultiplayerDemoIdentity.rootEntry,
            user_id: MultiplayerDemoIdentity.userA,
            parent_id: nil,
            root_id: nil,
            depth: 0,
            content: "Picnic plan for Saturday",
            created_at: created,
            pinned_at: nil,
            isContentHidden: false,
            comment_count: 1,
            resurface_count: 0,
            fire_count: 0,
            attachments: nil,
            collection_id: nil,
            collection_name: nil,
            collection_parent_id: nil,
            collection_parent_name: nil,
            revision: 1,
            updated_at: created
        )
        let reply = Entry(
            id: MultiplayerDemoIdentity.existingReply,
            user_id: MultiplayerDemoIdentity.userA,
            parent_id: root.id,
            root_id: root.id,
            depth: 1,
            content: "Bring a blanket",
            created_at: created.addingTimeInterval(60),
            pinned_at: nil,
            isContentHidden: false,
            comment_count: nil,
            resurface_count: 0,
            fire_count: 0,
            attachments: nil,
            collection_id: nil,
            collection_name: nil,
            collection_parent_id: nil,
            collection_parent_name: nil,
            revision: 1,
            updated_at: created.addingTimeInterval(60)
        )
        let privateEntry = Entry(
            id: MultiplayerDemoIdentity.privateEntry,
            user_id: MultiplayerDemoIdentity.userA,
            parent_id: nil,
            root_id: nil,
            depth: 0,
            content: "Private planning notes",
            created_at: created.addingTimeInterval(-60),
            pinned_at: nil,
            isContentHidden: false,
            comment_count: 0,
            resurface_count: 0,
            fire_count: 0,
            attachments: nil,
            collection_id: nil,
            collection_name: nil,
            collection_parent_id: nil,
            collection_parent_name: nil,
            revision: 1,
            updated_at: created.addingTimeInterval(-60)
        )
        return [root.id: root, reply.id: reply, privateEntry.id: privateEntry]
    }

    private static func entryOrder(_ lhs: Entry, _ rhs: Entry) -> Bool {
        if lhs.created_at == rhs.created_at { return lhs.id.uuidString > rhs.id.uuidString }
        return lhs.created_at > rhs.created_at
    }

    private static func entryOrderAscending(_ lhs: Entry, _ rhs: Entry) -> Bool {
        if lhs.created_at == rhs.created_at { return lhs.id.uuidString < rhs.id.uuidString }
        return lhs.created_at < rhs.created_at
    }

    private static func opaqueToken() -> String {
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func fingerprint(_ operation: String, _ ids: [UUID], text: String?) -> String {
        hash(([operation] + ids.map(\.uuidString) + [text ?? ""]).joined(separator: "|"))
    }

    private static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
