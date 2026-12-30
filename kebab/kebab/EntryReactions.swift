import Foundation
import Observation
import Supabase
import SwiftUI

nonisolated struct EntryReaction: Decodable, Equatable, Identifiable, Sendable {
    let entry_id: UUID
    let emoji: String
    var count: Int
    var selected: Bool
    let first_added_at: Date
    var id: String { emoji }
}

nonisolated struct ReactionIntent: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    let entryID: UUID
    let rootID: UUID
    let emoji: String
    let active: Bool
    var date = Date()

    func applying(to reactions: [EntryReaction]) -> [EntryReaction] {
        var result = reactions
        if let index = result.firstIndex(where: { $0.emoji == emoji }) {
            let previous = result[index]
            guard previous.selected != active else { return reactions }
            result[index].count += active ? 1 : -1
            result[index].selected = active
            if result[index].count <= 0 { result.remove(at: index) }
        } else if active {
            result.append(.init(entry_id: entryID, emoji: emoji, count: 1, selected: true, first_added_at: date))
        }
        return result
    }
}

struct EntryReactionRepository {
    let supabase: SupabaseClient

    func fetch(_ ids: [UUID]) async throws -> [EntryReaction] {
        try await supabase.rpc("entry_reactions_127", params: ["p_entry_ids": ids]).execute().value
    }

    func people(entryID: UUID, emoji: String) async throws -> [EntryIdentity.Person] {
        try await supabase.rpc("entry_reaction_people_127", params: [
            "p_entry_id": entryID.uuidString, "p_emoji": emoji
        ]).execute().value
    }

    func send(_ intent: ReactionIntent, viewer: UUID) async throws {
        nonisolated struct Params: Encodable, Sendable {
            let p_entry_id: UUID
            let p_emoji: String
            let p_active: Bool
            let p_mutation_id: UUID
            let p_expected_user: UUID
        }
        _ = try await supabase.rpc("set_entry_reaction_127", params: Params(
            p_entry_id: intent.entryID, p_emoji: intent.emoji, p_active: intent.active, p_mutation_id: intent.id, p_expected_user: viewer
        )).execute()
    }
}

@Observable @MainActor
final class ReactionBucket {
    fileprivate var confirmed: [EntryReaction] = []
    fileprivate(set) var chips: [EntryReaction] = []
    fileprivate(set) var available = true
    fileprivate var watches = 0
    fileprivate var revision = 0
    let rootID: UUID

    init(rootID: UUID) { self.rootID = rootID }
}

@Observable @MainActor
final class EntryReactionStore {
    private struct Journal: Codable {
        let pending: [ReactionIntent]
        let recent: [String]
    }

    let repository: EntryReactionRepository
    private let viewer: UUID?
    private let generation = LocalStore.writeGeneration
    private var buckets: [UUID: ReactionBucket] = [:]
    private var pending: [ReactionIntent] = []
    private var refreshIDs: Set<UUID> = []
    private var fetchTask: Task<Void, Never>?
    private var writeTask: Task<Void, Never>?
    private var revokedRoots: Set<UUID> = []
    private var realtimeConnected = false
    private(set) var recent: [String] = []
    var onError: ((String) -> Void)?

    init(supabase: SupabaseClient, viewer: UUID?) {
        self.repository = EntryReactionRepository(supabase: supabase)
        self.viewer = viewer
        if let viewer {
            let journal = LocalStore.load(Journal.self, from: Self.key(viewer))
            pending = journal?.pending ?? []
            recent = journal?.recent ?? []
        }
    }

    private static func key(_ viewer: UUID) -> String { "entry-reactions-127-\(viewer)" }
    private var hasSession: Bool {
        viewer != nil && repository.supabase.auth.currentSession?.user.id == viewer
    }

    func watch(_ entry: Entry) -> ReactionBucket {
        let bucket = bucket(for: entry)
        bucket.watches += 1
        requestRefresh([entry.id])
        return bucket
    }

    func unwatch(_ id: UUID) {
        if let bucket = buckets[id] { bucket.watches = max(0, bucket.watches - 1) }
    }

    func refreshVisible() {
        requestRefresh(buckets.compactMap { id, bucket in bucket.watches > 0 ? id : nil })
        drain()
    }

    func reconcile() {
        if realtimeConnected { drain() }
        else { refreshVisible() }
    }

    func updateConnection(_ connected: Bool) {
        guard connected != realtimeConnected else { return }
        realtimeConnected = connected
        if connected { refreshVisible() }
    }

    func receiveSignal(for id: UUID) {
        if buckets[id] != nil { requestRefresh([id]) }
    }

