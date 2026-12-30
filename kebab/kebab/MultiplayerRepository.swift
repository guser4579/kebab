import Foundation
import Supabase

nonisolated struct MultiplayerActivity: Codable, Equatable, Identifiable, Sendable {
    static let replyAddedKind = "reply_added"

    var isReplyActivity: Bool { kind == Self.replyAddedKind }
    var requiresTargetExposure: Bool { isReplyActivity || kind == "reaction_added" || kind == "member_joined" }

    var exactReplyTarget: ActivityReplyTarget? {
        guard isReplyActivity, let root_id, let entry_id, root_id != entry_id else { return nil }
        return ActivityReplyTarget(rootID: root_id, entryID: entry_id)
    }

    func redactedForCache() -> Self {
        var snapshot = self
        snapshot.actor = nil
        snapshot.root_label = nil
        snapshot.reminder_note = nil
        snapshot.emoji = nil
        return snapshot
    }

    let id: UUID
    let kind: String
    let entry_id: UUID?
    let created_at: Date
    var read_at: Date?
    var actor: EntryIdentity.Person?
    var root_id: UUID?
    var root_label: String?
    var request_id: UUID?
    var dismissed_at: Date?
    var snoozed_until: Date?
    var emoji: String?
    var reminder_note: String?
    var is_reply: Bool?

    func title(viewer: UUID?) -> String {
        switch kind {
        case "entry_shared": "An entry was shared with you"
        case "invite_accepted", "member_joined": "Joined a shared entry"
        case Self.replyAddedKind: "Commented on a shared entry"
        case "reaction_added": "Reacted \(emoji ?? "") to your \(is_reply == true ? "comment" : "entry")"
        case "reminder_due": "Reminder due"
        case "access_requested": "Someone requested access to a private reference"
        case "access_request_approved": "A private reference is now available"
        case "access_request_denied": "An access request was declined"
        default: "Sharing activity"
        }
    }
}

nonisolated struct MultiplayerReference: Decodable, Identifiable {
    let reference_id: UUID
    let access_state: String
    let target_entry_id: UUID?
    var id: UUID { reference_id }
}

nonisolated struct MultiplayerAccessRequest: Decodable, Identifiable {
    let request_id: UUID
    let target_entry_id: UUID
    let requester_name: String?
    let created_at: Date
    var id: UUID { request_id }
}

nonisolated struct MultiplayerLink: Equatable, Sendable {
    static let host = "guser4579.github.io"
    static let landingPath = "/kebab/"
    static let scheme = "kebab-multiplayer"
    private static let legacyHost = "kebab.example"
    let token: String

    init(token: String) {
        self.token = token
    }

    static func recognizes(_ url: URL) -> Bool {
        switch (url.scheme?.lowercased(), url.host?.lowercased()) {
        case (scheme, "invite"): true
        case ("https", host): url.path == "/kebab" || url.path == landingPath
        case ("https", legacyHost): url.path.hasPrefix("/invite/")
        default: false
        }
    }

    init?(url: URL) {
        guard Self.recognizes(url),
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil else { return nil }
        let token: String
        switch parts.host?.lowercased() {
        case Self.host:
            guard parts.percentEncodedPath == Self.landingPath,
                  let fragment = parts.percentEncodedFragment else { return nil }
            token = fragment
        case Self.legacyHost:
            guard parts.fragment == nil else { return nil }
            token = String(parts.percentEncodedPath.dropFirst("/invite/".count))
        default:
            guard parts.fragment == nil, parts.percentEncodedPath.hasPrefix("/") else { return nil }
            token = String(parts.percentEncodedPath.dropFirst())
        }
        guard token.utf8.count == 43, token.utf8.allSatisfy({
            (65...90).contains($0) || (97...122).contains($0) ||
            (48...57).contains($0) || $0 == 45 || $0 == 95
        }) else { return nil }
        self.token = token
    }

    var url: URL { URL(string: "https://\(Self.host)\(Self.landingPath)#\(token)")! }

    static func make() -> Self {
        var generator = SystemRandomNumberGenerator()
        let data = Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        return Self(token: data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: ""))
    }
}

nonisolated struct SharedEntryLink: Equatable, Identifiable {
    let token: String
    var id: String { token }

    init?(token: String) {
        guard token.utf8.count == 64,
              token.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        self.token = token
    }

    init?(url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == MultiplayerLink.scheme, parts.host?.lowercased() == "entry",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil, parts.fragment == nil, parts.percentEncodedPath.hasPrefix("/") else { return nil }
        self.init(token: String(parts.percentEncodedPath.dropFirst()))
    }

    var url: URL { URL(string: "\(MultiplayerLink.scheme)://entry/\(token)")! }
}

