import Foundation

/// The visible part of a conversation at one navigation level.
struct FocusedThread {
    let ancestors: [Entry]
    let historyNodes: [UUID]
    let replies: [Entry]
    let pendingIDs: Set<UUID>

    init(rootID: UUID, root: Entry?, focus: Entry, data: ThreadData?, pending: [Entry]) {
        if focus.id == rootID {
            ancestors = []
            historyNodes = [focus.id]
        } else {
            ancestors = data?.ancestors(of: focus) ?? []
            let path = ancestors + [focus]
            // Keep a known root on screen even if an intermediate parent is
            // missing, with no connector across the gap in the known path.
            let isLinkedToRoot = root?.id == rootID && path.first?.parent_id == rootID
            historyNodes = (isLinkedToRoot ? [rootID] : []) + path.map(\.id)
        }

        let saved = pending.filter { $0.root_id == rootID && $0.parent_id == focus.id }
        let savedIDs = Set(saved.map(\.id))
        pendingIDs = savedIDs
        replies = (data?.directChildren(of: focus.id) ?? []).filter { !savedIDs.contains($0.id) } + saved
    }

    /// An authorized row patch and the outbox receipt can arrive in either
    /// order. Keep one copy and preserve a newer version already on screen.
    static func mergingReply(_ reply: Entry, into entries: [Entry], rootID: UUID) -> [Entry] {
        guard reply.root_id == rootID, reply.parent_id != nil else { return entries }
        guard let index = entries.firstIndex(where: { $0.id == reply.id }) else { return entries + [reply] }
        guard reply.revision >= entries[index].revision, reply != entries[index] else { return entries }

        var updated = entries
        updated[index] = reply
        return updated
    }
}
