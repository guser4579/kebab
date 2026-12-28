import Combine
import Foundation

/// Session-bound multiplayer state for both the live and explicitly selected
/// demo adapters. The store never selects or falls back between adapters.
@MainActor
final class MultiplayerStore: ObservableObject {
    @Published private(set) var currentUserID: UUID
    @Published private(set) var snapshot: MultiplayerSnapshot
    @Published private(set) var activeThread: MultiplayerThreadSnapshot?
    @Published private(set) var pendingReplies: [MultiplayerPendingReply]
    @Published private(set) var isOnline = true
    @Published private(set) var isWorking = false
    @Published private(set) var lastError: String?
    @Published private(set) var deepLinkDestination: MultiplayerDeepLinkDestination?
    @Published private(set) var purgedEntryIDs: Set<UUID> = []

    var feedEntries: [Entry] { snapshot.feedEntries }
    var notifications: [MultiplayerNotification] { snapshot.notifications }
    var unreadCount: Int { notifications.lazy.filter(\.isUnread).count }
    let demoUsers = [
        MultiplayerDemoIdentity.userA,
        MultiplayerDemoIdentity.userB,
        MultiplayerDemoIdentity.userC
    ]

    /// Integration hook for the existing feed, search and media caches.
    /// The callback receives only ids which disappeared from the complete
    /// accessible set, not roots merely hidden from one user's feed.
    var onPurgeInaccessible: ((Set<UUID>) -> Void)?

    private let client: any MultiplayerClient
    private let outbox: MultiplayerReplyOutbox
    private let demoClient: DemoMultiplayerClient?
    private let now: @Sendable () -> Date
    private var isDrainingReplies = false

    init(
        client: any MultiplayerClient,
        currentUserID: UUID,
        outbox: MultiplayerReplyOutbox = MultiplayerReplyOutbox(),
        demoClient: DemoMultiplayerClient? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.client = client
        self.currentUserID = currentUserID
        self.outbox = outbox
        self.demoClient = demoClient
        self.now = now
        snapshot = .empty(userID: currentUserID)
        pendingReplies = outbox.load(owner: currentUserID)
    }

    func start() async {
        await refresh()
        await drainReplies()
    }

