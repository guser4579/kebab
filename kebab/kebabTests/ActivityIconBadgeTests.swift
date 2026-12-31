import Foundation
import Testing
@testable import kebab

@Suite @MainActor
struct ActivityIconBadgeTests {
    private final class PendingCount {
        private var completion: CheckedContinuation<Int, Never>?

        func fetch() async -> Int {
            await withCheckedContinuation { completion = $0 }
        }

        func waitForFetch() async {
            while completion == nil { await Task.yield() }
        }

        func complete(with count: Int) {
            completion?.resume(returning: count)
            completion = nil
        }
    }

    @Test func directAlertsDecodeOnlyOpaqueRoutesAndPreserveLegacyTaps() {
        let route = UUID(), receipt = UUID()
        #expect(ActivityPushDelivery.Tap.parse([
            "kebab.activity.route": route.uuidString,
            "aps": ["alert": ["title": "New activity in Kebab"]],
        ]) == .direct(route))
        #expect(ActivityPushDelivery.Tap.parse([
            "kebab.activity.receipt": receipt.uuidString,
        ]) == .legacyReceipt(receipt))
        #expect(ActivityPushDelivery.Tap.parse(["kebab.activity.route": "invalid"]) == nil)
        #expect(ActivityPushDelivery.Tap.parse(["kebab.activity.badge": route.uuidString]) == nil)
    }

    @Test func reflectsAbsoluteCountsAndKeepsTheLastValueOffline() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        var writes: [Int] = []
        let viewer = UUID()
        let badge = ActivityIconBadge(defaults: defaults) { writes.append($0) }
        badge.activate(viewer: viewer)
        #expect(try await badge.reconcile(viewer: viewer) { 3 } == 3)
        await #expect(throws: URLError.self) {
            try await badge.reconcile(viewer: viewer) { throw URLError(.notConnectedToInternet) }
        }
        #expect(writes == [0, 3])
        #expect(try await badge.reconcile(viewer: viewer) { 2 } == 2)
        #expect(try await badge.reconcile(viewer: viewer) { 2 } == 2)
        #expect(try await badge.reconcile(viewer: viewer) { 0 } == 0)
        #expect(writes == [0, 3, 2, 2, 0])
    }

    @Test func laterFetchWinsWhenAnOlderResponseArrivesLast() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        var writes: [Int] = []
        let viewer = UUID()
        let badge = ActivityIconBadge(defaults: defaults) { writes.append($0) }
        badge.activate(viewer: viewer)
        let delayed = PendingCount()
        let older = Task { try await badge.reconcile(viewer: viewer, fetch: delayed.fetch) }
        await delayed.waitForFetch()
        #expect(try await badge.reconcile(viewer: viewer) { 1 } == 1)
        delayed.complete(with: 4)
        #expect(try await older.value == nil)
        #expect(writes == [0, 1])
    }

    @Test func relaunchRetainsBindingAndSignOutFencesOutstandingRequests() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        var writes: [Int] = []
        let first = UUID(), second = UUID()
        let original = ActivityIconBadge(defaults: defaults) { _ in }
        original.activate(viewer: first)
        let firstBinding = try #require(original.nonce(for: first))
        let relaunched = ActivityIconBadge(defaults: defaults) { writes.append($0) }
        #expect(relaunched.nonce(for: first) == firstBinding)
        relaunched.activate(viewer: first)
        #expect(writes.isEmpty)

        let delayed = PendingCount()
        let older = Task { try await relaunched.reconcile(viewer: first, fetch: delayed.fetch) }
        await delayed.waitForFetch()
        relaunched.clear()
        #expect(relaunched.nonce(for: first) == nil)
        relaunched.activate(viewer: second)
        #expect(try await relaunched.reconcile(viewer: second) { 1 } == 1)
        delayed.complete(with: 5)
        #expect(try await older.value == nil)
        #expect(writes == [0, 0, 1])
        #expect(relaunched.nonce(for: second) != firstBinding)
    }
}
