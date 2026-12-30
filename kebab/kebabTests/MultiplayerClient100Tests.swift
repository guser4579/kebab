import Foundation
import Testing
import UIKit
@testable import kebab

@Suite("Client 100 shared content")
struct MultiplayerClient100Tests {
    @Test("The identity projection preserves the author, sharer and optional avatar")
    func scopedIdentity() throws {
        let id = UUID().uuidString.lowercased()
        let response = Data("""
            {"author":{"name":"Avery","avatar_path":"\(id)/avatar-\(id).jpg"},
             "sharer":{"name":"Blake","avatar_path":null}}
            """.utf8)
        let identity = try JSONDecoder().decode(EntryIdentity.self, from: response)
        #expect(identity.author.avatar_path == "\(id)/avatar-\(id).jpg")
        #expect(identity.sharer?.avatar_path == nil)
        #expect(identity.accessibilityName == "By Avery, shared by Blake")
        #expect(EntryIdentity(author: .init(name: "Deleted account"), sharer: nil).accessibilityName == "By Deleted account")
    }

    @Test("The checklist wire format keeps stable IDs and per-item revisions")
    func checklistState() throws {
        let id = UUID()
        let state = try JSONDecoder().decode(SharedChecklistState.self, from: Data("""
            {"entry_revision":41,"items":[{"id":"\(id)","line_index":2,"checked":true,"revision":3}]}
            """.utf8))
        #expect(state.entry_revision == 41)
        #expect(state.items.first == .init(id: id, line_index: 2, checked: true, revision: 3))
    }

    @Test("A relaunched outbox preserves exact mutation IDs and the account boundary")
    func checklistQueueRelaunch() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let owner = UUID()
        let anotherAccount = UUID()
        let entry = UUID()
        let item = UUID()
        let first = SharedChecklistChange(
            p_entry_id: entry, p_item_id: item, p_expected_revision: 8, p_checked: true, p_mutation_id: UUID()
        )
        let second = SharedChecklistChange(
            p_entry_id: entry, p_item_id: item, p_expected_revision: 9, p_checked: false, p_mutation_id: UUID()
        )
        try OutboxStore(directory: folder).saveChecklistChanges([first, second], owner: owner)
        let relaunched = OutboxStore(directory: folder)
        #expect(relaunched.loadChecklistChanges(owner: owner) == [first, second])
        #expect(relaunched.loadChecklistChanges(owner: anotherAccount).isEmpty)
        #expect(relaunched.loadAll().isEmpty)
        relaunched.purge(owner: anotherAccount)
        #expect(relaunched.loadChecklistChanges(owner: owner) == [first, second])
        relaunched.purge(owner: owner)
        #expect(relaunched.loadChecklistChanges(owner: owner).isEmpty)
    }

    @Test("A failed replacement keeps the exact pending checklist change")
    func failedChecklistWrite() throws {
        enum Failure: Error { case disk }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let owner = UUID()
        let pending = SharedChecklistChange(
            p_entry_id: UUID(), p_item_id: UUID(), p_expected_revision: 0, p_checked: true, p_mutation_id: UUID()
        )
        try OutboxStore(directory: folder).saveChecklistChanges([pending], owner: owner)
        let failing = OutboxStore(directory: folder, writeAtomically: { _, _ in throw Failure.disk })
        #expect(throws: Failure.disk) { try failing.saveChecklistChanges([], owner: owner) }
        #expect(OutboxStore(directory: folder).loadChecklistChanges(owner: owner) == [pending])
    }

    @Test("The compact overlay keeps its gap and disables scale and travel with Reduce Motion")
    func compactOverlayMotion() {
        #expect(ComposerOption.gap == 12)
        let spring = ComposerOptionsMotion(reduceMotion: false)
        #expect(spring.scale == 0.97)
        #expect(spring.travel == Style.Spacing.base)
        let reduced = ComposerOptionsMotion(reduceMotion: true)
        #expect(reduced.scale == 1)
        #expect(reduced.travel == 0)
    }

    @Test("Share, notifications and composer assets use one intrinsic grid")
    func iconFamily() throws {
        let names = ["share-03", "ai-brain-03", "trending-up", "bell-unread-indicator", NotificationBell.standard.asset, NotificationBell.unread.asset]
            + ComposerOption.allCases.map(\.icon)
        for name in names {
            let image = try #require(UIImage(named: name))
            #expect(image.size.width == Style.Icon.grid)
            #expect(image.size.height == Style.Icon.grid)
        }
        #expect(Style.Icon.actionHit == 44)
        #expect(NotificationBell.unread.label == "Notifications, unread")
    }
}
