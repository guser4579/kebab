import Foundation
import Security
import Supabase

nonisolated struct InvitationProof: Codable, Hashable, Sendable {
    let p_invite_id: UUID?
    let p_opaque_token: String?

    init(id: UUID) {
        p_invite_id = id
        p_opaque_token = nil
    }

    init(link: MultiplayerLink) {
        p_invite_id = nil
        p_opaque_token = link.token
    }
}

nonisolated struct PendingInvitation: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let proof: InvitationProof?
    let receivedAt: Date
    var acceptingUser: UUID?
    var deferred = false

    init(proof: InvitationProof?) {
        id = UUID()
        self.proof = proof
        receivedAt = Date()
    }

    init?(url: URL) {
        guard MultiplayerLink.recognizes(url) else { return nil }
        self.init(proof: MultiplayerLink(url: url).map(InvitationProof.init))
    }
}

nonisolated struct InvitationOperation: Codable, Sendable {
    let mutationID: UUID
    let email: String?
    let token: String
    let startedAt: Date

    init(email: String?) {
        mutationID = UUID()
        self.email = email
        token = MultiplayerLink.make().token
        startedAt = Date()
    }

    var link: MultiplayerLink { MultiplayerLink(token: token) }
}

/// Device-only, protected persistence for capabilities and mutation receipts.
/// No token or recipient address is stored in defaults, snapshots or logs.
nonisolated enum InvitationVault {
    private static let service = "com.sean.kebab.invitation"

    static var pending: PendingInvitation? {
        let saved = read(PendingInvitation.self, key: "pending")
        guard let saved, Date().timeIntervalSince(saved.receivedAt) < 8 * 86_400 else { return nil }
        return saved
    }

    @discardableResult
    static func save(_ invitation: PendingInvitation) -> Bool {
        write(invitation, key: "pending")
    }

    static func clearPending() { clear("pending") }

    static func read<Value: Decodable>(_ type: Value.Type, key: String) -> Value? {
        var request = query(key)
        request[kSecReturnData] = true
        request[kSecMatchLimit] = kSecMatchLimitOne
        var value: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &value) == errSecSuccess,
              let data = value as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    @discardableResult
    static func write<Value: Encodable>(_ value: Value, key: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        let request = query(key)
        let update = SecItemUpdate(request as CFDictionary, [kSecValueData: data] as CFDictionary)
        if update == errSecSuccess { return true }
        guard update == errSecItemNotFound else { return false }
        var item = request
        item[kSecValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func clear(_ key: String) {
        SecItemDelete(query(key) as CFDictionary)
    }

    private static func query(_ key: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key]
    }
}

nonisolated struct InvitationPreview: Decodable, Sendable {
    enum State: String, Decodable, Sendable { case pending, accepted, revoked, expired, unavailable }
    let state: State
    let inviter: String?
    let has_avatar: Bool?
    let entry_id: UUID?
}

nonisolated struct ReceivedInvitation: Decodable, Identifiable, Sendable {
    let id: UUID
    let inviter: String
}

nonisolated struct SentInvitation: Decodable, Identifiable, Sendable {
    let id: UUID
    let by_email: Bool
    let created_at: Date
    let accepted: Bool
}

extension MultiplayerRepository {
    func sendInvitation(entryID: UUID, operation: InvitationOperation) async throws {
        try await supabase.functions.invoke("multiplayer-share-email", options: .init(body: InvitationSend(
            p_entry_id: entryID, p_email: operation.email,
            p_opaque_token: operation.token, p_mutation_id: operation.mutationID
        )))
    }

    func createInvitation(entryID: UUID, operation: InvitationOperation) async throws {
        let _: UUID = try await supabase.rpc("multiplayer_create_invitation_113", params: InvitationSend(
            p_entry_id: entryID, p_email: nil,
            p_opaque_token: operation.token, p_mutation_id: operation.mutationID, invitation: nil
        )).execute().value
    }

    func outgoingInvitations(_ entryID: UUID) async throws -> [SentInvitation] {
        try await supabase.rpc("multiplayer_outgoing_invitations_113", params: ["p_entry_id": entryID]).execute().value
    }

    func incomingInvitations() async throws -> [ReceivedInvitation] {
        try await supabase.rpc("multiplayer_pending_invitations_113").execute().value
    }

    func previewInvitation(_ proof: InvitationProof) async throws -> InvitationPreview {
        try await supabase.rpc("multiplayer_preview_invitation_113", params: proof).execute().value
    }

    func invitationAvatar(_ proof: InvitationProof) async throws -> Data {
        try await supabase.functions.invoke("multiplayer-share-email/avatar", options: .init(body: proof)) { data, _ in data }
    }

    func acceptInvitation(_ invitation: PendingInvitation, proof: InvitationProof) async throws -> InvitationPreview {
        try await supabase.rpc("multiplayer_accept_invitation_113", params: AcceptInvitation(
            p_invite_id: proof.p_invite_id, p_opaque_token: proof.p_opaque_token, p_mutation_id: invitation.id
        )).execute().value
    }

    func invitationAccessChanges() async throws -> [UUID] {
        struct Signal: Decodable { let subject_id: UUID? }
        let signals: [Signal] = try await supabase.from("multiplayer_realtime_signals")
            .select("subject_id").eq("kind", value: "membership_changed")
            .not("subject_id", operator: .is, value: "null")
            .order("created_at", ascending: false).limit(100).execute().value
        return Array(Set(signals.compactMap(\.subject_id)))
    }

    func revokeInvitation(_ id: UUID, mutationID: UUID) async throws {
        _ = try await supabase.rpc("multiplayer_revoke_invitation_113", params: [
            "p_invite_id": id, "p_mutation_id": mutationID
        ]).execute()
    }

    private nonisolated struct InvitationSend: Encodable {
        let p_entry_id: UUID
        let p_email: String?
        let p_opaque_token: String
        let p_mutation_id: UUID
        var invitation: Int? = 113

        enum CodingKeys: String, CodingKey {
            case p_entry_id, p_email, p_opaque_token, p_mutation_id, invitation
        }

        func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: CodingKeys.self)
            try fields.encode(p_entry_id, forKey: .p_entry_id)
            try fields.encode(p_email, forKey: .p_email)
            try fields.encode(p_opaque_token, forKey: .p_opaque_token)
            try fields.encode(p_mutation_id, forKey: .p_mutation_id)
            try fields.encodeIfPresent(invitation, forKey: .invitation)
        }
    }

    private nonisolated struct AcceptInvitation: Encodable {
        let p_invite_id: UUID?
        let p_opaque_token: String?
        let p_mutation_id: UUID
    }
}
