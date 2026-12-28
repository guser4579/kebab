//
//  ThreadDataTests.swift
//  kebabTests
//
//  Ancestry reconstruction for the thread-anchored comment screen.
//  ThreadData derives everything from parent_id truth over the flat
//  thread fetch; these tests pin the walk's ordering, its bounds at
//  pathological depth, and its behavior on malformed local data.
//

import Foundation
import Supabase
import Testing
@testable import kebab

@MainActor
struct ThreadDataTests {

    private static let user = UUID()

    @Test func descendantsHandleDeepChainsAndMalformedCycles() {
        let chain = Self.chain(depth: 5000)
        #expect(ThreadData(entries: chain.entries).subtreeCount(for: chain.rootId) == 5000)
        let a = UUID(), b = UUID()
        let cycle = [Self.comment(id: a, parentId: b, rootId: chain.rootId),
                     Self.comment(id: b, parentId: a, rootId: chain.rootId)]
        #expect(ThreadData(entries: cycle).subtreeCount(for: a) == 1)
    }

    @Test func overlappingThreadWritesDeferOnlyTheirOwnRefresh() async throws {
        let client = SupabaseClient(supabaseURL: URL(string: "http://127.0.0.1")!, supabaseKey: "test")
        let model = FeedViewModel(supabase: client)
        let root = UUID(), other = UUID()
        let first = AsyncStream<Void>.makeStream()
        let second = AsyncStream<Void>.makeStream()
        var completed = 0

        for gate in [first.stream, second.stream] {
            model.persistThreadChange(rootId: root) {
                for await _ in gate { }
                completed += 1
            }
        }
        defer {
            first.continuation.finish()
            second.continuation.finish()
        }
        #expect(model.readableThreadRevision(rootId: root) == nil)
        #expect(model.readableThreadRevision(rootId: other) == 0)

        first.continuation.finish()
        let deadline = ContinuousClock.now + .seconds(3)
        while completed == 0 && ContinuousClock.now < deadline { await Task.yield() }
        try #require(completed == 1)
        #expect(model.readableThreadRevision(rootId: root) == nil)
        second.continuation.finish()
        while model.readableThreadRevision(rootId: root) == nil && ContinuousClock.now < deadline {
            await Task.yield()
        }
        #expect(model.readableThreadRevision(rootId: root) == 2)
    }

    /// A comment row as fetchComments returns it. `depth` is deliberately
    /// settable to nonsense in some tests — ancestry must never consult it.
    private static func comment(
        id: UUID,
        parentId: UUID?,
        rootId: UUID?,
        depth: Int = 0,
        minutesAgo: Double = 0
    ) -> Entry {
        Entry(
            id: id,
            user_id: user,
            parent_id: parentId,
            root_id: rootId,
            depth: depth,
            content: "c",
            created_at: Date(timeIntervalSince1970: 1_000_000 - minutesAgo * 60),
            pinned_at: nil,
            isContentHidden: false,
            comment_count: nil,
            resurface_count: 0,
            fire_count: 0,
            attachments: nil,
            collection_id: nil,
            collection_name: nil,
            collection_parent_id: nil,
            collection_parent_name: nil
        )
    }

    /// root → c1 → c2 → … → cN as a strict chain; returns (rootId, chain).
    private static func chain(depth: Int) -> (rootId: UUID, entries: [Entry]) {
        let rootId = UUID()
        var entries: [Entry] = []
        var parentId = rootId
        for level in 1...depth {
            let id = UUID()
            entries.append(comment(
                id: id, parentId: parentId, rootId: rootId,
                depth: level, minutesAgo: Double(depth - level)
            ))
            parentId = id
        }
        return (rootId, entries)
    }

    @Test func pendingRepliesRecoverByOwnerAndRetireIndividually() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (root, chain) = Self.chain(depth: 2)
        let otherReply = chain[1].withContent("  more notes\nfor later  ")
        let store = OutboxStore(directory: folder)
        try store.saveReply(chain[0])
        try store.saveReply(otherReply)

