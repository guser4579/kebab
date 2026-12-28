import Foundation
import Testing
@testable import kebab

@MainActor
struct MultiplayerClientTests {
    nonisolated private static let now = MultiplayerDemoIdentity.fixtureDate.addingTimeInterval(10_000)

    @Test("Creator shares one canonical thread through a seven-day opaque invite")
    func shareAcceptAndDuplicateAcceptance() async throws {
        let client = DemoMultiplayerClient()
        let createMutation = UUID()
        let link = try await client.createInvite(
            rootEntryID: MultiplayerDemoIdentity.rootEntry,
            creatorID: MultiplayerDemoIdentity.userA,
            recipientID: MultiplayerDemoIdentity.userB,
            mutationID: createMutation,
            now: Self.now
        )

        #expect(link.expiresAt.timeIntervalSince(Self.now) == 7 * 24 * 60 * 60)
        #expect(link.opaqueToken.count == 43)
        #expect(!link.url.absoluteString.contains(MultiplayerDemoIdentity.rootEntry.uuidString))
        #expect(!link.url.absoluteString.contains(MultiplayerDemoIdentity.userA.uuidString))
        #expect(await client.applicationCount(for: createMutation) == 1)

        let route = try MultiplayerDeepLinkRoute.parse(link.url)
        #expect(try await client.resolveDeepLink(route, userID: MultiplayerDemoIdentity.userB)
            == .pendingInvite(opaqueToken: link.opaqueToken))

        let first = try await client.acceptInvite(
            opaqueToken: link.opaqueToken,
            userID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(1)
        )
        #expect(first.applied)
        #expect(first.membership.state == .active)

        let duplicate = try await client.acceptInvite(
            opaqueToken: link.opaqueToken,
            userID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(2)
        )
        #expect(!duplicate.applied)

        let snapshot = try await client.snapshot(for: MultiplayerDemoIdentity.userB)
        #expect(snapshot.feedEntries.map(\.id) == [MultiplayerDemoIdentity.rootEntry])
        #expect(!snapshot.accessibleEntries.contains { $0.id == MultiplayerDemoIdentity.privateEntry })
        let thread = try await client.thread(
            rootEntryID: MultiplayerDemoIdentity.rootEntry,
            viewerID: MultiplayerDemoIdentity.userB
        )
        #expect(thread.root.id == MultiplayerDemoIdentity.rootEntry)
        #expect(thread.replies.map(\.id) == [MultiplayerDemoIdentity.existingReply])

