import Foundation
import Testing
@testable import kebab

struct FirstExperienceTests {
    @Test(arguments: [InvitationMethod.email, .link])
    func eligibilityUsesOnlyConfirmedFields(_ method: InvitationMethod) throws {
        let old = "first.identity." + UUID().uuidString
        UserDefaults.standard.set(true, forKey: old)
        defer { UserDefaults.standard.removeObject(forKey: old) }
        let path = "saved/avatar.jpg"
        for name in [nil, "", " \t\n", " Avery "] as [String?] {
            for avatar in [nil, "", "  ", path] as [String?] {
                let profile = InvitationProfile(name: name, avatar: avatar)
                let incomplete = name != " Avery " || avatar != path
                #expect(profile.isIncomplete == incomplete)
                var flow = InvitationContinuation()
                flow.email = "author@example.invalid"
                for _ in 0..<3 {
                    let directCopy = flow.choose(method, profile: profile)
                    #expect(directCopy == (method == .link && !incomplete))
                    if incomplete {
                        #expect(flow.step == .identity(method))
                        #expect(flow.offeredProfile == profile)
                        let duplicate = flow.choose(.link, profile: nil)
                        #expect(!duplicate)
                        #expect(flow.step == .identity(method))
                    }
                    flow.resume()
                    flow.resume()
                    let repeated = flow.choose(method, profile: profile)
                    #expect(!repeated)
                    #expect(flow.offeredProfile == nil)
                    #expect(flow.step == (method == .email ? .email : .confirmCopy))
                    #expect(flow.email == "author@example.invalid")
                    flow.back()
                    flow.resume()
                    #expect(flow.step == .menu)
                }
            }
        }
        var unknown = InvitationContinuation()
        let direct = unknown.choose(method, profile: nil)
        #expect(direct == (method == .link))
        #expect(unknown.offeredProfile == nil)
    }

    @Test func meaningfulPartialEditsPreserveExistingFields() {
        let empty = InvitationProfile(name: nil, avatar: nil)
        #expect(!empty.canSave(" \n ", addingPhoto: false))
        #expect(empty.canSave("", addingPhoto: true))
        #expect(empty.nameToSave("") == nil)
        #expect(empty.canSave(" Sam ", addingPhoto: false))
        #expect(empty.canSave(" Sam ", addingPhoto: true))
        let named = InvitationProfile(name: "Sam", avatar: nil)
        #expect(!named.canSave(" Sam ", addingPhoto: false))
        #expect(!named.canSave("", addingPhoto: false))
        #expect(named.nameToSave("") == "Sam")
        #expect(named.canSave("", addingPhoto: true))
        let photo = InvitationProfile(name: nil, avatar: "avatar.jpg")
        #expect(photo.canSave("Sam", addingPhoto: false))
        #expect(photo.avatar == "avatar.jpg")
        #expect(!photo.canSave(" ", addingPhoto: false))
    }

    @Test func removingEitherFieldReopensOnlyTheNextAttempt() {
        let complete = InvitationProfile(name: "Avery", avatar: "saved.jpg")
        var flow = InvitationContinuation()
        for partial in [InvitationProfile(name: nil, avatar: complete.avatar),
                        InvitationProfile(name: complete.name, avatar: nil),
                        InvitationProfile(name: nil, avatar: nil)] {
            let direct = flow.choose(.link, profile: complete)
            #expect(direct)
            flow.back()
            let copy = flow.choose(.link, profile: partial)
            #expect(!copy)
            #expect(flow.step == .identity(.link))
            flow.resume()
            #expect(flow.step == .confirmCopy)
            flow.back()
        }
    }

    @Test func unreadablePhotoDoesNotProduceAStagedAvatar() {
        #expect(ImageDecode.downsampled(Data([0, 1, 2]), maxPixel: 1200) == nil)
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
