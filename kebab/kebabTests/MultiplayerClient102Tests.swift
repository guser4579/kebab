import Foundation
import Supabase
import Testing
@testable import kebab

@Suite("Client 102 durable interactions")
struct MultiplayerClient102Tests {
    private func entry(content: String, owner: UUID = UUID()) -> Entry {
        Entry(id: UUID(), user_id: owner, parent_id: nil, root_id: nil, depth: 0,
              content: content, created_at: .distantPast, pinned_at: nil, isContentHidden: false,
              comment_count: 12, resurface_count: 8, viewer_resurface_count: 2, fire_count: 0,
              attachments: nil, collection_id: UUID(), collection_name: "Journal",
              collection_parent_id: nil, collection_parent_name: nil, share_context_id: UUID(),
              revision: 3, identity: .init(author: .init(name: "Avery"), sharer: nil))
    }

    @Test("Checklist acknowledgments merge only marker changes into the rendered row")
    func mergesChecklistMetadataInPlace() {
        let row = entry(content: "a\n- [ ] B\n\t- [X] C")
        let water = UUID()
        let map = UUID()
        let layout = SharedChecklistState.shapeKey(row.content)
        let newer = SharedChecklistState(entry_revision: 5, items: [
            .init(id: water, line_index: 1, checked: true, revision: 1),
            .init(id: map, line_index: 2, checked: false, revision: 1)
        ], shape_key: layout)
        let delayed = SharedChecklistState(entry_revision: 4, items: [
            .init(id: water, line_index: 1, checked: true, revision: 1),
            .init(id: map, line_index: 2, checked: true, revision: 0)
        ], shape_key: layout)
        let updated = newer.merging(into: row)
        #expect(updated.content == "a\n- [x] B\n\t- [ ] C")
        #expect(updated.id == row.id)
        #expect(updated.comment_count == 12)
        #expect(updated.identity == row.identity)
        #expect(updated.collection_id == row.collection_id)
        #expect(updated.viewer_resurface_count == 2)
        #expect(delayed.merging(into: updated) == updated)
        #expect(newer.merging(into: row.withContent("Different body\n- [ ] A")) ==
                row.withContent("Different body\n- [ ] A"))
        #expect(SharedChecklistState.shapeKey("a\n- [x] B") ==
                "6ef68ce312ad745394e0a0364c9de1a6257a03498b651bfcd72682462df66a3b")
    }

    @Test("A delayed missing avatar cannot displace an image or resurrect a removal")
    func avatarRevision() {
        let photo = ProfileAvatarSource(path: "photo", revision: 2)
        let legacy = ProfileAvatarSource(path: "https://example.test/storage/photo", revision: 2)
        #expect(photo.preferring(legacy) == photo)
        #expect(legacy.preferring(photo) == photo)
        #expect(photo.preferring(.init(path: nil, revision: 1)) == photo)
        #expect(photo.preferring(.init(path: nil, revision: 2)) == photo)
        let removal = ProfileAvatarSource(path: nil, revision: 3)
        #expect(photo.preferring(removal) == removal)
        #expect(removal.preferring(photo) == removal)
        #expect(removal.preferring(.init(path: "replacement", revision: 4)).path == "replacement")
    }

    @Test("A queued resurface survives relaunch without adding to the same confirmed count twice")
    func durableResurface() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let owner = UUID()
        let row = entry(content: "An entry", owner: owner)
        let move = PendingResurface(entryID: row.id, mutationID: UUID(), visibleCount: 3)
        try OutboxStore(directory: folder).saveResurfaces([move], owner: owner)
        let relaunched = OutboxStore(directory: folder)
        let client = SupabaseClient(supabaseURL: URL(string: "http://localhost")!, supabaseKey: "test")
        let store = ResurfaceStore(repository: MultiplayerRepository(supabase: client), outbox: relaunched)
        store.configure(owner: owner)
        #expect(store.pending == [move])
        #expect(store.count(for: row) == 3)
        let otherOwner = UUID()
        store.configure(owner: otherOwner)
        #expect(store.pending.isEmpty)
        #expect(relaunched.loadResurfaces(owner: owner) == [move])
    }

    @Test("The spine follows the avatar midpoint across row shapes", arguments: [
        CGRect(x: 16, y: 16, width: 40, height: 40),
        CGRect(x: 40, y: 66, width: 40, height: 40),
        CGRect(x: 40, y: 80, width: 52, height: 52)
    ])
    func spineAnchors(avatar: CGRect) {
        let node = ThreadRailGeometry.node(for: avatar)
        #expect(node.y == avatar.midY)
        #expect(node.x < avatar.minX)
        #expect(ThreadRail.focus(receives: true, continues: true) == .link)
    }
}
