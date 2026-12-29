import Combine
import CryptoKit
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
    var shape_key: String? = nil

    private static let checkedMarkers = try! NSRegularExpression(pattern: #"(?m)^([ \t]*- \[)[xX](\] )"#)

    static func shapeKey(_ content: String) -> String {
        let shape = checkedMarkers.stringByReplacingMatches(
            in: content, range: NSRange(content.startIndex..., in: content), withTemplate: "$1 $2"
        )
        return SHA256.hash(data: Data(shape.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func canMerge(into entry: Entry) -> Bool {
        guard !entry.isTombstone, !entry.isContentHidden, entry_revision >= entry.revision else { return false }
        return entry_revision == entry.revision || shape_key == Self.shapeKey(entry.content)
    }

    func merging(into entry: Entry) -> Entry {
        guard canMerge(into: entry), entry_revision > entry.revision else { return entry }
        var lines = entry.content.components(separatedBy: "\n")
        for item in items where lines.indices.contains(item.line_index) {
            let index = item.line_index
            let line = Markup.parseLine(lines[index])
            guard case .checklist(let checked) = line.kind, checked != item.checked else { continue }
            let indent = String(lines[index].unicodeScalars.prefix(line.indentLength))
            lines[index] = indent + (item.checked ? Checklist.checkedMarker : Checklist.uncheckedMarker) + line.content
        }
        return entry.withContent(lines.joined(separator: "\n"), revision: entry_revision)
    }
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
    private var loading: Set<UUID> = []
    private var refreshAgain: Set<UUID> = []

    @Published private(set) var snapshots: [UUID: SharedChecklistState] = [:]
    @Published private(set) var pending: [SharedChecklistChange] = []

    let changes = PassthroughSubject<(UUID, SharedChecklistState), Never>()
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
        loading.removeAll()
        refreshAgain.removeAll()
        pending = outbox.loadChecklistChanges(owner: userID)
        drain()
    }

    func load(_ entry: Entry) async {
        guard !entry.isPending, !entry.isTombstone, !entry.isContentHidden,
              snapshot(for: entry) == nil else { return }
        await refresh(entry.id)
    }

    func receiveSignal(for id: UUID) async {
        guard snapshots[id] != nil || loading.contains(id) else { return }
        await refresh(id, followingSignal: true)
    }

    private func refresh(_ id: UUID, followingSignal: Bool = false) async {
        guard let userID, repository.supabase.auth.currentUser?.id == userID else { return }
        guard loading.insert(id).inserted else {
            if followingSignal { refreshAgain.insert(id) }
            return
        }
        defer { if self.userID == userID { loading.remove(id) } }
        repeat {
            refreshAgain.remove(id)
            do {
                if let state = try await repository.checklist(id) {
                    guard !Task.isCancelled, self.userID == userID else { return }
                    accept(state, for: id)
                }
            } catch {
                // Offline reads leave the last authorized snapshot intact.
            }
        } while !Task.isCancelled && self.userID == userID && refreshAgain.contains(id)
    }

    func snapshot(for entry: Entry) -> SharedChecklistState? {
        guard let state = snapshots[entry.id], state.canMerge(into: entry) else { return nil }
        return state
    }

    private func accept(_ state: SharedChecklistState, for id: UUID) {
        guard state.entry_revision >= (snapshots[id]?.entry_revision ?? 0), snapshots[id] != state else { return }
        snapshots[id] = state
        changes.send((id, state))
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
                let state = try await repository.setChecklistItem(change)
                guard !Task.isCancelled, self.userID == userID,
                      repository.supabase.auth.currentUser?.id == userID else { return }
                accept(state, for: change.p_entry_id)
                try save(pending.filter { $0.p_mutation_id != change.p_mutation_id }, for: userID)
                delay = 1
            } catch {
                guard !Task.isCancelled, self.userID == userID else { return }
                let code = (error as? PostgrestError)?.code
                if code == "PT409" || code == "42501" || code == "22023" || code == "23505" {
                    do {
                        if code == "PT409" {
                            let current = try await repository.checklist(change.p_entry_id)
                            guard !Task.isCancelled, self.userID == userID else { return }
                            if let current { accept(current, for: change.p_entry_id) }
                            else { snapshots.removeValue(forKey: change.p_entry_id) }
                        } else if code == "42501" {
                            snapshots.removeValue(forKey: change.p_entry_id)
                        }
                        try save(pending.filter {
                            $0.p_entry_id != change.p_entry_id || $0.p_item_id != change.p_item_id
                        }, for: userID)
                        showNotice?(code == "PT409" ? "Checklist changed. Check the latest item and try again." :
                            "This checklist item is unavailable")
                        continue
                    } catch {
                        // Retain the durable change until we can confirm the
                        // replacement state and record removal locally.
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
        let targets = Dictionary(uniqueKeysWithValues: snapshot.items.map { ($0.line_index, $0) })
        let changes = pending.filter { $0.p_entry_id == entry.id }
        return blocks.map { block in
            guard case let .item(id, index, level, .checklist, text) = block,
                  let target = targets[index] else { return block }
            let checked = changes.last(where: { $0.p_item_id == target.id })?.p_checked ?? target.checked
            return .item(id: id, lineIndex: index, level: level, kind: .checklist(checked: checked), content: text)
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
        .task(id: entry.revision) {
            await store.load(entry)
        }
    }
}

struct FormattedCommentBody: View {
    let entry: Entry
    let maskedText: String
    let feedViewModel: FeedViewModel?

    var body: some View {
        if !entry.isContentHidden, !MarkupCache.document(entry.content).isPlain {
            let document = MarkupCache.document(entry.content)
            VStack(alignment: .leading, spacing: 0) {
                PostedRichBody(document: document, sourceLength: entry.content.count) { blocks in
                    if document.hasLists {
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
                    } else {
                        CommentLinkText(text: maskedText, usesFormatting: true)
                    }
                }
                if document.hasLists {
                    CommentLinkText(text: maskedText, showsBody: false, usesFormatting: true)
                }
            }
        } else {
            CommentLinkText(text: maskedText, usesFormatting: !entry.isContentHidden)
        }
    }
}
