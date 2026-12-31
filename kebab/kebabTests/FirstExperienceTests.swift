import Foundation
import Testing
@testable import kebab

struct FirstExperienceTests {
    @Test func firstLoginNeedsConfirmationAndRetiresAfterCapture() throws {
        let key = "first-experience-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let state = FirstExperience(owner: UUID(), defaults: defaults)
        let now = Date()
        #expect(!state.isFirstConfirmation(confirmed: nil, signedIn: now))
        #expect(!state.isFirstConfirmation(confirmed: now, signedIn: nil))
        #expect(!state.isFirstConfirmation(confirmed: now, signedIn: now.addingTimeInterval(-1)))
        #expect(!state.isFirstConfirmation(confirmed: now, signedIn: now.addingTimeInterval(1)))
        #expect(state.isFirstConfirmation(confirmed: now, signedIn: now.addingTimeInterval(0.004)))
        state.keptEntry()
        #expect(!FirstExperience(owner: state.owner, defaults: defaults).isFirstConfirmation(confirmed: now, signedIn: now))
        #expect(!state.identityRetired)
        #expect(!FirstExperience(owner: UUID(), defaults: defaults).hasKeptEntry)
    }

    @Test func onlyFreshUnnamedProfilesQualifyRegardlessOfPhoto() throws {
        let group = "first-experience-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: group))
        defer { defaults.removePersistentDomain(forName: group) }
        let a = FirstExperience(owner: UUID(), defaults: defaults)
        let b = FirstExperience(owner: UUID(), defaults: defaults)
        for name in [nil, "", "  \n\t", "M", "  Al  "] as [String?] {
            for known in [false, true] {
                for shared in [false, true] {
                    let missing = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    #expect(a.canOfferName(confirmed: known, name: name, hasShared: shared) == (known && missing && !shared))
                }
            }
        }
        a.retireIdentity()
        a.keptEntry()
        let reopened = FirstExperience(owner: a.owner, defaults: defaults)
        #expect(!reopened.canOfferName(confirmed: true, name: nil, hasShared: false))
        #expect(b.canOfferName(confirmed: true, name: nil, hasShared: false))
        b.retireIdentity()
        reopened.remove()
        #expect(!a.hasKeptEntry && !a.identityRetired)
        #expect(b.identityRetired)
    }

    @Test(arguments: [InvitationMethod.email, .link])
    func continuationIsInertAndPreservesRecipient(_ method: InvitationMethod) {
        var flow = InvitationContinuation()
        flow.email = "fixture@example.invalid"
        flow.choose(method, offer: true)
        #expect(flow.step == .identity(method))
        flow.resume()
        #expect(flow.step == (method == .email ? .email : .confirmCopy))
        #expect(flow.email == "fixture@example.invalid")
        var direct = InvitationContinuation()
        direct.choose(method, offer: false)
        #expect(direct.step == flow.step)
        flow.step = .menu
        flow.resume()
        #expect(flow.step == .menu)
    }

    @Test func previewBindingAndQueuedAcceptanceNeverCrossAccounts() throws {
        var pending = PendingInvitation(proof: InvitationProof(link: .make()))
        let owner = UUID(), stranger = UUID()
        #expect(pending.belongs(to: owner))
        pending.viewer = owner
        #expect(!pending.belongs(to: stranger))
        let reopened = try JSONDecoder().decode(PendingInvitation.self, from: JSONEncoder().encode(pending))
        #expect(reopened.belongs(to: owner) && !reopened.belongs(to: stranger))
        pending.acceptingUser = stranger
        #expect(!pending.belongs(to: owner) && !pending.belongs(to: stranger))
        pending.viewer = nil
        #expect(pending.belongs(to: stranger) && !pending.belongs(to: owner))
    }

    @MainActor @Test func exitRiskCoversDraftAndPendingWorkOnlyForItsOwner() throws {
        let group = "first-experience-tests-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: group))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(group)
        defer {
            defaults.removePersistentDomain(forName: group)
            try? FileManager.default.removeItem(at: dir)
        }
        let a = FirstExperience(owner: UUID(), defaults: defaults)
        let b = FirstExperience(owner: UUID(), defaults: defaults)
        let outbox = OutboxStore(directory: dir)
        #expect(!outbox.hasPendingWork(owner: a.owner))
        let key = ComposerReplyDraft.key(owner: a.owner, parent: UUID())
        ComposerReplyDraft.save("draft", key: key, defaults: defaults)
        #expect(a.hasEditableWork() && !b.hasEditableWork())
        ComposerReplyDraft.clear(owner: a.owner.uuidString, defaults: defaults)
        #expect(!a.hasEditableWork())
        for suffix in ["draft", "draftfiles"] {
            let file = dir.appendingPathComponent("\(a.owner.uuidString).\(suffix)")
            try Data([1]).write(to: file)
            #expect(outbox.hasPendingWork(owner: a.owner) && !outbox.hasPendingWork(owner: b.owner))
            try FileManager.default.removeItem(at: file)
        }
        _ = try outbox.enqueue(content: "pending", images: [], linkURL: nil, collectionId: nil, authorUserId: a.owner)
        #expect(outbox.hasPendingWork(owner: a.owner) && !outbox.hasPendingWork(owner: b.owner))
        outbox.purge(owner: a.owner)
        #expect(!outbox.hasPendingWork(owner: a.owner))
    }
}
