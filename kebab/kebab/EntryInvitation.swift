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
    var viewer: UUID?

    func belongs(to account: UUID) -> Bool {
        (viewer == nil || viewer == account) && (acceptingUser == nil || acceptingUser == account)
    }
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

    init(email: String?, token: String = MultiplayerLink.make().token) {
        mutationID = UUID()
        self.email = email
        self.token = token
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

nonisolated struct ReusableInvitationDraft: Codable, Sendable {
    var operation = InvitationOperation(email: nil)
    var expiresAt: Date?

    var isCurrent: Bool {
        (expiresAt ?? operation.startedAt.addingTimeInterval(7 * 86_400)) > .now
    }
}

nonisolated struct InvitationPreview: Decodable, Sendable {
    enum State: String, Decodable, Sendable { case pending, accepted, revoked, expired, unavailable }
    let state: State
    var inviter: String?
    var has_avatar: Bool?
    var entry_id: UUID?
    var teaser: String?
    var has_attachments: Bool?
    var reusable: Bool?
}

extension MultiplayerRepository {
    func sendInvitation(entryID: UUID, operation: InvitationOperation) async throws {
        try await supabase.functions.invoke("multiplayer-share-email", options: .init(body: InvitationSend(
            p_entry_id: entryID, p_email: operation.email,
            p_opaque_token: operation.token, p_mutation_id: operation.mutationID
        )))
    }

    func createInvitation(entryID: UUID, operation: InvitationOperation) async throws -> Date {
        let request = CreateInvitation(
            p_entry_id: entryID, p_opaque_token: operation.token, p_mutation_id: operation.mutationID
        )
        guard let owner = supabase.auth.currentSession?.user.id else { throw CancellationError() }
        do {
            return try await supabase.rpc("multiplayer_create_invitation_114", params: request).execute().value
        } catch let format as PostgrestError where format.code == "K1181" {
            let copies: [InvitationImageCopy] = try await supabase.rpc(
                "multiplayer_invitation_image_copies_119", params: ["p_entry_id": entryID]
            ).execute().value
            guard !copies.isEmpty else { throw format }
            for copy in copies {
                guard supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
                do {
                    try await supabase.storage.from(AttachmentStorage.imagesBucket)
                        .copy(from: copy.source_key, to: copy.private_key,
                              options: DestinationOptions(destinationBucket: AttachmentStorage.filesBucket))
                } catch where AttachmentStorage.isDuplicateUpload(error) {
                    // The RPC verifies the existing copy before binding it.
                }
            }
            guard supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
            return try await supabase.rpc("multiplayer_create_invitation_media_119", params: request).execute().value
        }
    }

    func previewInvitation(_ proof: InvitationProof) async throws -> InvitationPreview {
        try await supabase.rpc("multiplayer_preview_invitation_114", params: proof).execute().value
    }

    func invitationAvatar(_ proof: InvitationProof, reusable: Bool) async throws -> Data {
        if reusable, let token = proof.p_opaque_token {
            return try await supabase.functions.invoke(
                "multiplayer-invitation-preview/avatar", options: .init(body: ["token": token])
            ) { data, _ in data }
        }
        return try await supabase.functions.invoke(
            "multiplayer-share-email/avatar", options: .init(body: proof)
        ) { data, _ in data }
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

    private nonisolated struct InvitationSend: Encodable {
        let p_entry_id: UUID
        let p_email: String?
        let p_opaque_token: String
        let p_mutation_id: UUID
        let invitation = 114
    }

    private nonisolated struct InvitationImageCopy: Decodable, Sendable {
        let source_key: String
        let private_key: String
    }

    private nonisolated struct CreateInvitation: Encodable {
        let p_entry_id: UUID
        let p_opaque_token: String
        let p_mutation_id: UUID
    }

    private nonisolated struct AcceptInvitation: Encodable {
        let p_invite_id: UUID?
        let p_opaque_token: String?
        let p_mutation_id: UUID
    }
}
