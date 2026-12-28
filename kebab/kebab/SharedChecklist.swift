import Combine
import SwiftUI
import Supabase

nonisolated struct SharedChecklistState: Codable, Equatable {
    struct Item: Codable, Equatable {
        let id: UUID
        let line_index: Int
        let checked: Bool
        let revision: Int
    }

    let entry_revision: Int
    let items: [Item]
}

nonisolated struct SharedChecklistChange: Codable, Equatable {
    let p_entry_id: UUID
    let p_item_id: UUID
    let p_expected_revision: Int
    let p_checked: Bool
    let p_mutation_id: UUID
}

@MainActor
final class SharedChecklistStore: ObservableObject {
    private let repository: MultiplayerRepository
    private let outbox: OutboxStore
    private var userID: UUID?
    private var worker: Task<Void, Never>?

    enum RefreshError: Error { case accessEnded }

    @Published private(set) var snapshots: [UUID: SharedChecklistState] = [:]
    @Published private(set) var pending: [SharedChecklistChange] = []

    var refreshEntry: ((UUID) async throws -> Void)?
    var showNotice: ((String) -> Void)?

    init(repository: MultiplayerRepository, outbox: OutboxStore) {
        self.repository = repository
        self.outbox = outbox
    }

    func configure(userID: UUID) {
        guard self.userID != userID else { return }
        worker?.cancel()
        worker = nil
        self.userID = userID
        snapshots.removeAll()
        pending = outbox.loadChecklistChanges(owner: userID)
        drain()
    }

    func load(_ entry: Entry) async {
        guard let userID, repository.supabase.auth.currentUser?.id == userID,
              !entry.isPending, !entry.isTombstone, !entry.isContentHidden else { return }
        guard snapshots[entry.id]?.entry_revision != entry.revision else { return }
        do {
            let state = try await repository.checklist(entry.id)
            guard !Task.isCancelled, self.userID == userID,
                  repository.supabase.auth.currentUser?.id == userID else { return }
            if let state, state.entry_revision >= (snapshots[entry.id]?.entry_revision ?? 0) {
                snapshots[entry.id] = state
            } else if state == nil {
                snapshots.removeValue(forKey: entry.id)
            }
        } catch {
            // Retain the last authorized snapshot during a transport failure.
        }
    }

    func snapshot(for entry: Entry) -> SharedChecklistState? {
        guard let state = snapshots[entry.id], state.entry_revision == entry.revision else { return nil }
        return state
    }

    func toggle(_ entry: Entry, lineIndex: Int) {
        guard let userID, repository.supabase.auth.currentUser?.id == userID,
              let item = snapshot(for: entry)?.items.first(where: { $0.line_index == lineIndex }) else { return }
        let previous = pending.last { $0.p_entry_id == entry.id && $0.p_item_id == item.id }
        let change = SharedChecklistChange(
            p_entry_id: entry.id,
            p_item_id: item.id,
            p_expected_revision: previous.map { $0.p_expected_revision + 1 } ?? item.revision,
            p_checked: !(previous?.p_checked ?? item.checked),
            p_mutation_id: UUID()
        )
        do {
            try save(pending + [change], for: userID)
            drain()
        } catch {
            showNotice?("Couldn’t save the checklist change")
        }
    }

    func drain() {
        guard worker == nil, let userID, !pending.isEmpty,
              repository.supabase.auth.currentUser?.id == userID else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            await self.deliver(for: userID)
            if self.userID == userID { self.worker = nil }
        }
    }

    private func deliver(for userID: UUID) async {
        var delay = 1
        while !Task.isCancelled, self.userID == userID, repository.supabase.auth.currentUser?.id == userID,
              let change = pending.first {
            do {
                try await repository.setChecklistItem(change)
                guard !Task.isCancelled, self.userID == userID else { return }
                try await refreshEntry?(change.p_entry_id)
                guard !Task.isCancelled, self.userID == userID else { return }
                try save(pending.filter { $0.p_mutation_id != change.p_mutation_id }, for: userID)
                delay = 1
            } catch {
                guard !Task.isCancelled, self.userID == userID else { return }
                let code = (error as? PostgrestError)?.code
                if error is RefreshError || code == "PT409" || code == "42501" || code == "22023" || code == "23505" {
                    snapshots.removeValue(forKey: change.p_entry_id)
                    try? await refreshEntry?(change.p_entry_id)
                    guard !Task.isCancelled, self.userID == userID else { return }
                    do {
                        try save(pending.filter {
                            $0.p_entry_id != change.p_entry_id || $0.p_item_id != change.p_item_id
                        }, for: userID)
                        showNotice?(code == "PT409" ? "Checklist changed. Check the latest item and try again." :
                            "This checklist item is unavailable")
                        continue
                    } catch {
                        // Keep the durable record if its removal couldn't be saved.
                    }
                }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                delay = min(15, delay * 2)
            }
        }
    }

    private func save(_ changes: [SharedChecklistChange], for owner: UUID) throws {
        try outbox.saveChecklistChanges(changes, owner: owner)
        pending = changes
    }

    func displayBlocks(_ blocks: [Markup.Block], for entry: Entry) -> [Markup.Block] {
        guard let snapshot = snapshot(for: entry) else { return blocks }
        let targets = Dictionary(uniqueKeysWithValues: snapshot.items.map { ($0.line_index, $0.id) })
        let changes = pending.filter { $0.p_entry_id == entry.id }
        guard !changes.isEmpty else { return blocks }
        return blocks.map { block in
            guard case let .item(id, index, level, .checklist, text) = block,
                  let target = targets[index], let change = changes.last(where: { $0.p_item_id == target }) else { return block }
            return .item(id: id, lineIndex: index, level: level, kind: .checklist(checked: change.p_checked), content: text)
        }
    }
}

struct SharedChecklistBlocks: View {
    let entry: Entry
    let blocks: [Markup.Block]
    var hitArea: MarkupBlocksView.ChecklistHitArea = .fullRow
    @ObservedObject var store: SharedChecklistStore

    var body: some View {
        MarkupBlocksView(
            blocks: store.displayBlocks(blocks, for: entry),
            checklistHitArea: hitArea,
            allowsChecklistToggle: store.snapshot(for: entry) != nil,
            onToggleChecklistItem: { store.toggle(entry, lineIndex: $0) }
        )
        .task(id: store.snapshot(for: entry) == nil ? entry.revision : nil) {
            await store.load(entry)
        }
    }
}

struct FormattedCommentBody: View {
    let entry: Entry
    let maskedText: String
    let feedViewModel: FeedViewModel?

    var body: some View {
        if !entry.isContentHidden, MarkupCache.document(entry.content).hasLists {
            let blocks = MarkupCache.document(entry.content).blocks
            VStack(alignment: .leading, spacing: 0) {
                if entry.share_context_id != nil, let store = feedViewModel?.sharedChecklist {
                    SharedChecklistBlocks(entry: entry, blocks: blocks, hitArea: .label, store: store)
                } else {
                    MarkupBlocksView(
                        blocks: blocks,
                        checklistHitArea: .label,
                        allowsChecklistToggle: !entry.isPending && entry.user_id == feedViewModel?.currentUserId,
                        onToggleChecklistItem: { feedViewModel?.toggleChecklistItem(entry: entry, lineIndex: $0) }
                    )
                }
                CommentLinkText(text: maskedText, showsBody: false)
            }
        } else {
            CommentLinkText(text: maskedText, usesFormatting: !entry.isContentHidden)
        }
    }
}
