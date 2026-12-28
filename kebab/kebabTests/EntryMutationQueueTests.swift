import Foundation
import Testing
@testable import kebab

@MainActor
struct EntryMutationQueueTests {
    private func entry() -> Entry {
        Entry(id: UUID(), user_id: UUID(), parent_id: nil, root_id: nil, depth: 0,
              content: "original", created_at: Date(), pinned_at: nil, isContentHidden: false,
              comment_count: nil, resurface_count: 0, fire_count: 0, attachments: nil,
              collection_id: nil, collection_name: nil, collection_parent_id: nil, collection_parent_name: nil)
    }

    @Test("Pages in flight keep the newest edit even if the older write fails")
    func delayedPageAfterTwoEdits() async {
        let queue = EntryMutationQueue()
        let original = entry()
        let beforeEdits = queue.protectPage()
        let gate = AsyncStream<Void>.makeStream()
        var visible = original
        var requests: [String] = []
        let first = queue.enqueue(.content("first"), for: visible) {
            requests.append("first")
            for await _ in gate.stream {}
            return false
        } publish: { visible = $0.applying(to: visible) }
        let duringEdits = queue.protectPage()
        let second = queue.enqueue(.content("latest"), for: visible) {
            requests.append("latest")
            return true
        } publish: { visible = $0.applying(to: visible) }

        #expect(visible.content == "latest")
        gate.continuation.finish()
        let firstAccepted = await first.value
        let secondAccepted = await second.value
        #expect(!firstAccepted && secondAccepted)
        #expect(requests == ["first", "latest"])
        #expect(visible.content == "latest")

        let stale = original.withFireCount(9)
        #expect(beforeEdits(stale) == stale.withContent("latest"))
        #expect(duringEdits(stale) == stale.withContent("latest"))
        #expect(queue.protectPage()(stale) == stale)
    }

    @Test("A held write does not block writes on another entry")
    func independentEntries() async {
        let queue = EntryMutationQueue()
        let gate = AsyncStream<Void>.makeStream()
        let held = queue.enqueue(.fire, for: entry()) {
            for await _ in gate.stream {}
            return false
        } publish: { _ in }
        let independent = queue.enqueue(.resurface, for: entry()) { true } publish: { _ in }
        let accepted = await independent.value
        gate.continuation.finish()
        let rejected = await held.value
        #expect(accepted && !rejected)
    }
}
