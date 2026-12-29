import Foundation
import Testing
@testable import kebab

@Suite("Build 118 search corpus")
struct Build118SearchTests {
    @Test func mergesOnlyTheCurrentAccountsPrivateAndPendingRows() {
        let owner = UUID()
        let other = UUID()
        let context = UUID()
        let privateEntry = entry(owner: owner, text: "Historic private entry")
        let shared = entry(owner: other, text: "Authorized shared entry", context: context)
        let hidden = entry(owner: owner, text: "Hidden entry", hidden: true)
        let hiddenReply = entry(owner: owner, text: "Hidden context reply", parent: hidden)
        let deleted = entry(owner: owner, text: "Deleted entry", deleted: true)
        let madeOffline = entry(owner: owner, text: "Pending private entry")
        let otherPrivate = entry(owner: other, text: "Another account")
        let visible = SearchCorpusStore.searchableEntries(
            committed: [privateEntry, shared, otherPrivate, hidden, hiddenReply, deleted],
            pending: [privateEntry, madeOffline, otherPrivate], owner: owner
        )
        #expect(visible.map(\.id) == [privateEntry.id, shared.id, madeOffline.id])
        #expect(SearchCorpusStore.searchableEntries(committed: visible, pending: [], owner: nil).isEmpty)
    }

    @Test func indexesAnOldNestedChecklistWithoutMatchingDeletedText() async {
        let owner = UUID()
        let root = entry(owner: owner, text: "Journal binding")
        let reply = entry(owner: owner, text: "Comment", parent: root)
        let nested = entry(owner: owner, text: "**Research**\n- [ ] Compare ultramarine", parent: reply)
        let deleted = entry(owner: owner, text: "Removed cobalt", parent: reply, deleted: true)
        let engine = SearchEngine()
        await engine.update(snapshot: SearchCorpusSnapshot(
            entries: [root, reply, nested, deleted], membership: [:], collectionNames: [:]
        ))
        let match = await engine.search(rawQuery: "  ULTRAMARINE  ", recentActivityRoots: [])
        #expect(match.results.map(\.id) == [nested.id])
        #expect(match.results.first?.rootId == root.id)
        let gone = await engine.search(rawQuery: "cobalt", recentActivityRoots: [])
        #expect(gone.isEmpty)
    }

    private func entry(owner: UUID, text: String, parent: Entry? = nil,
                       context: UUID? = nil, hidden: Bool = false, deleted: Bool = false) -> Entry {
        Entry(id: UUID(), user_id: owner, parent_id: parent?.id, root_id: parent.map { $0.root_id ?? $0.id },
              depth: parent.map { $0.depth + 1 } ?? 0, content: text,
              created_at: Date(timeIntervalSince1970: 1_577_836_800), pinned_at: nil,
              isContentHidden: hidden, comment_count: nil, resurface_count: 0, fire_count: 0,
              attachments: nil, collection_id: nil, collection_name: nil,
              collection_parent_id: nil, collection_parent_name: nil,
              share_context_id: context, deleted_at: deleted ? Date() : nil)
    }
}
