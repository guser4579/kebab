//
//  FeedStoreOrderingTests.swift
//  kebabTests
//
//  FeedStore owns the feed's newest-first array and the live-edge rules
//  that decide whether a new entry joins the rendered list or waits in the
//  arrival buffer. Those rules are what keep the user's reading position
//  stable, and they are stated in product terms (newest, older, live edge)
//  rather than screen coordinates — so they hold identically whichever edge
//  the feed paints the newest entry at. These tests pin them.
//

import Foundation
import Supabase
import Testing
@testable import kebab

@MainActor
struct FeedStoreOrderingTests {

    private static let user = UUID()

    @Test("Show Less uses the maximum visible height with hysteresis at either edge", arguments: [400.0, 1200.0])
    func expandedRowVisibility(height: CGFloat) {
        let viewport = CGRect(x: 0, y: 0, width: 375, height: 500)
        let maximumVisibleHeight = min(height, viewport.height)
        for leavingAtTop in [true, false] {
            var expansion = FeedExpansionState()
            let entry = UUID()
            func update(overlap: CGFloat) {
                let y = leavingAtTop ? overlap - height : viewport.height - overlap
                let row = CGRect(x: 0, y: y, width: 375, height: height)
                expansion.updateVisibility(of: entry, to: .init(row: row, viewport: viewport))
            }

            expansion.expand(entry)
            #expect(expansion.entryToCollapse == entry)
            update(overlap: maximumVisibleHeight * 0.27)
            #expect(expansion.entryToCollapse == entry)
            update(overlap: maximumVisibleHeight * 0.25)
            #expect(expansion.entryToCollapse == nil)
            update(overlap: 0)
            #expect(expansion.entryToCollapse == nil)
            update(overlap: maximumVisibleHeight * 0.27)
            #expect(expansion.entryToCollapse == nil)
            #expect(expansion.expandedIDs == [entry])
            update(overlap: maximumVisibleHeight * 0.31)
            #expect(expansion.entryToCollapse == entry)
        }
    }

    @Test("The pill targets the most recently expanded visible entry")
    func multipleExpandedRows() {
        var expansion = FeedExpansionState()
        let earlier = UUID()
        let later = UUID()
        expansion.expand(earlier)
        expansion.expand(later)
        #expect(expansion.entryToCollapse == later)
        expansion.updateVisibility(of: later, to: .outside)
        #expect(expansion.entryToCollapse == earlier)
        #expect(expansion.expandedIDs == [earlier, later])
        expansion.updateVisibility(of: later, to: .visible)
        expansion.remove(later)
        expansion.updateVisibility(of: later, to: .visible)
        #expect(expansion.entryToCollapse == earlier)
        #expect(expansion.expandedIDs == [earlier])
    }

    /// No request is ever issued by the paths under test: every method here
    /// is local bookkeeping over an already-loaded array.
    private static func makeStore() -> FeedStore {
        FeedStore(
            supabase: SupabaseClient(
                supabaseURL: URL(string: "https://example.supabase.co")!,
                supabaseKey: "key"
            ),
            // A fresh scope id per store keeps each test off every other
            // test's disk cache.
            scope: .sub(UUID())
        )
    }

