import Foundation
import Testing
@testable import kebab

@MainActor
struct ActivityReplyPreview132Tests {
    @Test("Each receipt uses its exact reply and the grouped parent retains its entry context")
    func exactTargets() throws {
        let root = UUID()
        let first = reply(root: root, content: "Blake’s **first comment**")
        let nested = reply(root: root, parent: first.id, content: "Casey’s reply\nA second line")
        let rows = [receipt(first.id, root: root), receipt(nested.id, root: root)]
        let targets = Set(rows.compactMap(ActivityReplyPreview.Target.init))
        let labels = ActivityReplyPreview.labels(for: targets, from: [nested, first])
        let group = try #require(ActivityGroup.groups(rows, scope: .inbox, at: .now).first)
        #expect(group.latest.root_label == "Root entry context")
        #expect(group.rows.count == 2)
        #expect(labels[rows[0].id] == "Blake’s first comment")
        #expect(labels[rows[1].id] == "Casey’s reply\nA second line")
        #expect(ActivityReplyPreview.Target(receipt(root, root: root)) == nil)
        #expect(ActivityReplyPreview.Target(receipt(first.id, root: root, kind: "reaction_added")) != nil)
    }

    @Test("Reply previews preserve readable text with a 90-character cap and mask links")
    func formattedPreview() throws {
        let root = UUID()
        let rich = reply(root: root, content: " **Plan**\n- Review the options\nhttps://example.com/private")
        let long = reply(root: root, content: "Note " + String(repeating: "🧑🏽‍💻", count: 110))
        let richTarget = try #require(ActivityReplyPreview.Target(receipt(rich.id, root: root)))
        let longTarget = try #require(ActivityReplyPreview.Target(receipt(long.id, root: root)))
        let labels = ActivityReplyPreview.labels(for: [richTarget, longTarget], from: [rich, long])
        #expect(labels[richTarget.notificationID] == "Plan\n• Review the options\n[Link]")
        let capped = try #require(labels[longTarget.notificationID])
        #expect(capped.count == 90)
        #expect(capped.hasSuffix("🧑🏽‍💻…"))
    }

    @Test("Attachment-only, empty, deleted, hidden, mismatched and inaccessible replies stay safe")
    func safeFallbacks() throws {
        let root = UUID()
        let image = EntryAttachment(type: "image", url: "private/object",
                                    title: "Private filename", favicon_url: nil, image_url: nil, file: nil)
        let photo = reply(root: root, content: "\n ", attachments: [image])
        let empty = reply(root: root, content: " ")
        let deleted = reply(root: root, content: "Deleted secret", attachments: [image], deleted: true)
        let hidden = reply(root: root, content: "Hidden secret", attachments: [image], hidden: true)
        let other = reply(root: UUID(), content: "Different conversation")
        let entries = [photo, empty, deleted, hidden, other]
        let targets = try (entries.map(\.id) + [UUID()]).map {
            try #require(ActivityReplyPreview.Target(receipt($0, root: root)))
        }
        let labels = ActivityReplyPreview.labels(for: Set(targets), from: entries)
        #expect(labels[targets[0].notificationID] == "Added a photo")
        #expect(labels[targets[1].notificationID] == "No comment text")
        for target in targets.dropFirst(2) {
            #expect(labels[target.notificationID] == ActivityReplyPreview.unavailable)
        }
    }

    @Test("Detail and inbox use the same exact authorized reply address")
    func replyAddress() throws {
        let root = UUID()
        let entry = reply(root: root, content: "Visible reply")
        let hidden = reply(root: root, content: "Hidden", hidden: true)
        let deleted = reply(root: root, content: "Deleted", deleted: true)
        let activity = receipt(entry.id, root: root)
        let expected = ActivityReplyTarget(rootID: root, entryID: entry.id)
        #expect(ActivityReplyTarget(reply: entry) == expected)
        #expect(activity.exactReplyTarget == expected)
        #expect(ActivityReplyTarget(reply: hidden) == nil)
        #expect(ActivityReplyTarget(reply: deleted) == nil)
        #expect(receipt(root, root: root).exactReplyTarget == nil)
        #expect(receipt(entry.id, root: root, kind: "entry_shared").exactReplyTarget == nil)
    }

    @Test("Cached activity retains exact references while redacting content")
    func redactedSnapshot() {
        let root = UUID()
        let entryID = UUID()
        var activity = receipt(entryID, root: root)
        activity.actor = .init(name: "Confidential actor")
        activity.reminder_note = "Private note"
        activity.emoji = "💡"
        let snapshot = activity.redactedForCache()
        #expect(snapshot.id == activity.id)
        #expect(snapshot.exactReplyTarget == activity.exactReplyTarget)
        #expect(snapshot.actor == nil)
        #expect(snapshot.root_label == nil)
        #expect(snapshot.reminder_note == nil)
        #expect(snapshot.emoji == nil)
    }

    @Test("Only read, dismiss and snooze suppress a reply receipt")
    func optimisticReceiptSuppression() {
        #expect(ActivityChange.Action.read.suppressesUnreadReply)
        #expect(ActivityChange.Action.dismiss.suppressesUnreadReply)
        #expect(ActivityChange.Action.snooze.suppressesUnreadReply)
        #expect(!ActivityChange.Action.restore.suppressesUnreadReply)
        #expect(!ActivityChange.Action.unsnooze.suppressesUnreadReply)
    }

    @Test("The reply dot holds for 2,700 ms while acknowledgement waits 450 ms")
    func dotPresentation() {
        let visibility = ReplyActivityVisibility.acknowledgementDelay
        #expect(visibility == .milliseconds(450))
        #expect(ReplyActivityVisibility.dotPresentationDuration == visibility * 2 * 3)
        #expect(ReplyActivityVisibility.dotPresentationDuration == .milliseconds(2700))
    }

    private func receipt(_ entryID: UUID, root: UUID, kind: String = "reply_added") -> MultiplayerActivity {
        MultiplayerActivity(id: UUID(), kind: kind, entry_id: entryID, created_at: .now, read_at: nil,
                            root_id: root, root_label: "Root entry context")
    }

    private func reply(root: UUID, parent: UUID? = nil, content: String, attachments: [EntryAttachment]? = nil,
                       hidden: Bool = false, deleted: Bool = false) -> Entry {
        Entry(id: UUID(), user_id: UUID(), parent_id: parent ?? root, root_id: root,
              depth: parent == nil ? 1 : 2, content: content, created_at: .now, pinned_at: nil,
              isContentHidden: hidden, comment_count: nil, resurface_count: 0, fire_count: 0, attachments: attachments,
              collection_id: nil, collection_name: nil, collection_parent_id: nil, collection_parent_name: nil,
              share_context_id: UUID(), deleted_at: deleted ? .now : nil)
    }
}