    func refresh() async {
        guard isOnline else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let fresh = try await client.snapshot(for: currentUserID)
            guard fresh.userID == currentUserID else { throw MultiplayerError.unauthorized }
            adopt(fresh)
            lastError = nil
        } catch {
            setFailure(error, fallback: "Couldn’t refresh shared entries.")
        }
    }

    func switchDemoUser(to userID: UUID) async {
        guard demoClient != nil, demoUsers.contains(userID) else {
            setFailure(MultiplayerError.featureDisabled, fallback: "Demo controls aren’t available.")
            return
        }
        currentUserID = userID
        snapshot = .empty(userID: userID)
        activeThread = nil
        deepLinkDestination = nil
        purgedEntryIDs = []
        pendingReplies = outbox.load(owner: userID)
        lastError = nil
        await refresh()
        await drainReplies()
    }

    func setOnline(_ online: Bool) async {
        guard isOnline != online else {
            if online { await drainReplies() }
            return
        }
        isOnline = online
        lastError = online ? nil : MultiplayerError.offline.localizedDescription
        if online {
            await drainReplies()
            await refresh()
        }
    }

    func resetDemo() async {
        guard let demoClient else {
            setFailure(MultiplayerError.featureDisabled, fallback: "Demo controls aren’t available.")
            return
        }
        await demoClient.reset()
        for user in demoUsers { outbox.purge(owner: user) }
        currentUserID = MultiplayerDemoIdentity.userA
        snapshot = .empty(userID: currentUserID)
        activeThread = nil
        pendingReplies = []
        deepLinkDestination = nil
        purgedEntryIDs = []
        lastError = nil
        isOnline = true
        await refresh()
    }

    @discardableResult
    func share(rootEntryID: UUID, recipientID: UUID) async -> MultiplayerInviteLink? {
        guard requireOnline() else { return nil }
        isWorking = true
        defer { isWorking = false }
        do {
            let link = try await client.createInvite(
                rootEntryID: rootEntryID,
                creatorID: currentUserID,
                recipientID: recipientID,
                mutationID: UUID(),
                now: now()
            )
            adopt(try await client.snapshot(for: currentUserID))
            lastError = nil
            return link
        } catch {
            setFailure(error, fallback: "Couldn’t create the invitation.")
            return nil
        }
    }

    @discardableResult
    func acceptInvite(token: String) async -> Bool {
        guard requireOnline() else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await client.acceptInvite(
                opaqueToken: token,
                userID: currentUserID,
                mutationID: UUID(),
                now: now()
            )
            adopt(try await client.snapshot(for: currentUserID))
            lastError = nil
            return true
        } catch {
            setFailure(error, fallback: "Couldn’t accept the invitation.")
            return false
        }
    }

    func loadThread(rootEntryID: UUID) async {
        guard requireOnline() else { return }
        do {
            activeThread = try await client.thread(rootEntryID: rootEntryID, viewerID: currentUserID)
            lastError = nil
        } catch {
            activeThread = nil
            setFailure(error, fallback: "Couldn’t open that thread.")
        }
    }

    /// Commits locally before any network work. A false return means only the
    /// durable file write failed; the caller should keep the composer text.
    @discardableResult
    func queueReply(content: String, parentID: UUID, rootID: UUID, depth: Int) -> UUID? {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let root = snapshot.accessibleEntries.first(where: { $0.id == rootID }),
              let contextID = root.share_context_id else {
            setFailure(MultiplayerError.invalidRequest, fallback: "Couldn’t save that reply.")
            return nil
        }
        let pending = MultiplayerPendingReply(
            mutationID: UUID(),
            entryID: UUID(),
            authorID: currentUserID,
            parentID: parentID,
            rootID: rootID,
            shareContextID: contextID,
            depth: depth,
            content: content,
            createdAt: now(),
            attempts: 0
        )
        do {
            try outbox.save(pending)
            pendingReplies.append(pending)
            lastError = nil
            if isOnline { Task { await drainReplies() } }
            return pending.mutationID
        } catch {
            setFailure(error, fallback: "Couldn’t save that reply on this device.")
            return nil
        }
    }

    func hide(shareContextID: UUID, hidden: Bool) async {
        guard requireOnline() else { return }
        do {
            _ = try await client.setHidden(
                shareContextID: shareContextID,
                userID: currentUserID,
                hidden: hidden,
                mutationID: UUID(),
                now: now()
            )
            adopt(try await client.snapshot(for: currentUserID))
            lastError = nil
        } catch {
            setFailure(error, fallback: "Couldn’t update your feed.")
        }
    }

    func leave(shareContextID: UUID) async {
        guard requireOnline() else { return }
        do {
            _ = try await client.leave(
                shareContextID: shareContextID,
                userID: currentUserID,
                mutationID: UUID(),
                now: now()
            )
            adopt(try await client.snapshot(for: currentUserID))
            lastError = nil
        } catch {
            setFailure(error, fallback: "Couldn’t leave that shared entry.")
        }
    }

    func revokeMember(shareContextID: UUID, memberID: UUID) async {
        guard requireOnline() else { return }
        do {
            _ = try await client.revokeMember(
                shareContextID: shareContextID,
                memberID: memberID,
                actorID: currentUserID,
                mutationID: UUID(),
                now: now()
            )
            adopt(try await client.snapshot(for: currentUserID))
            lastError = nil
        } catch {
            setFailure(error, fallback: "Couldn’t revoke access.")
        }
    }

    func edit(entryID: UUID, content: String, expectedRevision: Int) async {
        guard requireOnline() else { return }
        do {
            _ = try await client.editEntry(
                entryID: entryID,
                authorID: currentUserID,
                content: content,
                expectedRevision: expectedRevision,
                mutationID: UUID(),
                now: now()
            )
            await refreshAndReloadActiveThread()
        } catch {
            setFailure(error, fallback: "Couldn’t save that edit.")
        }
    }

    func delete(entryID: UUID, expectedRevision: Int) async {
        guard requireOnline() else { return }
        do {
            _ = try await client.deleteEntry(
                entryID: entryID,
                authorID: currentUserID,
                expectedRevision: expectedRevision,
                mutationID: UUID(),
                now: now()
            )
            await refreshAndReloadActiveThread()
        } catch {
            setFailure(error, fallback: "Couldn’t delete that entry.")
        }
    }

    @discardableResult
    func requestAccess(referenceID: UUID) async -> MultiplayerAccessRequest? {
        guard requireOnline() else { return nil }
        do {
            let request = try await client.requestAccess(
                referenceID: referenceID,
                requesterID: currentUserID,
                mutationID: UUID(),
                now: now()
            )
            lastError = nil
            return request
        } catch {
            setFailure(error, fallback: "Couldn’t request access.")
            return nil
        }
    }

    func attachmentAccess(attachmentID: UUID) async -> MultiplayerAttachmentAccess? {
        guard requireOnline() else { return nil }
        do {
            let access = try await client.requestAttachmentAccess(
                attachmentID: attachmentID,
                viewerID: currentUserID,
                now: now()
            )
            lastError = nil
            return access
        } catch {
            setFailure(error, fallback: "That attachment isn’t available.")
            return nil
        }
    }

    func markRead(notificationID: UUID) async {
        guard requireOnline() else { return }
        do {
            _ = try await client.markNotificationRead(
                notificationID: notificationID,
                userID: currentUserID,
                mutationID: UUID(),
                now: now()
            )
            adopt(try await client.snapshot(for: currentUserID))
            lastError = nil
        } catch {
            setFailure(error, fallback: "Couldn’t update that notification.")
        }
    }

    func handle(url: URL) async {
        guard requireOnline() else { return }
        do {
            let route = try MultiplayerDeepLinkRoute.parse(url)
            deepLinkDestination = try await client.resolveDeepLink(route, userID: currentUserID)
            lastError = nil
        } catch {
            deepLinkDestination = nil
            setFailure(error, fallback: "That link isn’t available.")
        }
    }

    // MARK: Outbox drain

    private func drainReplies() async {
        guard isOnline, !isDrainingReplies else { return }
        isDrainingReplies = true
        defer { isDrainingReplies = false }

        var didConfirm = false
        for original in pendingReplies where original.authorID == currentUserID {
            guard isOnline else { break }
            var pending = original
            var confirmed = false
            // One immediate retry handles the classic lost-ack case. Both
            // calls carry the same mutation and entry ids, so the server
            // applies the content once and replays the stored receipt.
            for _ in 0..<2 where !confirmed {
                pending.attempts += 1
                do {
                    try outbox.save(pending)
                    replacePending(pending)
                    _ = try await client.addReply(pending.request)
                    outbox.remove(pending)
                    pendingReplies.removeAll { $0.mutationID == pending.mutationID }
                    confirmed = true
                    didConfirm = true
                    lastError = nil
                } catch where Self.isTransportFailure(error) {
                    if pending.attempts % 2 == 0 {
                        setFailure(error, fallback: "Reply saved on this device. It will retry when you reconnect.")
                    }
                } catch {
                    setFailure(error, fallback: "Reply saved on this device. Try again after checking access.")
                    break
                }
            }
        }
        if didConfirm {
            await refreshAndReloadActiveThread()
        }
    }

    private func replacePending(_ pending: MultiplayerPendingReply) {
        if let index = pendingReplies.firstIndex(where: { $0.mutationID == pending.mutationID }) {
            pendingReplies[index] = pending
        }
    }

    private static func isTransportFailure(_ error: Error) -> Bool {
        if error is URLError { return true }
        return (error as? MultiplayerError) == .offline
    }

    private func refreshAndReloadActiveThread() async {
        let activeRootID = activeThread?.root.id
        await refresh()
        if let activeRootID, snapshot.accessibleEntries.contains(where: { $0.id == activeRootID }) {
            await loadThread(rootEntryID: activeRootID)
        }
    }

    private func adopt(_ fresh: MultiplayerSnapshot) {
        let previousIDs = Set(snapshot.accessibleEntries.map(\.id))
        let newIDs = Set(fresh.accessibleEntries.map(\.id))
        let removed = previousIDs.subtracting(newIDs)
        purgedEntryIDs = removed
        snapshot = fresh
        if !removed.isEmpty {
            onPurgeInaccessible?(removed)
            if let activeThread, removed.contains(activeThread.root.id) {
                self.activeThread = nil
            }
        }
    }

    @discardableResult
    private func requireOnline() -> Bool {
        guard isOnline else {
            lastError = MultiplayerError.offline.localizedDescription
            return false
        }
        return true
    }

    private func setFailure(_ error: Error, fallback: String) {
        // Only errors defined as safe product copy are surfaced. Backend
        // details can contain row data and must never reach UI or logs.
        if let multiplayer = error as? MultiplayerError {
            lastError = multiplayer.localizedDescription
        } else {
            lastError = fallback
        }
    }
}
