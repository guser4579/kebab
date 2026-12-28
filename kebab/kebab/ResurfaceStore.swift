import Combine
import Foundation
import Supabase

nonisolated struct PendingResurface: Codable, Equatable {
    let entryID: UUID
    let mutationID: UUID
    let visibleCount: Int
}

@MainActor
final class ResurfaceStore: ObservableObject {
    private let repository: MultiplayerRepository
    private let outbox: OutboxStore
    private var owner: UUID?
    private var worker: Task<Void, Never>?
    @Published private(set) var pending: [PendingResurface] = []
    @Published private var confirmed: [UUID: Int] = [:]

    var onCommit: ((UUID) -> Void)?
    var showNotice: ((String) -> Void)?

    init(repository: MultiplayerRepository, outbox: OutboxStore) {
        self.repository = repository
        self.outbox = outbox
    }

    func configure(owner: UUID) {
        guard self.owner != owner else { return }
        worker?.cancel()
        worker = nil
        self.owner = owner
        confirmed.removeAll()
        pending = outbox.loadResurfaces(owner: owner)
        drain()
    }

    func count(for entry: Entry) -> Int {
        let base = entry.viewer_resurface_count ?? (entry.user_id == owner ? entry.resurface_count : 0)
        let queued = pending.last(where: { $0.entryID == entry.id })?.visibleCount ?? 0
        return max(base, confirmed[entry.id, default: 0], queued)
    }

    @discardableResult
    func enqueue(_ entry: Entry) -> Bool {
        guard let owner, repository.supabase.auth.currentUser?.id == owner else { return false }
        let action = PendingResurface(entryID: entry.id, mutationID: UUID(), visibleCount: count(for: entry) + 1)
        do {
            try save(pending + [action], owner: owner)
            drain()
            return true
        } catch {
            showNotice?("Couldn’t save the resurface")
            return false
        }
    }

    func drain() {
        guard worker == nil, let owner, !pending.isEmpty,
              repository.supabase.auth.currentUser?.id == owner else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            await self.deliver(owner: owner)
            if self.owner == owner { self.worker = nil }
        }
    }

    private func deliver(owner: UUID) async {
        var delay = 1
        while !Task.isCancelled, self.owner == owner, repository.supabase.auth.currentUser?.id == owner,
              let action = pending.first {
            do {
                let current = try await repository.resurface(action.entryID, mutationID: action.mutationID)
                guard !Task.isCancelled, self.owner == owner, repository.supabase.auth.currentUser?.id == owner else { return }
                confirmed[action.entryID] = max(current, confirmed[action.entryID, default: 0])
                try save(pending.filter { $0.mutationID != action.mutationID }, owner: owner)
                onCommit?(action.entryID)
                delay = 1
            } catch {
                guard !Task.isCancelled, self.owner == owner else { return }
                let code = (error as? PostgrestError)?.code
                if code == "42501" || code == "23505" {
                    do {
                        try save(pending.filter { $0.entryID != action.entryID }, owner: owner)
                        showNotice?("This entry couldn’t be resurfaced")
                        continue
                    } catch {
                        // The mutation stays queued until removal is durable.
                    }
                }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                delay = min(15, delay * 2)
            }
        }
    }

    private func save(_ actions: [PendingResurface], owner: UUID) throws {
        try outbox.saveResurfaces(actions, owner: owner)
        pending = actions
    }
}
