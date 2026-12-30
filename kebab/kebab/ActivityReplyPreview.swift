import Foundation

nonisolated enum ActivityReplyPreview {
    static let unavailable = "Comment preview unavailable"
    struct Target: Hashable {
        let notificationID: UUID
        let entryID: UUID
        let rootID: UUID
        let kind: String

        init?(_ row: MultiplayerActivity) {
            guard let entryID = row.entry_id else { return nil }
            switch row.kind {
            case MultiplayerActivity.replyAddedKind:
                guard row.exactReplyTarget != nil else { return nil }
            case "reaction_added", "entry_shared", "invite_accepted", "member_joined", "reminder_due": break
            default: return nil
            }
            self.notificationID = row.id
            self.entryID = entryID
            self.rootID = row.root_id ?? entryID
            self.kind = row.kind
        }
    }

    struct Presentation: Equatable {
        let preview: String?
        let ownership: ActivityTargetOwnership?
    }

    struct Request: Equatable {
        let viewer: UUID?
        let targets: Set<Target>
        let refresh: Int
        let retry: Int
    }

    static func labels(for targets: Set<Target>, from replies: [Entry]) -> [UUID: String] {
        presentations(for: targets, from: replies).compactMapValues(\.preview)
    }

    static func presentations(for targets: Set<Target>, from entries: [Entry]) -> [UUID: Presentation] {
        let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(uniqueKeysWithValues: targets.map { target in
            let result = presentation(for: target, byID: byID)
            return (target.notificationID, result)
        })
    }

    private static func presentation(for target: Target, byID: [UUID: Entry]) -> Presentation {
        let isReply = target.kind == MultiplayerActivity.replyAddedKind
        guard let entry = byID[target.entryID], !entry.isTombstone, !entry.isContentHidden,
              (entry.root_id ?? entry.id) == target.rootID,
              !isReply || (entry.parent_id != nil && entry.share_context_id != nil) else {
            return Presentation(preview: isReply ? unavailable : nil, ownership: nil)
        }
        let parent = entry.parent_id.flatMap { byID[$0] }
        let ownership = ActivityTargetOwnership(
            ownerID: isReply ? parent?.user_id : entry.user_id,
            isNested: isReply && entry.parent_id != entry.root_id
        )
        let preview = NotificationCopy.content(entry) ?? (isReply ? "No comment text" : nil)
        return Presentation(preview: preview, ownership: ownership)
    }
}