        await expectError(.inviteRecipientMismatch) {
            _ = try await client.acceptInvite(
                opaqueToken: link.opaqueToken,
                userID: MultiplayerDemoIdentity.userC,
                mutationID: UUID(),
                now: Self.now.addingTimeInterval(3)
            )
        }
        await expectError(.invalidRequest) {
            _ = try await client.createInvite(
                rootEntryID: MultiplayerDemoIdentity.rootEntry,
                creatorID: MultiplayerDemoIdentity.userA,
                recipientID: MultiplayerDemoIdentity.userC,
                mutationID: UUID(),
                now: Self.now.addingTimeInterval(4)
            )
        }
    }

    @Test("Invite expiry, revocation and mutation reuse fail closed")
    func inviteExpiryRevocationAndMutationDedupe() async throws {
        let expiredClient = DemoMultiplayerClient()
        let expired = try await makeInvite(expiredClient)
        await expectError(.inviteExpired) {
            _ = try await expiredClient.acceptInvite(
                opaqueToken: expired.opaqueToken,
                userID: MultiplayerDemoIdentity.userB,
                mutationID: UUID(),
                now: expired.expiresAt
            )
        }

        let revokedClient = DemoMultiplayerClient()
        let revoked = try await makeInvite(revokedClient)
        _ = try await revokedClient.revokeInvite(
            inviteID: revoked.id,
            actorID: MultiplayerDemoIdentity.userA,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(1)
        )
        await expectError(.inviteRevoked) {
            _ = try await revokedClient.acceptInvite(
                opaqueToken: revoked.opaqueToken,
                userID: MultiplayerDemoIdentity.userB,
                mutationID: UUID(),
                now: Self.now.addingTimeInterval(2)
            )
        }

        let dedupeClient = DemoMultiplayerClient()
        let mutationID = UUID()
        let original = try await dedupeClient.createInvite(
            rootEntryID: MultiplayerDemoIdentity.rootEntry,
            creatorID: MultiplayerDemoIdentity.userA,
            recipientID: MultiplayerDemoIdentity.userB,
            mutationID: mutationID,
            now: Self.now
        )
        let replay = try await dedupeClient.createInvite(
            rootEntryID: MultiplayerDemoIdentity.rootEntry,
            creatorID: MultiplayerDemoIdentity.userA,
            recipientID: MultiplayerDemoIdentity.userB,
            mutationID: mutationID,
            now: Self.now.addingTimeInterval(999)
        )
        // `now` is intentionally not part of a mutation's semantic identity.
        #expect(replay.id == original.id)
        #expect(await dedupeClient.applicationCount(for: mutationID) == 1)
        await expectError(.duplicateMutationMismatch) {
            _ = try await dedupeClient.createInvite(
                rootEntryID: MultiplayerDemoIdentity.rootEntry,
                creatorID: MultiplayerDemoIdentity.userA,
                recipientID: MultiplayerDemoIdentity.userC,
                mutationID: mutationID,
                now: Self.now
            )
        }
    }

    @Test("Authors alone edit or tombstone and stale revisions never overwrite")
    func authorshipRevisionAndTombstones() async throws {
        let client = DemoMultiplayerClient()
        _ = try await shareAndAccept(client)
        let replyMutation = UUID()
        let reply = try await client.addReply(MultiplayerReplyRequest(
            mutationID: replyMutation,
            entryID: UUID(),
            authorID: MultiplayerDemoIdentity.userB,
            parentID: MultiplayerDemoIdentity.rootEntry,
            rootID: MultiplayerDemoIdentity.rootEntry,
            shareContextID: MultiplayerDemoIdentity.shareContext,
            depth: 1,
            content: "I can bring cups",
            createdAt: Self.now.addingTimeInterval(20)
        ))
        #expect(await client.applicationCount(for: replyMutation) == 1)

        await expectError(.authorRequired) {
            _ = try await client.editEntry(
                entryID: MultiplayerDemoIdentity.rootEntry,
                authorID: MultiplayerDemoIdentity.userB,
                content: "not mine",
                expectedRevision: 1,
                mutationID: UUID(),
                now: Self.now
            )
        }
        await expectError(.authorRequired) {
            _ = try await client.deleteEntry(
                entryID: reply.id,
                authorID: MultiplayerDemoIdentity.userA,
                expectedRevision: 1,
                mutationID: UUID(),
                now: Self.now
            )
        }

        let edited = try await client.editEntry(
            entryID: reply.id,
            authorID: MultiplayerDemoIdentity.userB,
            content: "I can bring cups and plates",
            expectedRevision: 1,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(21)
        )
        #expect(edited.revision == 2)
        await expectError(.staleRevision(current: 2)) {
            _ = try await client.editEntry(
                entryID: reply.id,
                authorID: MultiplayerDemoIdentity.userB,
                content: "stale overwrite",
                expectedRevision: 1,
                mutationID: UUID(),
                now: Self.now.addingTimeInterval(22)
            )
        }

        let child = try await client.addReply(MultiplayerReplyRequest(
            mutationID: UUID(),
            entryID: UUID(),
            authorID: MultiplayerDemoIdentity.userA,
            parentID: reply.id,
            rootID: MultiplayerDemoIdentity.rootEntry,
            shareContextID: MultiplayerDemoIdentity.shareContext,
            depth: 2,
            content: "Thank you",
            createdAt: Self.now.addingTimeInterval(23)
        ))
        let tombstone = try await client.deleteEntry(
            entryID: reply.id,
            authorID: MultiplayerDemoIdentity.userB,
            expectedRevision: edited.revision,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(24)
        )
        #expect(tombstone.isTombstone)
        #expect(tombstone.content.isEmpty)
        #expect(tombstone.attachments == nil)
        let thread = try await client.thread(rootEntryID: MultiplayerDemoIdentity.rootEntry, viewerID: MultiplayerDemoIdentity.userA)
        #expect(thread.replies.contains { $0.id == tombstone.id && $0.isTombstone })
        #expect(thread.replies.contains { $0.id == child.id && !$0.isTombstone })
    }

    @Test("Hide is feed-only while leave removes access and preserves shared history")
    func hideVersusLeave() async throws {
        let client = DemoMultiplayerClient()
        _ = try await shareAndAccept(client)
        let reply = try await client.addReply(MultiplayerReplyRequest(
            mutationID: UUID(), entryID: UUID(), authorID: MultiplayerDemoIdentity.userB,
            parentID: MultiplayerDemoIdentity.rootEntry, rootID: MultiplayerDemoIdentity.rootEntry,
            shareContextID: MultiplayerDemoIdentity.shareContext, depth: 1,
            content: "A durable reply", createdAt: Self.now.addingTimeInterval(30)
        ))

        let hidden = try await client.setHidden(
            shareContextID: MultiplayerDemoIdentity.shareContext,
            userID: MultiplayerDemoIdentity.userB,
            hidden: true,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(31)
        )
        #expect(hidden.isHidden)
        let hiddenSnapshot = try await client.snapshot(for: MultiplayerDemoIdentity.userB)
        #expect(hiddenSnapshot.feedEntries.isEmpty)
        #expect(hiddenSnapshot.accessibleEntries.contains { $0.id == MultiplayerDemoIdentity.rootEntry })
        #expect(try await client.thread(rootEntryID: MultiplayerDemoIdentity.rootEntry, viewerID: MultiplayerDemoIdentity.userB).root.id
            == MultiplayerDemoIdentity.rootEntry)

        _ = try await client.leave(
            shareContextID: MultiplayerDemoIdentity.shareContext,
            userID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(32)
        )
        await expectError(.unauthorized) {
            _ = try await client.thread(rootEntryID: MultiplayerDemoIdentity.rootEntry, viewerID: MultiplayerDemoIdentity.userB)
        }
        let ownerThread = try await client.thread(rootEntryID: MultiplayerDemoIdentity.rootEntry, viewerID: MultiplayerDemoIdentity.userA)
        #expect(ownerThread.replies.contains { $0.id == reply.id })
        #expect((try await client.snapshot(for: MultiplayerDemoIdentity.userB)).accessibleEntries.isEmpty)
    }

    @Test("Private references redact targets and attachment access is server-authorized")
    func referenceAndAttachmentPrivacy() async throws {
        let client = DemoMultiplayerClient()
        _ = try await shareAndAccept(client)

        let locked = try await client.reference(id: MultiplayerDemoIdentity.reference, viewerID: MultiplayerDemoIdentity.userB)
        #expect(locked.state == .locked)
        #expect(locked.accessibleTargetEntryID == nil)
        let bSnapshot = try await client.snapshot(for: MultiplayerDemoIdentity.userB)
        let encoded = String(decoding: try JSONEncoder().encode(bSnapshot), as: UTF8.self)
        #expect(!encoded.contains("Private planning notes"))
        #expect(!encoded.contains(MultiplayerDemoIdentity.privateEntry.uuidString))

        let request = try await client.requestAccess(
            referenceID: locked.id,
            requesterID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now
        )
        #expect(request.state == .pending)
        let duplicate = try await client.requestAccess(
            referenceID: locked.id,
            requesterID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(1)
        )
        #expect(duplicate.id == request.id)

        let sharedAccess = try await client.requestAttachmentAccess(
            attachmentID: MultiplayerDemoIdentity.sharedAttachment,
            viewerID: MultiplayerDemoIdentity.userB,
            now: Self.now
        )
        #expect(!sharedAccess.signedURL.absoluteString.contains("private/"))
        #expect(!sharedAccess.signedURL.absoluteString.contains(MultiplayerDemoIdentity.userA.uuidString))
        await expectError(.unauthorized) {
            _ = try await client.requestAttachmentAccess(
                attachmentID: MultiplayerDemoIdentity.privateAttachment,
                viewerID: MultiplayerDemoIdentity.userB,
                now: Self.now
            )
        }
        await expectError(.unauthorized) {
            _ = try await client.requestAttachmentAccess(
                attachmentID: MultiplayerDemoIdentity.sharedAttachment,
                viewerID: MultiplayerDemoIdentity.userC,
                now: Self.now
            )
        }
        let ownerReference = try await client.reference(id: MultiplayerDemoIdentity.reference, viewerID: MultiplayerDemoIdentity.userA)
        #expect(ownerReference.accessibleTargetEntryID == MultiplayerDemoIdentity.privateEntry)
    }

    @Test("Offline reply survives relaunch and a lost acknowledgement applies once")
    func offlineReplyExactlyOnce() async throws {
        let client = DemoMultiplayerClient()
        _ = try await shareAndAccept(client)
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let outbox = MultiplayerReplyOutbox(directory: folder)
        let store = MultiplayerStore(
            client: client,
            currentUserID: MultiplayerDemoIdentity.userB,
            outbox: outbox,
            demoClient: client,
            now: { Self.now.addingTimeInterval(40) }
        )
        await store.start()
        await store.setOnline(false)
        let mutationID = try #require(store.queueReply(
            content: "Offline cups reply",
            parentID: MultiplayerDemoIdentity.rootEntry,
            rootID: MultiplayerDemoIdentity.rootEntry,
            depth: 1
        ))
        #expect(store.pendingReplies.count == 1)
        #expect(MultiplayerReplyOutbox(directory: folder).load(owner: MultiplayerDemoIdentity.userB).first?.content
            == "Offline cups reply")

        await client.simulateLostAcknowledgementForNextReply()
        await store.setOnline(true)
        #expect(store.pendingReplies.isEmpty)
        #expect(MultiplayerReplyOutbox(directory: folder).load(owner: MultiplayerDemoIdentity.userB).isEmpty)
        #expect(await client.applicationCount(for: mutationID) == 1)
        let thread = try await client.thread(rootEntryID: MultiplayerDemoIdentity.rootEntry, viewerID: MultiplayerDemoIdentity.userB)
        #expect(thread.replies.filter { $0.content == "Offline cups reply" }.count == 1)
    }

    @Test("Notifications stay generic, become read, and deep-link only with access")
    func notificationsAndDeepLinks() async throws {
        let client = DemoMultiplayerClient()
        let link = try await makeInvite(client)
        let inviteRoute = try MultiplayerDeepLinkRoute.parse(link.url)
        #expect(try await client.resolveDeepLink(inviteRoute, userID: MultiplayerDemoIdentity.userB)
            == .pendingInvite(opaqueToken: link.opaqueToken))
        _ = try await client.acceptInvite(
            opaqueToken: link.opaqueToken,
            userID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(1)
        )
        let reply = try await client.addReply(MultiplayerReplyRequest(
            mutationID: UUID(), entryID: UUID(), authorID: MultiplayerDemoIdentity.userB,
            parentID: MultiplayerDemoIdentity.rootEntry, rootID: MultiplayerDemoIdentity.rootEntry,
            shareContextID: MultiplayerDemoIdentity.shareContext, depth: 1,
            content: "Notification privacy fixture", createdAt: Self.now.addingTimeInterval(2)
        ))

        let aSnapshot = try await client.snapshot(for: MultiplayerDemoIdentity.userA)
        #expect(aSnapshot.notifications.count >= 2)
        #expect(aSnapshot.activityEvents.contains { $0.kind == .inviteAccepted })
        #expect(aSnapshot.activityEvents.contains { $0.kind == .replyAdded })
        let activityBytes = try JSONEncoder().encode(aSnapshot.activityEvents)
        #expect(!String(decoding: activityBytes, as: UTF8.self).contains(reply.content))

        let unread = try #require(aSnapshot.notifications.first { $0.isUnread })
        let marked = try await client.markNotificationRead(
            notificationID: unread.id,
            userID: MultiplayerDemoIdentity.userA,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(3)
        )
        #expect(!marked.isUnread)

        let entryURL = URL(string: "https://kebab.example/entry/\(reply.id.uuidString)")!
        #expect(try await client.resolveDeepLink(try MultiplayerDeepLinkRoute.parse(entryURL), userID: MultiplayerDemoIdentity.userA)
            == .entry(rootID: MultiplayerDemoIdentity.rootEntry, contextEntryID: reply.id))
        let activityURL = URL(string: "https://kebab.example/activity/\(unread.id.uuidString)")!
        _ = try await client.resolveDeepLink(try MultiplayerDeepLinkRoute.parse(activityURL), userID: MultiplayerDemoIdentity.userA)

        let privateURL = URL(string: "https://kebab.example/entry/\(MultiplayerDemoIdentity.privateEntry.uuidString)")!
        await expectError(.unauthorized) {
            _ = try await client.resolveDeepLink(
                try MultiplayerDeepLinkRoute.parse(privateURL),
                userID: MultiplayerDemoIdentity.userB
            )
        }
        #expect(throws: MultiplayerError.invalidDeepLink) {
            _ = try MultiplayerDeepLinkRoute.parse(URL(string: link.url.absoluteString + "?entry=secret")!)
        }
        #expect(throws: MultiplayerError.invalidDeepLink) {
            _ = try MultiplayerDeepLinkRoute.parse(URL(string: "https://example.invalid/invite/\(link.opaqueToken)")!)
        }
        for invalidToken in [String(repeating: "a", count: 42), String(repeating: "a", count: 44)] {
            #expect(throws: MultiplayerError.invalidDeepLink) {
                _ = try MultiplayerDeepLinkRoute.parse(URL(string: "https://kebab.example/invite/\(invalidToken)")!)
            }
        }
        #expect(throws: MultiplayerError.invalidDeepLink) {
            _ = try MultiplayerDeepLinkRoute.parse(
                URL(string: "https://kebab.example/invite/\(String(repeating: "a", count: 42))%21")!
            )
        }
    }

    @Test("Revocation purges complete accessible state, not just feed rows")
    func revocationPurge() async throws {
        let client = DemoMultiplayerClient()
        _ = try await shareAndAccept(client)
        let folder = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = MultiplayerStore(
            client: client,
            currentUserID: MultiplayerDemoIdentity.userB,
            outbox: MultiplayerReplyOutbox(directory: folder),
            demoClient: client,
            now: { Self.now }
        )
        var callbackIDs: Set<UUID> = []
        store.onPurgeInaccessible = { callbackIDs = $0 }
        await store.start()
        #expect(store.snapshot.accessibleEntries.contains { $0.id == MultiplayerDemoIdentity.rootEntry })

        _ = try await client.revokeMember(
            shareContextID: MultiplayerDemoIdentity.shareContext,
            memberID: MultiplayerDemoIdentity.userB,
            actorID: MultiplayerDemoIdentity.userA,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(50)
        )
        await store.refresh()
        #expect(store.snapshot.accessibleEntries.isEmpty)
        #expect(store.notifications.isEmpty)
        #expect(store.purgedEntryIDs.contains(MultiplayerDemoIdentity.rootEntry))
        #expect(store.purgedEntryIDs.contains(MultiplayerDemoIdentity.existingReply))
        #expect(callbackIDs == store.purgedEntryIDs)
        await expectError(.unauthorized) {
            _ = try await client.thread(rootEntryID: MultiplayerDemoIdentity.rootEntry, viewerID: MultiplayerDemoIdentity.userB)
        }
    }

    // MARK: Helpers

    private func makeInvite(_ client: DemoMultiplayerClient) async throws -> MultiplayerInviteLink {
        try await client.createInvite(
            rootEntryID: MultiplayerDemoIdentity.rootEntry,
            creatorID: MultiplayerDemoIdentity.userA,
            recipientID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now
        )
    }

    private func shareAndAccept(_ client: DemoMultiplayerClient) async throws -> MultiplayerInviteLink {
        let link = try await makeInvite(client)
        _ = try await client.acceptInvite(
            opaqueToken: link.opaqueToken,
            userID: MultiplayerDemoIdentity.userB,
            mutationID: UUID(),
            now: Self.now.addingTimeInterval(1)
        )
        return link
    }

    private func expectError(
        _ expected: MultiplayerError,
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            Issue.record("Expected \(expected), but the operation succeeded")
        } catch let error as MultiplayerError {
            #expect(error == expected)
        } catch {
            Issue.record("Expected \(expected), got \(type(of: error))")
        }
    }

    private func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
