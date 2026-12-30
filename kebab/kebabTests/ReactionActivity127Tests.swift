import Foundation
import Testing
@testable import kebab

struct ReactionActivity127Tests {
    @Test func optimisticIntentsPreserveOrderAndReflectLatestTap() {
        let id = UUID()
        let alpha = EntryReaction(entry_id: id, emoji: "💡", count: 2, selected: false, first_added_at: .distantPast)
        let beta = EntryReaction(entry_id: id, emoji: "🙌", count: 1, selected: true, first_added_at: .now)
        let add = ReactionIntent(entryID: id, rootID: id, emoji: "💡", active: true)
        let remove = ReactionIntent(entryID: id, rootID: id, emoji: "💡", active: false)
        let removeLast = ReactionIntent(entryID: id, rootID: id, emoji: "🙌", active: false)
        let existing = [alpha, beta]
        #expect(add.applying(to: existing).map(\.emoji) == ["💡", "🙌"])
        #expect(add.applying(to: existing).first?.count == 3)
        #expect(add.applying(to: add.applying(to: existing)).first?.count == 3)
        #expect(remove.applying(to: add.applying(to: existing)) == existing)
        #expect(removeLast.applying(to: existing).map(\.emoji) == ["💡"])
    }

    @Test func reactionGroupsUseTheExactSubjectAndKeepRemindersSeparate() {
        let root = UUID()
        let child = UUID()
        let now = Date()
        let parent = MultiplayerActivity(id: UUID(), kind: "reaction_added", entry_id: root, created_at: now,
                                        root_id: root, emoji: "💡", is_reply: false)
        let reply = MultiplayerActivity(id: UUID(), kind: "reaction_added", entry_id: child, created_at: now,
                                       root_id: root, emoji: "❤️", is_reply: true)
        let second = MultiplayerActivity(id: UUID(), kind: "reaction_added", entry_id: child, created_at: now,
                                        root_id: root, emoji: "👍", is_reply: true)
        let reminder = MultiplayerActivity(id: UUID(), kind: "reminder_due", entry_id: root, created_at: now,
                                          root_id: root, reminder_note: "Return to the first sentence")
        let groups = ActivityGroup.groups([parent, reply, second, reminder], scope: .inbox, at: now)
        #expect(groups.count == 3)
        #expect(groups.first { $0.id.source == child }?.rows.count == 2)
        #expect(groups.first { $0.id.family == "reminder_due" }?.latest.reminder_note == reminder.reminder_note)
    }

    @Test func emojiSearchPreservesQualifiedSequencesAndRecentsStayPredictable() {
        let library = EmojiCatalog.library
        #expect(library.categories.count > 6)
        #expect(library.search("thumbs up medium skin").contains { $0.id == "👍🏽" })
        #expect(library.search("woman technologist medium skin").contains { $0.id == "👩🏽‍💻" })
        #expect(library.search("red heart").contains { $0.id == "❤️" })
        #expect(library.quick(recent: ["👩🏽‍💻", "❤️", "❤️"]) == ["👩🏽‍💻", "❤️", "👍", "😂", "🙌", "🤔"])
    }
}
