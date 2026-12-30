import Foundation

/// Shared copy for Activity and iOS presentation. Callers must resolve
/// content from the current viewer's authorized projection.
nonisolated enum NotificationCopy {
    static func systemLine(_ text: String, limit: Int = 120) -> String {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return clipped(collapsed, limit: limit)
    }

    static func clipped(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)) + "…"
    }

    static func content(_ entry: Entry?) -> String? {
        guard let entry, !entry.isTombstone, !entry.isContentHidden else { return nil }
        let text = Markup.plainText(entry.content)
            .replacingOccurrences(of: #"(?:https?://|kebab-multiplayer://)\S+"#, with: "[Link]",
                                  options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return clipped(text, limit: 90) }
        if !entry.imageAttachments.isEmpty { return entry.imageAttachments.count == 1 ? "Added a photo" : "Added photos" }
        if !entry.fileAttachments.isEmpty { return "Added an attachment" }
        if entry.linkAttachment != nil { return "Added a link" }
        return nil
    }

    static func action(_ row: MultiplayerActivity, viewer: UUID?, ownership: ActivityTargetOwnership?) -> String {
        switch row.kind {
        case MultiplayerActivity.replyAddedKind:
            if ownership?.isNested == true {
                return ownership?.ownerID == viewer && viewer != nil ? "Replied to your comment" : "Replied to a comment"
            }
            return ownership?.ownerID == viewer && viewer != nil ? "Commented on your shared entry" : "Commented on a shared entry"
        case "reaction_added":
            let emoji = row.emoji.map { " " + $0 } ?? ""
            return "Reacted\(emoji) to your \(row.is_reply == true ? "comment" : "entry")"
        case "member_joined", "invite_accepted":
            if row.actor?.person_id == viewer, viewer != nil { return "Joined a shared entry" }
            return ownership?.ownerID == viewer && viewer != nil ? "Joined your shared entry" : "Joined a shared entry"
        default: return row.title(viewer: viewer)
        }
    }

    static func action(for rows: [MultiplayerActivity], latest: MultiplayerActivity,
                       viewer: UUID?, ownership: ActivityTargetOwnership?) -> String {
        guard latest.kind == "reaction_added", rows.count > 1 else {
            return action(latest, viewer: viewer, ownership: ownership)
        }
        var seen = Set<String>()
        let emojis = ([latest] + rows).compactMap(\.emoji).filter { seen.insert($0).inserted }
        let preview = emojis.prefix(3).joined(separator: " ")
        let count = emojis.count > 3 ? " +\(emojis.count - 3)" : ""
        let target = latest.is_reply == true ? "comment" : "entry"
        return "Reacted \(preview)\(count) to your \(target)"
    }

    static func headline(actor: String?, otherActors: Int, action: String) -> String {
        let name = systemLine(actor ?? "", limit: 60)
        let lead = name.isEmpty ? "Someone" : name
        let others = switch otherActors {
        case 0: ""
        case 1: " and 1 other"
        default: " and \(otherActors) others"
        }
        guard let initial = action.first else { return lead + others }
        return lead + others + " " + initial.lowercased() + action.dropFirst()
    }
}

nonisolated struct ActivityTargetOwnership: Equatable {
    let ownerID: UUID?
    let isNested: Bool
}
