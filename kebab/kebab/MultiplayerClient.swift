import Foundation
import Supabase

/// The single client contract shared by the live Supabase adapter and the
/// explicitly selected deterministic demo adapter. No implementation is
/// allowed to silently fall back from live data to mock state.
nonisolated protocol MultiplayerClient: Sendable {
    func snapshot(for userID: UUID) async throws -> MultiplayerSnapshot
    func thread(rootEntryID: UUID, viewerID: UUID) async throws -> MultiplayerThreadSnapshot

    func createInvite(
        rootEntryID: UUID,
        creatorID: UUID,
        recipientID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerInviteLink

    func revokeInvite(
        inviteID: UUID,
        actorID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerMutationReceipt

    func acceptInvite(
        opaqueToken: String,
        userID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerMembershipChange

    func setHidden(
        shareContextID: UUID,
        userID: UUID,
        hidden: Bool,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerPerUserState

    func leave(
        shareContextID: UUID,
        userID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerMembershipChange

    func revokeMember(
        shareContextID: UUID,
        memberID: UUID,
        actorID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerMembershipChange

    func addReply(_ request: MultiplayerReplyRequest) async throws -> Entry

    func editEntry(
        entryID: UUID,
        authorID: UUID,
        content: String,
        expectedRevision: Int,
        mutationID: UUID,
        now: Date
    ) async throws -> Entry

    func deleteEntry(
        entryID: UUID,
        authorID: UUID,
        expectedRevision: Int,
        mutationID: UUID,
        now: Date
    ) async throws -> Entry

    func reference(id: UUID, viewerID: UUID) async throws -> MultiplayerReferenceView
    func requestAccess(
        referenceID: UUID,
        requesterID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerAccessRequest

    func requestAttachmentAccess(
        attachmentID: UUID,
        viewerID: UUID,
        now: Date
    ) async throws -> MultiplayerAttachmentAccess

    func notifications(for userID: UUID) async throws -> [MultiplayerNotification]
    func markNotificationRead(
        notificationID: UUID,
        userID: UUID,
        mutationID: UUID,
        now: Date
    ) async throws -> MultiplayerNotification

    func resolveDeepLink(
        _ route: MultiplayerDeepLinkRoute,
        userID: UUID
    ) async throws -> MultiplayerDeepLinkDestination
}

// MARK: - Live Supabase shell

/// Proposed cohesive live adapter. It is deliberately unavailable in this
/// slice: the unapplied migration exposes lower-level `multiplayer_*` RPCs,
/// while this type expects DTO-returning `multiplayer_v1_*` wrappers. Enabling
/// it before those wrappers and approved staging validation exist would turn
/// a known contract mismatch into runtime failures. The playable demo never
/// constructs this type and never falls back from live data to mock state.
nonisolated final class SupabaseMultiplayerClient: MultiplayerClient, @unchecked Sendable {
    private let supabase: SupabaseClient

    @available(*, unavailable, message: "Live multiplayer requires matching multiplayer_v1 RPC wrappers and approved staging validation.")
    init(supabase: SupabaseClient) {
        self.supabase = supabase
    }

    func snapshot(for userID: UUID) async throws -> MultiplayerSnapshot {
        try await call("multiplayer_v1_snapshot", SnapshotParams(p_user_id: userID))
    }

    func thread(rootEntryID: UUID, viewerID: UUID) async throws -> MultiplayerThreadSnapshot {
        try await call("multiplayer_v1_thread", ThreadParams(p_root_entry_id: rootEntryID, p_viewer_id: viewerID))
    }

    func createInvite(rootEntryID: UUID, creatorID: UUID, recipientID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerInviteLink {
        try await call("multiplayer_v1_create_invite", InviteParams(
            p_root_entry_id: rootEntryID, p_actor_id: creatorID, p_recipient_id: recipientID,
            p_mutation_id: mutationID, p_now: now
        ))
    }

    func revokeInvite(inviteID: UUID, actorID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerMutationReceipt {
        try await call("multiplayer_v1_revoke_invite", EntityMutationParams(
            p_entity_id: inviteID, p_actor_id: actorID, p_mutation_id: mutationID, p_now: now
        ))
    }

    func acceptInvite(opaqueToken: String, userID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerMembershipChange {
        try await call("multiplayer_v1_accept_invite", AcceptParams(
            p_opaque_token: opaqueToken, p_actor_id: userID, p_mutation_id: mutationID, p_now: now
        ))
    }

    func setHidden(shareContextID: UUID, userID: UUID, hidden: Bool, mutationID: UUID, now: Date) async throws -> MultiplayerPerUserState {
        try await call("multiplayer_v1_set_hidden", UserStateParams(
            p_share_context_id: shareContextID, p_actor_id: userID, p_hidden: hidden,
            p_mutation_id: mutationID, p_now: now
        ))
    }

    func leave(shareContextID: UUID, userID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerMembershipChange {
        try await call("multiplayer_v1_leave", ContextMutationParams(
            p_share_context_id: shareContextID, p_actor_id: userID, p_mutation_id: mutationID, p_now: now
        ))
    }

    func revokeMember(shareContextID: UUID, memberID: UUID, actorID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerMembershipChange {
        try await call("multiplayer_v1_revoke_member", MemberMutationParams(
            p_share_context_id: shareContextID, p_member_id: memberID, p_actor_id: actorID,
            p_mutation_id: mutationID, p_now: now
        ))
    }

    func addReply(_ request: MultiplayerReplyRequest) async throws -> Entry {
        try await call("multiplayer_v1_add_reply", request)
    }

    func editEntry(entryID: UUID, authorID: UUID, content: String, expectedRevision: Int, mutationID: UUID, now: Date) async throws -> Entry {
        try await call("multiplayer_v1_edit_entry", EditParams(
            p_entry_id: entryID, p_actor_id: authorID, p_content: content,
            p_expected_revision: expectedRevision, p_mutation_id: mutationID, p_now: now
        ))
    }

    func deleteEntry(entryID: UUID, authorID: UUID, expectedRevision: Int, mutationID: UUID, now: Date) async throws -> Entry {
        try await call("multiplayer_v1_delete_entry", RevisionMutationParams(
            p_entry_id: entryID, p_actor_id: authorID, p_expected_revision: expectedRevision,
            p_mutation_id: mutationID, p_now: now
        ))
    }

    func reference(id: UUID, viewerID: UUID) async throws -> MultiplayerReferenceView {
        try await call("multiplayer_v1_reference", ReferenceParams(p_reference_id: id, p_viewer_id: viewerID))
    }

    func requestAccess(referenceID: UUID, requesterID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerAccessRequest {
        try await call("multiplayer_v1_request_access", ReferenceMutationParams(
            p_reference_id: referenceID, p_actor_id: requesterID, p_mutation_id: mutationID, p_now: now
        ))
    }

    func requestAttachmentAccess(attachmentID: UUID, viewerID: UUID, now: Date) async throws -> MultiplayerAttachmentAccess {
        try await call("multiplayer_v1_attachment_access", AttachmentParams(
            p_attachment_id: attachmentID, p_viewer_id: viewerID, p_now: now
        ))
    }

    func notifications(for userID: UUID) async throws -> [MultiplayerNotification] {
        try await call("multiplayer_v1_notifications", ActorParams(p_actor_id: userID))
    }

    func markNotificationRead(notificationID: UUID, userID: UUID, mutationID: UUID, now: Date) async throws -> MultiplayerNotification {
        try await call("multiplayer_v1_mark_notification_read", NotificationMutationParams(
            p_notification_id: notificationID, p_actor_id: userID,
            p_mutation_id: mutationID, p_now: now
        ))
    }

    func resolveDeepLink(_ route: MultiplayerDeepLinkRoute, userID: UUID) async throws -> MultiplayerDeepLinkDestination {
        switch route {
        case .invite(let token):
            return .pendingInvite(opaqueToken: token)
        case .entry(let id):
            return try await call("multiplayer_v1_resolve_entry_link", EntryLinkParams(p_entry_id: id, p_actor_id: userID))
        case .activity(let notificationID):
            return try await call("multiplayer_v1_resolve_activity_link", ActivityLinkParams(
                p_notification_id: notificationID, p_actor_id: userID
            ))
        }
    }

    private func call<Value: Decodable, Params: Encodable>(_ name: String, _ params: Params) async throws -> Value {
        try await supabase.rpc(name, params: params).execute().value
    }

    private struct SnapshotParams: Encodable { let p_user_id: UUID }
    private struct ThreadParams: Encodable { let p_root_entry_id: UUID; let p_viewer_id: UUID }
    private struct InviteParams: Encodable {
        let p_root_entry_id: UUID; let p_actor_id: UUID; let p_recipient_id: UUID
        let p_mutation_id: UUID; let p_now: Date
    }
    private struct AcceptParams: Encodable { let p_opaque_token: String; let p_actor_id: UUID; let p_mutation_id: UUID; let p_now: Date }
    private struct EntityMutationParams: Encodable { let p_entity_id: UUID; let p_actor_id: UUID; let p_mutation_id: UUID; let p_now: Date }
    private struct ContextMutationParams: Encodable { let p_share_context_id: UUID; let p_actor_id: UUID; let p_mutation_id: UUID; let p_now: Date }
    private struct MemberMutationParams: Encodable {
        let p_share_context_id: UUID; let p_member_id: UUID; let p_actor_id: UUID
        let p_mutation_id: UUID; let p_now: Date
    }
    private struct UserStateParams: Encodable {
        let p_share_context_id: UUID; let p_actor_id: UUID; let p_hidden: Bool
        let p_mutation_id: UUID; let p_now: Date
    }
    private struct EditParams: Encodable {
        let p_entry_id: UUID; let p_actor_id: UUID; let p_content: String; let p_expected_revision: Int
        let p_mutation_id: UUID; let p_now: Date
    }
    private struct RevisionMutationParams: Encodable {
        let p_entry_id: UUID; let p_actor_id: UUID; let p_expected_revision: Int
        let p_mutation_id: UUID; let p_now: Date
    }
    private struct ReferenceParams: Encodable { let p_reference_id: UUID; let p_viewer_id: UUID }
    private struct ReferenceMutationParams: Encodable { let p_reference_id: UUID; let p_actor_id: UUID; let p_mutation_id: UUID; let p_now: Date }
    private struct AttachmentParams: Encodable { let p_attachment_id: UUID; let p_viewer_id: UUID; let p_now: Date }
    private struct ActorParams: Encodable { let p_actor_id: UUID }
    private struct NotificationMutationParams: Encodable {
        let p_notification_id: UUID; let p_actor_id: UUID; let p_mutation_id: UUID; let p_now: Date
    }
    private struct EntryLinkParams: Encodable { let p_entry_id: UUID; let p_actor_id: UUID }
    private struct ActivityLinkParams: Encodable { let p_notification_id: UUID; let p_actor_id: UUID }
}