nonisolated struct SharedEntryLinkResolution: Decodable {
    enum State: String, Decodable { case available, locked, requested, denied, unavailable }
    let state: State
    let entry_id: UUID?
}

nonisolated struct SharedEntryLinkRequest: Decodable, Identifiable {
    let id: UUID
    let entry_id: UUID
    let requester_name: String
    let created_at: Date
}

nonisolated struct SharedEntryAttribution: Decodable {
    let author: String
    let sharer: String?
    let deleted_by: String?

    var byline: String {
        if let sharer { return "By \(author) · Shared by \(sharer)" }
        return "By \(author)"
    }
}

nonisolated enum NotificationBell {
    case standard, unread

    var asset: String { self == .unread ? "bell-dot" : "notification-01" }
    var label: String { self == .unread ? "Notifications, unread" : "Notifications" }
}

/// All actor identity comes from the Supabase session. None of these RPCs
/// accept a caller-supplied author or viewer.
struct MultiplayerRepository {
    let supabase: SupabaseClient

    func activityPage(before: UUID? = nil) async throws -> [MultiplayerActivity] {
        let parameters = before.map { ["p_before_id": $0] } ?? [:]
        return try await supabase.rpc("multiplayer_activity_page_127", params: parameters).execute().value
    }

    func activityReplyReceipts() async throws -> [ActivityReplyReceipt] {
        try await supabase.rpc("multiplayer_activity_reply_receipts_130").execute().value
    }

    func activitySubjectReceipts() async throws -> [ActivityReplyReceipt] {
        try await supabase.rpc("notification_unread_subjects_135").execute().value
    }

    func participants(for entryID: UUID) async throws -> [EntryIdentity.Person]? {
        try await supabase.rpc("multiplayer_entry_people_130", params: ["p_entry_id": entryID]).execute().value
    }

    func markReminderOpened(_ occurrence: ReminderOccurrence) async throws -> UUID? {
        nonisolated struct Arguments: Encodable, Sendable {
            let p_entry_id: UUID
            let p_schedule_created_at: Date
            let p_fire_at: Date
            let p_expected_user: UUID
        }
        return try await supabase.rpc("mark_reminder_activity_read_128", params: Arguments(
            p_entry_id: occurrence.entryId, p_schedule_created_at: occurrence.createdAt,
            p_fire_at: occurrence.fireAt, p_expected_user: occurrence.userId
        )).execute().value
    }

    func changeActivity(_ change: ActivityChange) async throws {
        nonisolated struct Parameters: Encodable, Sendable {
            let p_notification_ids: [UUID]
            let p_action: ActivityChange.Action
            let p_mutation_id: UUID
            let p_snoozed_until: Date?
        }
        _ = try await supabase.rpc("multiplayer_set_activity_state_127", params: Parameters(
            p_notification_ids: change.notificationIDs, p_action: change.action,
            p_mutation_id: change.id, p_snoozed_until: change.snoozedUntil
        )).execute()
    }

    func isVisibleInSearch(_ contextID: UUID, viewer: UUID) async throws -> Bool {
        struct Membership: Decodable { let context_id: UUID }
        let matches: [Membership] = try await supabase.from("multiplayer_share_members")
            .select("context_id")
            .eq("context_id", value: contextID)
            .eq("user_id", value: viewer)
            .eq("state", value: "active")
            .is("hidden_at", value: nil)
            .limit(1)
            .execute().value
        return !matches.isEmpty
    }

    func hide(_ contextID: UUID) async throws {
        _ = try await supabase.rpc("multiplayer_set_hidden", params: Hide(
            p_context_id: contextID, p_hidden: true, p_mutation_id: UUID()
        )).execute()
    }

    func leave(_ contextID: UUID) async throws {
        _ = try await supabase.rpc("multiplayer_leave_context", params: [
            "p_context_id": contextID, "p_mutation_id": UUID()
        ]).execute()
    }

    func references(sourceID: UUID) async throws -> [MultiplayerReference] {
        try await supabase.rpc("multiplayer_resolve_references", params: [
            "p_source_entry_id": sourceID
        ]).execute().value
    }

    func requestAccess(_ referenceID: UUID, mutationID: UUID) async throws {
        _ = try await supabase.rpc("multiplayer_request_access", params: [
            "p_reference_id": referenceID, "p_mutation_id": mutationID
        ]).execute()
    }

    func incomingAccessRequests() async throws -> [MultiplayerAccessRequest] {
        try await supabase.rpc("multiplayer_incoming_access_requests").execute().value
    }

    func resolveAccessRequest(_ id: UUID, approve: Bool, mutationID: UUID) async throws {
        _ = try await supabase.rpc("multiplayer_resolve_access_request", params: AccessDecision(
            p_request_id: id, p_approve: approve, p_mutation_id: mutationID
        )).execute()
    }