    private static func entry(minutesAgo: Double = 0) -> Entry {
        Entry(
            id: UUID(),
            user_id: user,
            parent_id: nil,
            root_id: nil,
            depth: 0,
            content: "e",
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

    @Test func newerActivityCannotReorderDuringInteractionOrBeUndoneByAStalePage() {
        let store = makeActivityStore()
        let shared = Self.entry(minutesAgo: 10)
        let personal = Self.entry(minutesAgo: 5)
        let old = FeedPageRow(entry: shared, feedOrderAtRaw: "2026-12-30T12:00:00.121+00:00")
        let recent = FeedPageRow(entry: personal, feedOrderAtRaw: "2026-12-30T12:00:00.122+00:00")
        let bumped = FeedPageRow(entry: shared, feedOrderAtRaw: "2026-12-30T12:00:00.122001+00:00")
        store.mergeActivityPage([recent, old], isHistory: false)

        store.setFeedManipulating(true)
        store.mergeActivityPage([bumped, recent], isHistory: false)
        store.mergeActivityPage([old], isHistory: true)
        #expect(store.entries.map(\.id) == [personal.id, shared.id])

        store.didLeaveLiveEdge()
        store.setFeedManipulating(false)
        #expect(store.entries.map(\.id) == [personal.id, shared.id])
        #expect(store.unseenCount == 0)
        store.didReachLiveEdge()
        store.mergeActivityPage([recent, old], isHistory: false)
        #expect(store.entries.map(\.id) == [shared.id, personal.id])
        #expect(store.unseenCount == 0)
    }

    @Test func onlyConfirmedSharedActivitySetsTheOverlineDate() throws {
        let store = makeActivityStore()
        let root = Self.entry(minutesAgo: 10)
        let recent = Self.entry(minutesAgo: 5)
        let created = FeedPageRow(entry: root, feedOrderAtRaw: "2026-12-30T12:00:00Z")
        let other = FeedPageRow(entry: recent, feedOrderAtRaw: "2026-12-30T12:01:00Z")
        store.mergeActivityPage([other, created], isHistory: false)
        store.mergeActivityPage([created], isHistory: false)
        #expect(store.lastMeaningfulActivity(for: root.id) == nil)
        #expect(store.entries.map(\.id) == [recent.id, root.id])

        let joinedAt = try DatabaseTimestamp.parse("2026-12-30T12:02:00Z")
        let joined = FeedPageRow(entry: root, feedOrderAtRaw: "2026-12-30T12:02:00Z", meaningfulActivityAt: joinedAt)
        store.didLeaveLiveEdge()
        store.mergeActivityPage([joined], isHistory: false)
        #expect(store.lastMeaningfulActivity(for: root.id) == joinedAt)
        #expect(store.unseenCount == 0)
        store.didReachLiveEdge()
        #expect(store.entries.map(\.id) == [root.id, recent.id])

        let resurfaced = FeedPageRow(entry: root, feedOrderAtRaw: "2026-12-30T12:03:00Z", meaningfulActivityAt: joinedAt)
        store.mergeActivityPage([resurfaced], isHistory: false)
        #expect(store.lastMeaningfulActivity(for: root.id) == joinedAt)
    }

    @Test func composerRailPreservesItsDefaultAndGrowsWithTheBodyLine() {
        #expect(Style.Layout.composerControlHeight(bodyLineHeight: 20, defaultLineHeight: 20) == 44)
        #expect(Style.Layout.composerControlHeight(bodyLineHeight: 24, defaultLineHeight: 20) == 48)
        #expect(Style.Layout.composerControlHeight(bodyLineHeight: 34, defaultLineHeight: 20) == 58)
    }

    @Test func equalServerTimestampsUseDescendingCanonicalIDs() {
        let store = makeActivityStore()
        let first = Self.entry()
        let second = Self.entry()
        let order = [first, second].map(\.id).sorted { $0.uuidString > $1.uuidString }
        let time = "2026-12-30T12:00:00+00:00"
        store.mergeActivityPage([first, second, first].map { .init(entry: $0, feedOrderAtRaw: time) }, isHistory: false)
        #expect(store.entries.map(\.id) == order)
    }

    @Test func activityChronologyComparesInstantsAcrossARepeatedLocalHour() {
        let store = makeActivityStore()
        let first = Self.entry()
        let second = Self.entry()
        store.mergeActivityPage([
            .init(entry: first, feedOrderAtRaw: "2026-11-01T01:55:00.000001-04:00"),
            .init(entry: second, feedOrderAtRaw: "2026-11-01T01:05:00.000002-05:00"),
        ], isHistory: false)
        #expect(store.entries.map(\.id) == [second.id, first.id])
    }

    @Test func deletingAStagedMoveRemovesEveryCopyBeforeTheLiveEdgeSettles() {
        let store = makeActivityStore()
        let root = Self.entry()
        let original = FeedPageRow(entry: root, feedOrderAtRaw: "2026-12-30T12:00:00+00:00")
        let moved = FeedPageRow(entry: root, feedOrderAtRaw: "2026-12-30T12:01:00+00:00")
        store.mergeActivityPage([original], isHistory: false)
        store.didLeaveLiveEdge()
        store.mergeActivityPage([moved], isHistory: false)

        #expect(store.removeForDelete(id: root.id) != nil)
        #expect(store.entry(id: root.id) == nil)
        store.didReachLiveEdge()
        #expect(store.entries.isEmpty)
    }

    @Test func onlyNewRootsAboveTheCurrentAnchorCountOnce() {
        let store = makeActivityStore()
        let top = Self.entry(minutesAgo: 4)
        let anchor = Self.entry(minutesAgo: 8)
        let genuine = Self.entry()
        let earlierInvite = Self.entry(minutesAgo: 60)
        let newlyAuthorized = Self.entry()
        let belowAnchor = Self.entry()
        let topRow = page(top, order: "15:04")
        let anchorRow = page(anchor, order: "15:02")
        store.mergeActivityPage([topRow, anchorRow], isHistory: false)
        store.didLeaveLiveEdge(at: genuine.created_at.addingTimeInterval(-1))
        store.setVisibleAnchor(anchor.id)
        store.noteAccessReconciliation(id: newlyAuthorized.id)
        let arrivals = [page(newlyAuthorized, order: "15:10"), page(earlierInvite, order: "15:09"),
                        page(genuine, order: "15:03"), anchorRow, page(belowAnchor, order: "15:01")]
        store.mergeActivityPage(arrivals, isHistory: false)
        store.mergeActivityPage(arrivals, isHistory: false)
        #expect(store.unseenCount == 1)
        #expect(store.entries.map(\.id) == [top.id, anchor.id])

        store.remove(id: genuine.id)
        store.mergeActivityPage([page(genuine, order: "15:03")], isHistory: false)
        #expect(store.unseenCount == 0)
        store.didReachLiveEdge()
        #expect(store.entries.filter { $0.id == genuine.id }.count == 1)
    }

    @Test func membershipAndOutboxDiscardDoNotCreatePhantomCounts() {
        let store = makeActivityStore()
        store.didLeaveLiveEdge()
        store.reconcile(Self.entry())
        #expect(store.unseenCount == 0)
        let held = UUID()
        store.holdOwnEntry(id: held)
        #expect(store.unseenCount == 1)
        store.pruneHeldEntries(keeping: [])
        #expect(store.unseenCount == 0)
    }

    @Test func failedDeleteCannotRestoreARowAfterAccessReconciliationRemovesIt() throws {
        let store = makeActivityStore()
        let entry = Self.entry()
        store.adoptPromoted(entry)
        let snapshot = try #require(store.removeForDelete(id: entry.id))
        store.remove(id: entry.id)
        store.restore(snapshot)
        #expect(store.entry(id: entry.id) == nil)
    }

    private func page(_ entry: Entry, order: String) -> FeedPageRow {
        .init(entry: entry, feedOrderAtRaw: "2026-12-30T\(order):00+00:00")
    }

    private func makeActivityStore() -> FeedStore {
        FeedStore(supabase: SupabaseClient(supabaseURL: URL(string: "https://example.supabase.co")!,
                                         supabaseKey: "key"), scope: .all, multiplayerEnabled: true)
    }

    // MARK: - Live edge

    @Test func promotedEntryAtLiveEdgeLandsAtIndexZero() {
        let store = Self.makeStore()
        let older = Self.entry(minutesAgo: 20)
        let newer = Self.entry(minutesAgo: 5)

        store.adoptPromoted(older)
        store.adoptPromoted(newer)

        // Newest first: the most recently adopted entry heads the array.
        #expect(store.entries.map(\.id) == [newer.id, older.id])
        #expect(store.entries.first?.id == newer.id)
        #expect(store.unseenCount == 0)
    }

    // MARK: - Away from the live edge

    @Test func pendingRowsKeepTheirSlotsWhileReadingHistory() {
        let store = Self.makeStore()
        let history = Self.entry(minutesAgo: 60)
        let first = Self.entry().withCollection(id: store.scope.collectionId, name: nil, parentId: nil, parentName: nil)
        let second = Self.entry().withCollection(id: store.scope.collectionId, name: nil, parentId: nil, parentName: nil)
        store.adoptPromoted(history)
        let order = [second.id, first.id, history.id]
        #expect(store.displayEntries(pending: [second, first]).map(\.id) == order)
        store.didLeaveLiveEdge(displayedPendingIDs: [second.id, first.id])

        // The newer send confirms first while the older one is still pending.
        store.adoptPromoted(second)
        #expect(store.displayEntries(pending: [first]).map(\.id) == order)
        #expect(store.unseenCount == 0)

        let queuedInHistory = Self.entry()
        store.holdOwnEntry(id: queuedInHistory.id)
        store.adoptPromoted(first)
        store.adoptPromoted(queuedInHistory)
        #expect(store.displayEntries(pending: []).map(\.id) == order)
        #expect(store.unseenCount == 1)

        store.didReachLiveEdge()
        #expect(store.entries.map(\.id) == [queuedInHistory.id] + order)
        #expect(store.unseenCount == 0)
    }

    @Test func ownEntryHeldWhileAwayLeavesRenderedEntriesUntouched() {
        let store = Self.makeStore()
        let existing = Self.entry(minutesAgo: 20)
        store.adoptPromoted(existing)

        store.didLeaveLiveEdge()
        let mine = Self.entry()
        store.holdOwnEntry(id: mine.id)

        #expect(store.heldPendingIds.contains(mine.id))
        #expect(store.unseenCount == 1)
        #expect(store.entries.map(\.id) == [existing.id])

        // Promotion of a held entry buffers it — it must not appear in the
        // viewport, and it must not be counted twice.
        store.adoptPromoted(mine)
        #expect(store.entries.map(\.id) == [existing.id])
        #expect(store.unseenCount == 1)
        #expect(!store.heldPendingIds.contains(mine.id))
    }

    @Test func arrivalWhileAwayCountsAsUnseenWithoutRendering() {
        let store = Self.makeStore()
        let existing = Self.entry(minutesAgo: 20)
        store.adoptPromoted(existing)

        store.didLeaveLiveEdge()
        let arrival = Self.entry()
        store.adoptPromoted(arrival)

        #expect(store.entries.map(\.id) == [existing.id])
        #expect(store.unseenCount == 1)
    }

    // MARK: - Returning to the live edge

    @Test func reachingLiveEdgeRevealsBufferedArrivalsNewestFirst() {
        let store = Self.makeStore()
        let existing = Self.entry(minutesAgo: 60)
        store.adoptPromoted(existing)

        store.didLeaveLiveEdge()
        let first = Self.entry(minutesAgo: 20)
        let second = Self.entry(minutesAgo: 5)
        store.adoptPromoted(first)
        store.adoptPromoted(second)
        #expect(store.unseenCount == 2)
        #expect(store.entries.map(\.id) == [existing.id])

        store.didReachLiveEdge()

        // The buffer is prepended in the order it holds — never re-sorted by
        // created_at, which would demote a resurfaced entry whose rank comes
        // from feed_order_at.
        #expect(store.entries.map(\.id) == [second.id, first.id, existing.id])
        #expect(store.unseenCount == 0)
        #expect(store.heldPendingIds.isEmpty)
    }

    @Test func reachingLiveEdgeWithNothingBufferedLeavesOrderAlone() {
        let store = Self.makeStore()
        let older = Self.entry(minutesAgo: 20)
        let newer = Self.entry(minutesAgo: 5)
        store.adoptPromoted(older)
        store.adoptPromoted(newer)

        store.didReachLiveEdge()

        #expect(store.entries.map(\.id) == [newer.id, older.id])
        #expect(store.unseenCount == 0)
    }

    // MARK: - Targeted removal

    @Test func failedDeleteRestoresTheEntryToItsOriginalIndex() {
        let store = Self.makeStore()
        let oldest = Self.entry(minutesAgo: 60)
        let middle = Self.entry(minutesAgo: 20)
        let newest = Self.entry(minutesAgo: 5)
        store.adoptPromoted(oldest)
        store.adoptPromoted(middle)
        store.adoptPromoted(newest)

        let snapshot = store.removeForDelete(id: middle.id)
        #expect(snapshot != nil)
        #expect(store.entries.map(\.id) == [newest.id, oldest.id])

        store.restore(snapshot!)
        #expect(store.entries.map(\.id) == [newest.id, middle.id, oldest.id])
    }
}