    func evict(root id: UUID) {
        revokedRoots.insert(id)
        let affected = buckets.filter { $0.key == id || $0.value.rootID == id }
        for (_, bucket) in affected {
            bucket.available = false
            bucket.revision += 1
            bucket.confirmed = []
            bucket.chips = []
        }
        pending.removeAll { $0.rootID == id || $0.entryID == id }
        _ = persist(pending, recent: recent)
    }

    func allowAgain(root id: UUID) {
        guard revokedRoots.remove(id) != nil else { return }
        for (entry, bucket) in buckets where bucket.rootID == id {
            bucket.available = true
            requestRefresh([entry])
        }
    }

    func isAvailable(_ entry: Entry) -> Bool {
        hasSession && !entry.isPending && !entry.isTombstone && !entry.isContentHidden
            && !revokedRoots.contains(entry.root_id ?? entry.id) && buckets[entry.id]?.available != false
    }

    func toggle(_ emoji: String, for entry: Entry, addOnly: Bool = false) {
        guard isAvailable(entry) else { return }
        let bucket = bucket(for: entry)
        let wasSelected = bucket.chips.contains { $0.emoji == emoji && $0.selected }
        guard !wasSelected || !addOnly else { return }
        let intent = ReactionIntent(entryID: entry.id, rootID: bucket.rootID, emoji: emoji, active: !wasSelected)
        let next = pending + [intent]
        let updatedRecent = intent.active ? Array(([emoji] + recent.filter { $0 != emoji }).prefix(6)) : recent
        guard persist(next, recent: updatedRecent) else {
            onError?("Couldn’t save this reaction on this device.")
            return
        }
        pending = next
        recent = updatedRecent
        bucket.revision += 1
        publish(bucket, id: entry.id)
        drain()
    }

    func drain() {
        guard writeTask == nil, hasSession, !pending.isEmpty else { return }
        writeTask = Task { [weak self] in await self?.flush() }
    }

    private func bucket(for entry: Entry) -> ReactionBucket {
        if let existing = buckets[entry.id] { return existing }
        let bucket = ReactionBucket(rootID: entry.root_id ?? entry.id)
        bucket.available = !revokedRoots.contains(bucket.rootID)
        buckets[entry.id] = bucket
        publish(bucket, id: entry.id)
        return bucket
    }

    private func publish(_ bucket: ReactionBucket, id: UUID) {
        let next = bucket.available ? pending.filter { $0.entryID == id }.reduce(bucket.confirmed) { $1.applying(to: $0) } : []
        if next != bucket.chips { bucket.chips = next }
    }

    private func persist(_ intents: [ReactionIntent], recent: [String]) -> Bool {
        guard let viewer else { return false }
        return LocalStore.save(Journal(pending: intents, recent: recent), as: Self.key(viewer),
                               generation: generation, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func requestRefresh(_ ids: [UUID]) {
        refreshIDs.formUnion(ids)
        guard fetchTask == nil, hasSession, !refreshIDs.isEmpty else { return }
        fetchTask = Task { [weak self] in
            // Coalesce the rows that mount in one feed layout pass.
            try? await Task.sleep(for: .milliseconds(24))
            await self?.fetchPending()
        }
    }

    private func fetchPending() async {
        defer { fetchTask = nil }
        while hasSession, !refreshIDs.isEmpty, !Task.isCancelled {
            let ids = Array(refreshIDs.prefix(100))
            refreshIDs.subtract(ids)
            let revisions = ids.reduce(into: [UUID: Int]()) { $0[$1] = buckets[$1]?.revision }
            guard let result = try? await repository.fetch(ids), hasSession else { continue }
            let groups = Dictionary(grouping: result, by: \.entry_id)
            for id in ids {
                guard let bucket = buckets[id], bucket.available, revisions[id] == bucket.revision else { continue }
                bucket.confirmed = groups[id] ?? []
                publish(bucket, id: id)
            }
        }
    }

    private func flush() async {
        defer { writeTask = nil }
        while hasSession, !Task.isCancelled, let viewer, let intent = pending.first {
            var sent = true
            do { try await repository.send(intent, viewer: viewer) }
            catch {
                let code = (error as? PostgrestError)?.code
                guard code == "PT404" || code == "22023" || code == "42501" else { return }
                sent = false
                if code != "22023" { evict(root: intent.rootID) }
                onError?("This reaction couldn’t be saved.")
            }
            guard hasSession else { return }
            let remaining = pending.filter { $0.id != intent.id }
            guard persist(remaining, recent: recent) else { return }
            pending = remaining
            if let bucket = buckets[intent.entryID] {
                bucket.revision += 1
                if sent, bucket.available {
                    bucket.confirmed = intent.applying(to: bucket.confirmed)
                }
                publish(bucket, id: intent.entryID)
                requestRefresh([intent.entryID])
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var entryReactions: EntryReactionStore?
}
