import Foundation
import Testing
@testable import kebab

@Suite @MainActor
struct ActivityCenterLoadTests {
    private final class PageTransport {
        private var replies: [CheckedContinuation<[MultiplayerActivity], any Error>] = []
        private(set) var cursors: [UUID?] = []

        func load(_ cursor: UUID?) async throws -> [MultiplayerActivity] {
            cursors.append(cursor)
            return try await withCheckedThrowingContinuation { replies.append($0) }
        }

        func waitForRequests(_ count: Int) async {
            for _ in 0..<200 {
                if cursors.count >= count { return }
                try? await Task.sleep(for: .milliseconds(5))
            }
            Issue.record("Expected \(count) activity requests. Received \(cursors.count).")
        }

        func respond(_ result: Result<[MultiplayerActivity], any Error>) {
            guard !replies.isEmpty else {
                Issue.record("No pending activity request.")
                return
            }
            replies.removeFirst().resume(with: result)
        }
    }

    private func makeRow(root: UUID = UUID()) -> MultiplayerActivity {
        MultiplayerActivity(id: UUID(), kind: "reply_added", entry_id: root, created_at: .now,
                            root_id: root, root_label: "Retained entry")
    }

    private func entry(id: UUID, root: UUID, owner: UUID, content: String, shared: UUID) -> Entry {
        Entry(id: id, user_id: owner, parent_id: id == root ? nil : root, root_id: id == root ? nil : root,
              depth: id == root ? 0 : 1, content: content, created_at: .now, pinned_at: nil,
              isContentHidden: false, comment_count: nil, resurface_count: 0, fire_count: 0, attachments: nil,
              collection_id: nil, collection_name: nil, collection_parent_id: nil, collection_parent_name: nil,
              share_context_id: shared)
    }

