import Foundation
import Testing
@testable import kebab

struct EntryInvitationTests {
    @Test
    func acceptanceRetryRetainsItsMutationAndActorInProtectedStorage() throws {
        let key = "test-invitation-\(UUID())"
        defer { InvitationVault.clear(key) }
        let recipient = UUID()
        var pending = PendingInvitation(proof: InvitationProof(link: .make()))
        pending.acceptingUser = recipient

        try #require(InvitationVault.write(pending, key: key))
        let restored = try #require(InvitationVault.read(PendingInvitation.self, key: key))
        #expect(restored.id == pending.id)
        #expect(restored.acceptingUser == recipient)
        #expect(restored.proof == pending.proof)

        pending.deferred = true
        try #require(InvitationVault.write(pending, key: key))
        #expect(InvitationVault.read(PendingInvitation.self, key: key)?.deferred == true)
    }

    @Test
    func senderRetryRetainsItsMutationAndCreationTime() throws {
        let original = InvitationOperation(email: "recipient@example.invalid")
        let restored = try JSONDecoder().decode(InvitationOperation.self, from: JSONEncoder().encode(original))
        #expect(restored.mutationID == original.mutationID)
        #expect(restored.startedAt == original.startedAt)
        #expect(restored.link == original.link)
    }
}
