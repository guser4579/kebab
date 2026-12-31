import Foundation
import Observation
import Supabase
import SwiftUI

nonisolated struct EntryReaction: Codable, Equatable, Identifiable, Sendable {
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
    fileprivate(set) var loading = false
    fileprivate var confirmedInSession = false
    fileprivate var watches = 0
    fileprivate var revision = 0
    let rootID: UUID
    fileprivate var mayPersist: Bool

    init(rootID: UUID, mayPersist: Bool) {
        self.rootID = rootID
        self.mayPersist = mayPersist
    }
}

@Observable @MainActor
final class EntryReactionStore {
    private struct Journal: Codable {
        let pending: [ReactionIntent]
        let recent: [String]
    }

    private struct Snapshot: Codable {
        let rootID: UUID
        let reactions: [EntryReaction]
        let recordedAt: Date
    }

    let repository: EntryReactionRepository
    private let viewer: UUID?
    private let generation = LocalStore.writeGeneration
    @ObservationIgnored private var buckets: [UUID: ReactionBucket] = [:]
    @ObservationIgnored private var snapshots: [UUID: Snapshot] = [:]
    private var pending: [ReactionIntent] = []
    private var refreshIDs: Set<UUID> = []
    private var fetchTask: Task<Void, Never>?
    private var writeTask: Task<Void, Never>?
    private var revokedRoots: Set<UUID> = []
    private var sharedRoots: Set<UUID> = []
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
            snapshots = LocalStore.load([UUID: Snapshot].self, from: Self.snapshotKey(viewer)) ?? [:]
        }
    }

    private static func key(_ viewer: UUID) -> String { "entry-reactions-127-\(viewer)" }
    private static func snapshotKey(_ viewer: UUID) -> String { "personal-reaction-snapshots-140-\(viewer)" }

    private var hasSession: Bool {
        viewer != nil && generation == LocalStore.writeGeneration
            && repository.supabase.auth.currentSession?.user.id == viewer
    }

    /// Synchronous snapshot for the first frame. This lookup does not
    /// start a request or register an observer during view construction.
    func initialChips(for entry: Entry) -> [EntryReaction] {
        guard isAvailable(entry) else { return [] }
        if let bucket = buckets[entry.id] { return bucket.chips }
        let confirmed = personalSnapshot(for: entry)?.reactions ?? []
        return pending.filter { $0.entryID == entry.id }.reduce(confirmed) { $1.applying(to: $0) }
    }

    func isAwaitingInitialResult(for entry: Entry) -> Bool {
        isAvailable(entry) && buckets[entry.id]?.confirmedInSession != true && personalSnapshot(for: entry) == nil
    }

    private func personalSnapshot(for entry: Entry) -> Snapshot? {
        guard entry.user_id == viewer, entry.share_context_id == nil,
              !sharedRoots.contains(entry.root_id ?? entry.id) else { return nil }
        let snapshot = snapshots[entry.id]
        return snapshot?.rootID == (entry.root_id ?? entry.id) ? snapshot : nil
    }

    /// A newly loaded thread publishes its comments only after their
    /// first authorized reaction result. Warm rows keep their buckets.
    func prepare(_ entries: [Entry]) async {
        let ids = entries.compactMap { entry -> UUID? in
            guard isAvailable(entry), !bucket(for: entry).confirmedInSession else { return nil }
            return entry.id
        }
        guard !ids.isEmpty else { return }
        _ = try? await ReadModelHydration.withDeadline {
            for offset in stride(from: 0, to: ids.count, by: 100) {
                guard self.hasSession, !Task.isCancelled else { return }
                await self.fetch(Array(ids.dropFirst(offset).prefix(100)))
            }
        }
    }

    func watch(_ entry: Entry) -> ReactionBucket {
        let bucket = bucket(for: entry)
        bucket.watches += 1
        if !bucket.confirmedInSession {
            bucket.loading = personalSnapshot(for: entry) == nil
            requestRefresh([entry.id])
        }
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
            bucket.loading = false
            bucket.confirmedInSession = false
        }
        let previousCount = snapshots.count
        snapshots = snapshots.filter { $0.key != id && $0.value.rootID != id }
        if snapshots.count != previousCount { persistSnapshots() }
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
        let rootID = entry.root_id ?? entry.id
        if entry.share_context_id != nil, sharedRoots.insert(rootID).inserted {
            for bucket in buckets.values where bucket.rootID == rootID { bucket.mayPersist = false }
            let count = snapshots.count
            snapshots = snapshots.filter { $0.value.rootID != rootID }
            if count != snapshots.count { persistSnapshots() }
        }
        if let existing = buckets[entry.id] { return existing }
        let bucket = ReactionBucket(rootID: rootID,
                                    mayPersist: entry.user_id == viewer && !sharedRoots.contains(rootID))
        bucket.confirmed = personalSnapshot(for: entry)?.reactions ?? []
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
            await fetch(ids)
        }
    }

    private func fetch(_ ids: [UUID]) async {
        let revisions = ids.reduce(into: [UUID: Int]()) { $0[$1] = buckets[$1]?.revision }
        let result = try? await repository.fetch(ids)
        guard hasSession, !Task.isCancelled else { return }
        let groups = result.map { Dictionary(grouping: $0, by: \.entry_id) }
        var changed = false
        for id in ids {
            guard let bucket = buckets[id], bucket.available, revisions[id] == bucket.revision else { continue }
            bucket.loading = false
            guard let groups else { continue }
            bucket.confirmed = groups[id] ?? []
            bucket.confirmedInSession = true
            changed = updateSnapshot(for: bucket, id: id) || changed
            publish(bucket, id: id)
        }
        if changed { persistSnapshots() }
    }

    private func updateSnapshot(for bucket: ReactionBucket, id: UUID) -> Bool {
        guard bucket.mayPersist else { return false }
        guard bucket.confirmed.count <= 40 else { return snapshots.removeValue(forKey: id) != nil }
        guard snapshots[id]?.reactions != bucket.confirmed else { return false }
        snapshots[id] = Snapshot(rootID: bucket.rootID, reactions: bucket.confirmed, recordedAt: .now)
        return true
    }

    private func persistSnapshots() {
        guard let viewer else { return }
        if snapshots.count > 120 {
            let mostRecent = snapshots.sorted { $0.value.recordedAt > $1.value.recordedAt }.prefix(120)
            snapshots = Dictionary(uniqueKeysWithValues: mostRecent.map { ($0.key, $0.value) })
        }
        LocalStore.save(snapshots, as: Self.snapshotKey(viewer), generation: generation,
                        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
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
                    if bucket.confirmedInSession, updateSnapshot(for: bucket, id: intent.entryID) { persistSnapshots() }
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