    func append(_ entry: Entry, contextID: UUID, parentID: UUID, attachments: [EntryAttachment]? = nil) async throws -> UUID {
        let function = attachments == nil ? "multiplayer_append_reply" : "multiplayer_append_reply_107"
        return try await supabase.rpc(function, params: Reply(
            p_entry_id: entry.id, p_context_id: contextID, p_parent_id: parentID,
            p_content: entry.content, p_mutation_id: entry.last_mutation_id ?? entry.id, p_attachments: attachments
        )).execute().value
    }

    func edit(_ entry: Entry, content: String, mutationID: UUID) async throws -> Int {
        try await supabase.rpc("multiplayer_update_entry", params: Edit(
            p_entry_id: entry.id, p_expected_revision: entry.revision,
            p_content: content, p_mutation_id: mutationID
        )).execute().value
    }

    func delete(_ entry: Entry, mutationID: UUID) async throws -> Int {
        try await supabase.rpc("multiplayer_delete_entry", params: Delete(
            p_entry_id: entry.id, p_expected_revision: entry.revision, p_mutation_id: mutationID
        )).execute().value
    }

    func resurface(_ id: UUID, mutationID: UUID) async throws -> Int {
        try await supabase.rpc("multiplayer_resurface_102", params: [
            "p_entry_id": id, "p_mutation_id": mutationID
        ]).execute().value
    }

    func attribution(_ id: UUID) async throws -> SharedEntryAttribution? {
        try await supabase.rpc("multiplayer_entry_attribution", params: ["p_entry_id": id]).execute().value
    }

    func checklist(_ id: UUID) async throws -> SharedChecklistState? {
        try await supabase.rpc("multiplayer_checklist_state", params: ["p_entry_id": id]).execute().value
    }

    func setChecklistItem(_ change: SharedChecklistChange) async throws -> SharedChecklistState {
        try await supabase.rpc("multiplayer_set_checklist_item_102", params: change).execute().value
    }

    func hasEntryLink(_ id: UUID) async throws -> Bool {
        try await supabase.rpc("multiplayer_has_entry_link", params: ["p_entry_id": id]).execute().value
    }

    func copyLink(_ id: UUID) async throws -> SharedEntryLink? {
        let token: String = try await supabase.rpc("multiplayer_copy_entry_link", params: ["p_entry_id": id]).execute().value
        return SharedEntryLink(token: token)
    }

    func revokeLink(_ id: UUID) async throws {
        _ = try await supabase.rpc("multiplayer_revoke_entry_link", params: ["p_entry_id": id]).execute()
    }

    func resolveLink(_ link: SharedEntryLink) async throws -> SharedEntryLinkResolution {
        try await supabase.rpc("multiplayer_open_entry_link", params: ["p_token": link.token]).execute().value
    }

    func requestLink(_ link: SharedEntryLink) async throws -> SharedEntryLinkResolution {
        try await supabase.rpc("multiplayer_request_entry_link", params: ["p_token": link.token]).execute().value
    }

    func incomingLinkRequests() async throws -> [SharedEntryLinkRequest] {
        try await supabase.rpc("multiplayer_entry_link_requests").execute().value
    }

    func decideLinkRequest(_ id: UUID, approve: Bool) async throws {
        _ = try await supabase.rpc("multiplayer_decide_entry_link", params: LinkDecision(
            p_request_id: id, p_approve: approve
        )).execute()
    }

    func hasUnread() async throws -> Bool {
        try await supabase.rpc("multiplayer_activity_has_unread_127").execute().value
    }

    private nonisolated struct LinkDecision: Encodable {
        let p_request_id: UUID
        let p_approve: Bool
    }

    private nonisolated struct Hide: Encodable {
        let p_context_id: UUID
        let p_hidden: Bool
        let p_mutation_id: UUID
    }
    private nonisolated struct AccessDecision: Encodable {
        let p_request_id: UUID
        let p_approve: Bool
        let p_mutation_id: UUID
    }
    private nonisolated struct Reply: Encodable {
        let p_entry_id: UUID
        let p_context_id: UUID
        let p_parent_id: UUID
        let p_content: String
        let p_mutation_id: UUID
        let p_attachments: [EntryAttachment]?
    }
    private nonisolated struct Edit: Encodable {
        let p_entry_id: UUID
        let p_expected_revision: Int
        let p_content: String
        let p_mutation_id: UUID
    }
    private nonisolated struct Delete: Encodable {
        let p_entry_id: UUID
        let p_expected_revision: Int
        let p_mutation_id: UUID
    }
}