        let reopened = OutboxStore(directory: folder)
        #expect(reopened.loadReplies(owner: Self.user) == [chain[0], otherReply])
        #expect(reopened.loadReplies(owner: UUID()).isEmpty)
        #expect(reopened.loadAll().isEmpty)
        try reopened.removeConfirmedReply(chain[0])
        let saved = store.loadReplies(owner: Self.user)
        #expect(saved == [otherReply])
        let remaining = try #require(saved.first)
        #expect(remaining.root_id == root && remaining.parent_id == chain[0].id)
    }

    @Test func replyWriteFailureLeavesExistingReplyRecoverable() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let replies = Self.chain(depth: 2).entries
        let store = OutboxStore(directory: folder)
        try store.saveReply(replies[0])
        let failingStore = OutboxStore(directory: folder) { _, _ in throw CocoaError(.fileWriteOutOfSpace) }
        #expect(throws: CocoaError.self) { try failingStore.saveReply(replies[1]) }
        #expect(store.loadReplies(owner: Self.user) == [replies[0]])
    }

    // MARK: - Ancestry

    @Test("Root and successive focuses show only their direct children")
    func focusedLevels() {
        let (rootID, rows) = Self.chain(depth: 5)
        let root = Self.comment(id: rootID, parentId: nil, rootId: nil)
        let sibling = Self.comment(id: UUID(), parentId: rootID, rootId: rootID)
        let nestedSibling = Self.comment(id: UUID(), parentId: rows[0].id, rootId: rootID)
        let data = ThreadData(entries: rows + [sibling, nestedSibling])

        let rootView = FocusedThread(rootID: rootID, root: root, focus: root, data: data, pending: [])
        #expect(rootView.historyNodes == [rootID])
        #expect(rootView.replies == [rows[0], sibling])

        let parent = FocusedThread(rootID: rootID, root: root, focus: rows[0], data: data, pending: [])
        #expect(parent.historyNodes == [rootID, rows[0].id])
        #expect(parent.replies == [rows[1], nestedSibling])

        let child = FocusedThread(rootID: rootID, root: root, focus: rows[1], data: data, pending: [])
        #expect(child.historyNodes == [rootID, rows[0].id, rows[1].id])
        #expect(child.replies == [rows[2]])

        let deepest = FocusedThread(rootID: rootID, root: root, focus: rows[4], data: data, pending: [])
        #expect(deepest.historyNodes == [rootID] + rows.map(\.id))
        #expect(deepest.replies.isEmpty)
    }

    @Test("A route with a missing parent never draws across the gap in history")
    func focusWithPartialCache() {
        let (rootID, rows) = Self.chain(depth: 4)
        let root = Self.comment(id: rootID, parentId: nil, rootId: nil)
        let partial = ThreadData(entries: [rows[0], rows[2]])
        let focus = FocusedThread(rootID: rootID, root: root, focus: rows[3], data: partial, pending: [])
        #expect(focus.ancestors == [rows[2]])
        #expect(focus.historyNodes == [rows[2].id, rows[3].id])
    }

    @Test("Realtime and outbox confirmation merge once into the applicable reply list")
    func incomingReply() {
        let (rootID, rows) = Self.chain(depth: 3)
        let incoming = Self.comment(id: UUID(), parentId: rows[0].id, rootId: rootID)
            .withContent("New reply", revision: 2)
        let stale = incoming.withContent("Older response", revision: 1)
        let received = FocusedThread.mergingReply(incoming, into: rows, rootID: rootID)
        #expect(received == rows + [incoming])
        #expect(FocusedThread.mergingReply(stale, into: received, rootID: rootID) == received)
        #expect(FocusedThread.mergingReply(incoming, into: received, rootID: rootID) == received)
        #expect(FocusedThread.mergingReply(incoming, into: [], rootID: UUID()).isEmpty)

        let data = ThreadData(entries: received)
        let parent = FocusedThread(rootID: rootID, root: nil, focus: rows[0], data: data, pending: [incoming])
        let child = FocusedThread(rootID: rootID, root: nil, focus: rows[1], data: data, pending: [incoming])
        #expect(parent.replies == [rows[1], incoming])
        #expect(parent.pendingIDs == [incoming.id])
        #expect(child.replies == [rows[2]])
        #expect(child.pendingIDs.isEmpty)
    }

    @Test func directChildOfRootHasNoAncestors() {
        let (_, entries) = Self.chain(depth: 1)
        let data = ThreadData(entries: entries)
        #expect(data.ancestors(of: entries[0].id).isEmpty)
    }

    @Test func severalLevelsComeBackRootWardFirst() {
        let (_, entries) = Self.chain(depth: 4)
        let data = ThreadData(entries: entries)
        let ancestors = data.ancestors(of: entries[3].id)
        #expect(ancestors.map(\.id) == [entries[0].id, entries[1].id, entries[2].id])
    }

    @Test func depthTwentyFiveIsCompleteAndOrdered() {
        let (_, entries) = Self.chain(depth: 25)
        let data = ThreadData(entries: entries)
        let ancestors = data.ancestors(of: entries[24].id)
        #expect(ancestors.count == 24)
        #expect(ancestors.map(\.id) == entries.dropLast().map(\.id))
    }

    @Test func missingIntermediateParentTruncatesToTheValidPortion() {
        let (_, entries) = Self.chain(depth: 5)
        // Drop c2 (index 1): the walk from c5 reaches c4, c3, then stops at
        // the gap — the portion nearest the anchor still renders.
        let withGap = entries.filter { $0.id != entries[1].id }
        let data = ThreadData(entries: withGap)
        let ancestors = data.ancestors(of: entries[4].id)
        #expect(ancestors.map(\.id) == [entries[2].id, entries[3].id])
    }

    @Test func cyclicCorruptionTerminatesInsteadOfLooping() {
        let rootId = UUID()
        let idA = UUID()
        let idB = UUID()
        // a and b claim each other as parent — impossible server-side
        // (ON DELETE CASCADE + FK), but local state must never hang on it.
        let a = Self.comment(id: idA, parentId: idB, rootId: rootId)
        let b = Self.comment(id: idB, parentId: idA, rootId: rootId)
        let data = ThreadData(entries: [a, b])
        let ancestors = data.ancestors(of: idA)
        #expect(ancestors.map(\.id) == [idB])
    }

    @Test func ancestryIgnoresThePersistedDepthField() {
        let (_, entries) = Self.chain(depth: 3)
        // Lie about depth on every row; parent_id remains truthful.
        let lying = entries.map { entry in
            Self.comment(
                id: entry.id,
                parentId: entry.parent_id!,
                rootId: entry.root_id!,
                depth: 999
            )
        }
        let data = ThreadData(entries: lying)
        let ancestors = data.ancestors(of: entries[2].id)
        #expect(ancestors.map(\.id) == [entries[0].id, entries[1].id])
    }

    @Test func unknownAnchorIdYieldsNothing() {
        let (_, entries) = Self.chain(depth: 3)
        let data = ThreadData(entries: entries)
        #expect(data.ancestors(of: UUID()).isEmpty)
        #expect(data.entry(id: UUID()) == nil)
    }

    // MARK: - Mutation: ancestor removal (the cascade filter)

    @Test func removingAnAncestorSubtreeLeavesNoGhostAnchor() {
        let (_, entries) = Self.chain(depth: 5)
        // Simulate deleting c2: the client filters c2's whole subtree
        // (c2…c5) exactly as deleteCommentOptimistically does.
        var doomed: Set<UUID> = [entries[1].id]
        var changed = true
        while changed {
            changed = false
            for entry in entries {
                if let parent = entry.parent_id,
                   doomed.contains(parent), !doomed.contains(entry.id) {
                    doomed.insert(entry.id)
                    changed = true
                }
            }
        }
        let data = ThreadData(entries: entries.filter { !doomed.contains($0.id) })
        // The old anchor (c5) is gone from thread truth, and the survivor
        // (c1) has a clean, empty ancestry.
        #expect(data.entry(id: entries[4].id) == nil)
        #expect(data.ancestors(of: entries[4].id).isEmpty)
        #expect(data.entry(id: entries[0].id) != nil)
        #expect(data.ancestors(of: entries[0].id).isEmpty)
        #expect(data.totalCount == 1)
    }

    // MARK: - Ordering invariants the spine relies on

    @Test func directChildrenSortOldestFirstRegardlessOfFetchOrder() {
        let rootId = UUID()
        let parent = Self.comment(id: UUID(), parentId: rootId, rootId: rootId, minutesAgo: 30)
        let older = Self.comment(id: UUID(), parentId: parent.id, rootId: rootId, minutesAgo: 20)
        let newer = Self.comment(id: UUID(), parentId: parent.id, rootId: rootId, minutesAgo: 5)
        // Fetch order is newest-first; presentation must be oldest-first.
        let data = ThreadData(entries: [newer, older, parent])
        #expect(data.directChildren(of: parent.id).map(\.id) == [older.id, newer.id])
        #expect(data.subtreeCount(for: parent.id) == 2)
    }
}
