import Foundation
import Testing
@testable import kebab

struct NotificationCopy135Tests {
    private let viewer = UUID()
    private let root = UUID()
    private let comment = UUID()

    private func record(_ kind: String, emoji: String? = nil, isReply: Bool = false) -> MultiplayerActivity {
        MultiplayerActivity(
            id: UUID(), kind: kind, entry_id: isReply ? comment : root, created_at: .now, read_at: nil,
            actor: .init(name: "Kendall", person_id: UUID()), root_id: root, emoji: emoji, is_reply: isReply
        )
    }

    @Test func actorsAndOwnershipProduceHonestCopy() {
        let added = record("reply_added", isReply: true)
        let shared = ActivityTargetOwnership(ownerID: viewer, isNested: false)
        let nested = ActivityTargetOwnership(ownerID: viewer, isNested: true)
        let collaborator = ActivityTargetOwnership(ownerID: UUID(), isNested: false)
        #expect(NotificationCopy.action(added, viewer: viewer, ownership: shared) == "Commented on your shared entry")
        #expect(NotificationCopy.action(added, viewer: viewer, ownership: nested) == "Replied to your comment")
        #expect(NotificationCopy.action(added, viewer: viewer, ownership: collaborator) == "Commented on a shared entry")
        #expect(NotificationCopy.action(record("member_joined"), viewer: viewer, ownership: shared) == "Joined your shared entry")
        #expect(NotificationCopy.headline(actor: "Kendall", otherActors: 2, action: "Joined your shared entry")
                == "Kendall and 2 others joined your shared entry")
        #expect(NotificationCopy.headline(actor: nil, otherActors: 0, action: "Replied to a comment")
                == "Someone replied to a comment")
    }

    @Test func reactionsKeepTheExactTargetAndCombineDistinctEmoji() {
        let heart = record("reaction_added", emoji: "❤️", isReply: true)
        let same = record("reaction_added", emoji: "❤️", isReply: true)
        let lightbulb = record("reaction_added", emoji: "💡", isReply: true)
        #expect(NotificationCopy.action(heart, viewer: viewer, ownership: nil) == "Reacted ❤️ to your comment")
        #expect(NotificationCopy.action(for: [heart, same, lightbulb], latest: heart, viewer: viewer, ownership: nil)
                == "Reacted ❤️ 💡 to your comment")
        #expect(NotificationCopy.action(record("reaction_added", emoji: "👍🏽"), viewer: viewer, ownership: nil)
                == "Reacted 👍🏽 to your entry")
        #expect(ActivityReplyPreview.Target(heart)?.entryID == comment)
    }

    @Test func systemCopyTruncatesWholeGraphemesAndFlattensWhitespace() {
        let emoji = "👩🏽‍💻"
        #expect(NotificationCopy.systemLine("A\n\t B  \(emoji)") == "A B \(emoji)")
        let clipped = NotificationCopy.systemLine(String(repeating: emoji, count: 145))
        #expect(clipped == String(repeating: emoji, count: 119) + "…")
        #expect(ReminderNotificationContent.title(displayName: "  Sean \n") == "Reminder for Sean")
        #expect(ReminderNotificationContent.title(displayName: "  ") == "Reminder for you")
    }

    @Test func reminderTriggerUsesAUniqueInstantDuringTheDSTFold() throws {
        let format = ISO8601DateFormatter()
        let early = try #require(format.date(from: "2026-11-01T01:30:00-04:00"))
        let late = try #require(format.date(from: "2026-11-01T01:30:00-05:00"))
        let utc = UserNotificationScheduler.triggerComponents(for: early)
        #expect(utc.timeZone?.secondsFromGMT() == 0)
        #expect(utc.hour == 5)
        #expect(UserNotificationScheduler.triggerComponents(for: late).hour == 6)
        #expect(UserNotificationScheduler.triggerComponents(for: late.addingTimeInterval(0.1)).second == 1)
    }
}
