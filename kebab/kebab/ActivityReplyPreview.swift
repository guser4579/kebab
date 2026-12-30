import Foundation

nonisolated enum ActivityReplyPreview {
    static let unavailable = "Comment preview unavailable"
    private static let characterLimit = 90

    struct Target: Hashable {
        let notificationID: UUID
        let rootID: UUID
        let entryID: UUID

        init?(_ row: MultiplayerActivity) {
            guard row.kind == "reply_added", let rootID = row.root_id, let entryID = row.entry_id,
                  rootID != entryID else { return nil }
            notificationID = row.id
            self.rootID = rootID
            self.entryID = entryID
        }
    }

    struct Request: Equatable {
        let viewer: UUID?
        let targets: Set<Target>
        let refresh: Int
        let retry: Int
    }

    static func labels(for targets: Set<Target>, from replies: [Entry]) -> [UUID: String] {
        let byID = Dictionary(replies.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(uniqueKeysWithValues: targets.map { target in
            (target.notificationID, label(for: byID[target.entryID], rootID: target.rootID))
        })
    }

    private static func label(for reply: Entry?, rootID: UUID) -> String {
        guard let reply, reply.parent_id != nil, reply.root_id == rootID, reply.share_context_id != nil,
              !reply.isTombstone, !reply.isContentHidden else { return unavailable }

        let text = Markup.plainText(reply.content)
            .replacingOccurrences(of: #"(?:https?://|kebab-multiplayer://)\S+"#, with: "[Link]",
                                  options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            let prefix = text.prefix(characterLimit)
            return prefix.endIndex == text.endIndex ? text : String(prefix.dropLast()) + "…"
        }
        if !reply.imageAttachments.isEmpty { return reply.imageAttachments.count == 1 ? "Added a photo" : "Added photos" }
        if !reply.fileAttachments.isEmpty { return "Added an attachment" }
        if reply.linkAttachment != nil { return "Added a link" }
        return "No comment text"
    }
}
