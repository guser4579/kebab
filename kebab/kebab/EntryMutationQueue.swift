import Combine
import Foundation

/// Optimistic changes to an entry's content and its two additive counters.
@MainActor
final class EntryMutationQueue {
    enum Field: Hashable {
        case content, fireCount, resurfaceCount
    }

    enum Change {
        case content(String), fire, resurface

        var field: Field {
            switch self {
            case .content: .content
            case .fire: .fireCount
            case .resurface: .resurfaceCount
            }
        }

        func applying(to entry: Entry) -> Entry {
            switch self {
            case let .content(text): entry.withContent(text)
            case .fire: entry.withFireCount(entry.fire_count + 1)
            case .resurface: entry.withResurfaceCount(entry.resurface_count + 1)
            }
        }
    }

    struct Update {
        let field: Field
        let entry: Entry

        func applying(to row: Entry) -> Entry {
            guard row.id == entry.id else { return row }
            switch field {
            case .content: return row.withContent(entry.content)
            case .fireCount: return row.withFireCount(entry.fire_count)
            case .resurfaceCount: return row.withResurfaceCount(entry.resurface_count)
            }
        }
    }

    private final class Writes {
        var confirmed: Entry
        var pending: [Change] = []
        var tail: Task<Bool, Never>?

        init(_ entry: Entry) { confirmed = entry }

        var projected: Entry {
            pending.reduce(confirmed) { $1.applying(to: $0) }
        }
    }

    let updates = PassthroughSubject<Update, Never>()
    private var writes: [UUID: Writes] = [:]

    func pendingContent(for entry: Entry) -> String? {
        guard let queue = writes[entry.id], queue.pending.contains(where: { $0.field == .content }) else { return nil }
        return queue.projected.content
    }

    func reset() { writes.removeAll() }

    func enqueue(_ change: Change, for base: Entry, persist: @escaping @MainActor () async -> Bool,
                 publish: @escaping @MainActor (Update) -> Void) -> Task<Bool, Never> {
        let queue = writes[base.id] ?? Writes(base)
        writes[base.id] = queue
        if !queue.pending.contains(where: { $0.field == change.field }) {
            queue.confirmed = Update(field: change.field, entry: base).applying(to: queue.confirmed)
        }
        queue.pending.append(change)
        func render() {
            let update = Update(field: change.field, entry: queue.projected)
            publish(update)
            updates.send(update)
        }
        render()
        let previous = queue.tail
        let task = Task {
            _ = await previous?.value
            guard writes[base.id] === queue else { return false }
            let accepted = await persist()
            guard writes[base.id] === queue else { return false }
            if accepted { queue.confirmed = change.applying(to: queue.confirmed) }
            queue.pending.removeFirst()
            render()
            if queue.pending.isEmpty { writes.removeValue(forKey: base.id) }
            return accepted
        }
        queue.tail = task
        return task
    }

    /// Keep fields touched during this page request, including writes already
    /// pending when it started. Other fields still come from the server page.
    func protectPage() -> (Entry) -> Entry {
        var patches: [UUID: [Field: Update]] = [:]
        for (id, queue) in writes {
            let projected = queue.projected
            for field in Set(queue.pending.map(\.field)) {
                patches[id, default: [:]][field] = Update(field: field, entry: projected)
            }
        }
        let subscription = updates.sink { change in
            patches[change.entry.id, default: [:]][change.field] = change
        }
        return { entry in
            withExtendedLifetime(subscription) {
                guard let fields = patches[entry.id] else { return entry }
                return fields.values.reduce(entry) { $1.applying(to: $0) }
            }
        }
    }
}