    @Test func coherentPageKeepsAuthorizedPreviewsThroughRefreshAndEvictsOnRevoke() async {
        let viewer = UUID(), root = UUID(), comment = UUID(), shared = UUID()
        let row = MultiplayerActivity(id: UUID(), kind: "reply_added", entry_id: comment, created_at: .now,
                                      root_id: root, root_label: "Root context")
        var active = viewer
        var transportFailed = false
        var subjectsWithdrawn = false
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { active }, fetchPage: {
            _ in [row]
        }, fetchPreviewEntries: { _ in
            if transportFailed { throw URLError(.notConnectedToInternet) }
            let subject = entry(id: comment, root: root, owner: viewer, content: "Exact preview", shared: shared)
            return subjectsWithdrawn ? [] : [entry(id: root, root: root, owner: viewer,
                                                   content: "Root context", shared: shared), subject]
        })
        await store.refresh()
        #expect(store.rows == [row])
        #expect(store.presentation(for: row)?.preview == "Exact preview")
        transportFailed = true
        await store.refresh()
        #expect(store.presentation(for: row)?.preview == "Exact preview")
        transportFailed = false
        subjectsWithdrawn = true
        await store.refresh()
        #expect(store.presentation(for: row)?.preview == ActivityReplyPreview.unavailable)
        active = UUID()
        #expect(store.presentation(for: row) == nil)
        active = viewer
        store.evict(root: root)
        #expect(store.rows.isEmpty)
        #expect(store.presentation(for: row) == nil)
    }

    @Test func authorizedPagePublishesWhileExactPreviewIsStillLoading() async {
        let viewer = UUID(), root = UUID(), shared = UUID()
        let row = MultiplayerActivity(id: UUID(), kind: "entry_shared", entry_id: root, created_at: .now,
                                      root_id: root, root_label: "Root context")
        var preview: CheckedContinuation<[Entry], Never>?
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer },
                                        fetchPage: transport.load, fetchPreviewEntries: { _ in
            await withCheckedContinuation { preview = $0 }
        })
        let fetching = Task { await store.refresh() }
        await transport.waitForRequests(1)
        #expect(store.rows.isEmpty)
        transport.respond(.success([row]))
        for _ in 0..<200 where preview == nil {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(store.rows == [row])
        #expect(store.state == .loaded)
        #expect(store.presentation(for: row) == nil)
        preview?.resume(returning: [entry(id: root, root: root, owner: viewer, content: "Whole entry", shared: shared)])
        await fetching.value
        #expect(store.presentation(for: row)?.preview == "Whole entry")
    }

    @Test func concurrentRefreshesShareTheFirstResponseEvenWhenTheCallerCancels() async {
        let viewer = UUID()
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer }, fetchPage: transport.load)
        let row = makeRow()
        #expect(store.state == .initialLoading)
        let first = Task { await store.refresh() }
        await transport.waitForRequests(1)
        let pull = Task { await store.refresh() }
        first.cancel()
        await Task.yield()
        transport.respond(.success([row]))
        await first.value
        await pull.value
        #expect(transport.cursors.count == 1)
        #expect(store.hasAppliedPage)
        #expect(store.state == .loaded)
        #expect(store.rows == [row])
    }

    @Test func refreshSignalReconcilesAfterApplyingTheInFlightPage() async {
        let viewer = UUID()
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer }, fetchPage: transport.load)
        let firstRow = makeRow()
        let newer = makeRow()
        let first = Task { await store.refresh() }
        await transport.waitForRequests(1)
        let signal = Task { await store.refresh(followingSignal: true) }
        await Task.yield()
        transport.respond(.success([firstRow]))
        await transport.waitForRequests(2)
        #expect(store.rows == [firstRow])
        transport.respond(.success([newer, firstRow, newer]))
        await first.value
        await signal.value
        #expect(store.rows == [newer, firstRow])
        #expect(transport.cursors == [nil, nil])
    }

    @Test func failedCoalescedSignalsLeaveRetryAvailableImmediately() async {
        let viewer = UUID()
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer }, fetchPage: transport.load)
        let first = Task { await store.refresh() }
        await transport.waitForRequests(1)
        let signal = Task { await store.refresh(followingSignal: true) }
        await Task.yield()
        transport.respond(.failure(URLError(.timedOut)))
        await first.value
        await signal.value
        #expect(transport.cursors.count == 1)
        #expect(store.state == .failed)
        let row = makeRow()
        let retry = Task { await store.refresh(retrying: true) }
        await transport.waitForRequests(2)
        transport.respond(.success([row]))
        await retry.value
        #expect(store.rows == [row])
        #expect(store.state == .loaded)
    }

    @Test func failuresNeverBecomeEmptyAndTheSnapshotSurvivesOfflineRelaunch() async {
        let viewer = UUID()
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer }, fetchPage: transport.load)
        let row = makeRow()
        var request = Task { await store.refresh() }
        await transport.waitForRequests(1)
        transport.respond(.failure(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Malformed fixture"))))
        await request.value
        #expect(!store.hasAppliedPage)
        #expect(store.state == .failed)
        request = Task { await store.refresh() }
        await transport.waitForRequests(2)
        transport.respond(.success([row]))
        await request.value
        let reopened = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer }, fetchPage: transport.load)
        #expect(reopened.rows.map(\.id) == [row.id])
        #expect(!reopened.hasAppliedPage)
        request = Task { await reopened.refresh() }
        await transport.waitForRequests(3)
        #expect(reopened.state == .refreshing)
        #expect(reopened.rows.map(\.id) == [row.id])
        transport.respond(.failure(URLError(.notConnectedToInternet)))
        await request.value
        #expect(reopened.rows.map(\.id) == [row.id])
        #expect(reopened.state == .failed)
        request = Task { await reopened.refresh() }
        await transport.waitForRequests(4)
        transport.respond(.success([]))
        await request.value
        #expect(reopened.hasAppliedPage)
        #expect(reopened.state == .confirmedEmpty)
        #expect(reopened.rows.isEmpty)
    }

    @Test func revocationAndAccountSwitchRejectLatePages() async {
        let viewer = UUID()
        let other = UUID()
        var active = viewer
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { active }, fetchPage: transport.load)
        let revoked = makeRow()
        let remaining = makeRow()
        let oldRequest = Task { await store.refresh() }
        await transport.waitForRequests(1)
        store.evict(root: revoked.root_id!)
        let newerRequest = Task { await store.refresh() }
        await transport.waitForRequests(2)
        transport.respond(.success([revoked]))
        await oldRequest.value
        #expect(store.rows.isEmpty)
        transport.respond(.success([remaining]))
        await newerRequest.value
        #expect(store.rows == [remaining])

        let pending = Task { await store.refresh() }
        await transport.waitForRequests(3)
        active = other
        #expect(store.rows.isEmpty)
        transport.respond(.success([revoked]))
        await pending.value
        #expect(store.rows.isEmpty)
        #expect(store.state == .failed)
        active = viewer
        #expect(store.rows == [remaining])
    }

    @Test func paginatedRefreshRevalidatesThePreviouslyLoadedRange() async {
        let viewer = UUID()
        let transport = PageTransport()
        let store = ActivityCenterStore(repository: nil, viewer: viewer, currentViewer: { viewer }, fetchPage: transport.load)
        let firstPage = (0..<50).map { _ in makeRow() }
        let lastRow = makeRow()
        var request = Task { await store.refresh() }
        await transport.waitForRequests(1)
        transport.respond(.success(firstPage))
        await request.value
        #expect(store.canLoadEarlier)
        request = Task { await store.refresh(loadMore: true) }
        await transport.waitForRequests(2)
        #expect(store.rows.count == 50)
        transport.respond(.success([lastRow]))
        await request.value
        #expect(!store.canLoadEarlier)
        #expect(store.rows.count == 51)
        request = Task { await store.refresh() }
        await transport.waitForRequests(3)
        transport.respond(.success(firstPage))
        await transport.waitForRequests(4)
        #expect(store.rows.count == 51)
        transport.respond(.success([]))
        await request.value
        #expect(store.rows.count == 50)
        #expect(transport.cursors == [nil, firstPage.last?.id, nil, firstPage.last?.id])
    }
}
