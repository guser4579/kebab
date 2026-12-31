import Foundation

/// A local archive pass prefers unvisited roots, then resets only when all
/// eligible alternatives have been seen. Recent picks survive the pass reset.
nonisolated struct ArchiveRandom {
    private(set) var seen: Set<UUID> = []
    private var recent: [UUID] = []

    static func isEligibleRoot(_ entry: Entry) -> Bool {
        entry.parent_id == nil && !entry.isContentHidden && !entry.isTombstone
            && (!entry.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || entry.linkAttachment != nil || !entry.imageAttachments.isEmpty || !entry.fileAttachments.isEmpty)
    }

    mutating func pick<R: RandomNumberGenerator>(
        from entries: [Entry], current: UUID?, membership: [UUID: UUID], using generator: inout R
    ) -> Entry? {
        let eligible = entries.filter { Self.isEligibleRoot($0) && $0.id != current }
        guard !eligible.isEmpty else { return nil }
        let unvisited = eligible.filter { !seen.contains($0.id) }
        let pool = unvisited.isEmpty ? eligible : unvisited
        if unvisited.isEmpty { seen.removeAll(keepingCapacity: true) }

        let avoid = Set(recent.suffix(min(5, max(0, eligible.count - 1))))
        let cooled = pool.filter { !avoid.contains($0.id) }
        let choices = cooled.isEmpty ? pool : cooled
        let previous = entries.first { $0.id == current }
        let calendar = Calendar.current
        let age = previous.map { calendar.component(.year, from: $0.created_at) }
        let collection = previous.flatMap { membership[$0.id] }
        let varied = choices.filter {
            membership[$0.id] != collection || calendar.component(.year, from: $0.created_at) != age
        }
        return (varied.isEmpty ? choices : varied).randomElement(using: &generator)
    }

    mutating func record(_ id: UUID) {
        seen.insert(id)
        recent.append(id)
        recent = Array(recent.suffix(6))
    }

    /// For a terse root, an existing substantial reply can supply the
    /// conversation context that made it worthwhile to revisit.
    static func context(for root: Entry, replies: [Entry]) -> Entry? {
        guard root.content.trimmingCharacters(in: .whitespacesAndNewlines).count < 40 else { return nil }
        return replies.filter { !$0.isContentHidden && !$0.isTombstone &&
            $0.content.trimmingCharacters(in: .whitespacesAndNewlines).count >= 60 }
            .max { a, b in
                if a.created_at != b.created_at { return a.created_at < b.created_at }
                return a.id.uuidString < b.id.uuidString
            }
    }
}
