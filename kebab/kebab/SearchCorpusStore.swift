import Foundation
import Combine
import Supabase

/// App-lived local mirror of the user's full committed corpus (roots +
/// comments + collection memberships) — the durable retrieval layer Search
/// runs on. Serves the cached snapshot instantly (offline included) and
/// revalidates quietly whenever Search is looking; mutations mark it stale
/// through the same hooks the warm feed stores already use.
@MainActor
final class SearchCorpusStore: ObservableObject {

    /// Bumped after every engine index update; the search workspace
    /// re-evaluates the active query when it changes.
    @Published private(set) var revision: Int = 0

    private(set) var engine = SearchEngine()
    @Published private(set) var hasSnapshot = false
    @Published private(set) var refreshFailed = false
    let withdrawn = PassthroughSubject<Set<UUID>, Never>()
    private let entryWrites: EntryMutationQueue?
    private var mutationRevision = 0
    private var deleting: Set<UUID> = []
    private var resumeAfterDeletion = false

    private(set) var entries: [Entry] = []
    private(set) var membership: [UUID: UUID] = [:]
    private var entryById: [UUID: Entry] = [:]
    /// Comment counts for `feedEntry`, rebuilt lazily after the mirror changes.
    private var cachedThreadActivity: ThreadActivity?

    /// Committed-but-unsynced outbox entries; they are real content the user
    /// finished, so they are searchable immediately. Set by MainAppView.
    var pendingProvider: (() -> [Entry])?
    /// Collection id → name, resolved from the warm collections model.
    var collectionNamesProvider: (() -> [UUID: String])?
    var collectionParentsProvider: (() -> [UUID: UUID])?
    var viewerNameProvider: (() -> String?)?
    var isInUse = false
    private var rosters: [UUID: [EntryIdentity.Person]] = [:]
    private var rosterTask: Task<Void, Never>?
    private var rosterGeneration = UUID()

    private let supabase: SupabaseClient
    private let multiplayerEnabled: Bool
    private var userId: UUID?
    var confirmsEmptyArchive: Bool {
        hasSnapshot && !isStale && isOnline && !refreshFailed && hasActiveAccount && indexedEntries().isEmpty
    }

    private var isStale = true
    private var refreshGeneration = UUID()
    private var isRefreshing = false
    private var isBackgrounded = false
    private var isOnline = true
    private var lastRefreshAt: Date?
    /// Quiet revalidation cadence when nothing marked the corpus stale.
    private static let refreshInterval: TimeInterval = 300
    /// Rows per corpus request. The mirror must be COMPLETE — Search accuracy
    /// and first-frame thread geometry both depend on it — so the fetch pages
    /// explicitly instead of issuing one unbounded request whose size a
    /// server-side `db-max-rows` could silently clip. Each request stays well
    /// under any realistic cap.
    private static let corpusPageSize = 250
    /// Backstop so a misbehaving server can never spin the paging loop.
    private static let corpusMaxPages = 2_000

    /// In-flight cached-snapshot load (startup decode happens off-main).
    /// Refresh awaits it so Search never treats a still-loading corpus as
    /// empty truth.
    private var cacheLoad: Task<Void, Never>?
    /// Debounce for disk persistence: a burst of mutations writes once.
    private var persistDebounce: Task<Void, Never>?
    /// Strictly ordered writer chain: overlapping writes can never land
    /// out of order, so the latest snapshot always wins on disk.
    private var persistChain: Task<Void, Never> = Task {}
    /// Coalesce for whole-index rebuilds: N rapid corpus changes (outbox
    /// drain on reconnect, delete fan-outs) produce one engine update.
    private var indexPush: Task<Void, Never>?

    private nonisolated struct DiskSnapshot: Codable {
        let entries: [Entry]
        let membership: [UUID: UUID]
    }

    var hasCurrentSnapshot: Bool { lastRefreshAt != nil }
    var hasActiveAccount: Bool { userId != nil && userId == supabase.auth.currentSession?.user.id }

    private var cacheKey: String {
        "searchCorpus_\(userId?.uuidString ?? "anonymous")"
    }

    init(supabase: SupabaseClient, entryWrites: EntryMutationQueue? = nil, multiplayerEnabled: Bool = false) {
        self.entryWrites = entryWrites
        self.supabase = supabase
        self.multiplayerEnabled = multiplayerEnabled
    }

    func configure(userId: UUID) {
        guard self.userId != userId else { return }
        cacheLoad?.cancel()
        indexPush?.cancel()
        persistDebounce?.cancel()
        rosterTask?.cancel()
        rosterTask = nil
        rosterGeneration = UUID()
        rosters = [:]
        entries = []
        entryById = [:]
        membership = [:]
        cachedThreadActivity = nil
        deleting.removeAll()
        resumeAfterDeletion = false
        engine = SearchEngine()
        hasSnapshot = false
        refreshFailed = false
        self.userId = userId
        refreshGeneration = UUID()
        isRefreshing = false
        lastRefreshAt = nil
        revision += 1
        isStale = true
        // The whole-corpus snapshot decodes off-main; adoption hops back to
        // the main actor when it's ready. Launch never blocks on this.
        let key = cacheKey
        let generation = refreshGeneration
        let revision = mutationRevision
        cacheLoad = Task { [weak self] in
            let cached = await Task.detached(priority: .userInitiated) {
                LocalStore.load(DiskSnapshot.self, from: key)
            }.value
            guard let self, let cached, self.refreshGeneration == generation, self.mutationRevision == revision else { return }
            // Network truth may have landed first; disk never clobbers it.
            if self.entries.isEmpty, self.hasActiveAccount {
                self.hasSnapshot = true
                let owned = cached.entries.filter { $0.user_id == userId && $0.share_context_id == nil }
                let ids = Set(owned.map(\.id))
                self.adopt(entries: owned, membership: cached.membership.filter { ids.contains($0.key) }, persist: false)
            }
        }
    }

    // MARK: - Staleness

    /// Something changed (comment sent, entry moved, edit landed elsewhere):
    /// the next refresh opportunity refetches.
    func markStale() {
        mutationRevision += 1
        isStale = true
    }

    /// Refreshes when stale or quietly overdue. Serves current truth for
    /// Search — called whenever the Search surface (re)appears.
    func refreshIfNeeded() async {
        // The cached corpus must finish adopting first — otherwise a refresh
        // could compare against (and briefly present) an empty mirror.
        let generation = refreshGeneration
        await cacheLoad?.value
        guard generation == refreshGeneration, let userId, hasActiveAccount,
              !isRefreshing, !isBackgrounded, isOnline else { return }
        let overdue = lastRefreshAt.map {
            Date().timeIntervalSince($0) > Self.refreshInterval
        } ?? true
        guard isStale || overdue else { requestRosters(); return }
        refreshFailed = false
        isRefreshing = true
        defer {
            if generation == refreshGeneration { isRefreshing = false }
        }

        while !Task.isCancelled {
            guard !isBackgrounded, isOnline else { return }
            if !deleting.isEmpty {
                resumeAfterDeletion = true
                return
            }
            let revision = mutationRevision
            let protect = entryWrites?.protectPage()
            do {
                // UUID cursors survive inserts and deletes before the current page.
                async let fetchedEntries: [Entry] = fetchAllPages(generation: generation, key: \.id) { cursor in
                    if multiplayerEnabled {
                        return try await supabase.rpc("multiplayer_search_page_118",
                            params: CorpusPage(before: cursor, limit: Self.corpusPageSize)).execute().value
                    }
                    let query = supabase.from("entries")
                        .select("id,user_id,parent_id,root_id,depth,content,created_at,pinned_at,is_content_hidden,resurface_count,fire_count,attachments")
                        .eq("user_id", value: userId)
                    if let cursor { _ = query.lt("id", value: cursor) }
                    return try await query.order("id", ascending: false).limit(Self.corpusPageSize).execute().value
                }
                async let fetchedMemberships: [MembershipRow]? = try? fetchAllPages(generation: generation, key: \.entry_id) { cursor in
                    let query = supabase.from("collection_entries").select("entry_id,collection_id")
                    if let cursor { _ = query.lt("entry_id", value: cursor) }
                    return try await query.order("entry_id", ascending: false).limit(Self.corpusPageSize).execute().value
                }

                let (rows, memberships) = try await (fetchedEntries, fetchedMemberships)
                guard generation == refreshGeneration, hasActiveAccount,
                      !isBackgrounded, isOnline, !Task.isCancelled else { return }
                if revision != mutationRevision { continue }
                let freshEntries = rows.map { protect?($0) ?? $0 }.sorted {
                    if $0.created_at == $1.created_at { return $0.id.uuidString > $1.id.uuidString }
                    return $0.created_at > $1.created_at
                }
                let membershipMap = memberships.map { rows in
                    Dictionary(rows.map { ($0.entry_id, $0.collection_id) }, uniquingKeysWith: { first, _ in first })
                } ?? membership
                // No-op refresh short-circuit: a structurally identical corpus is
                // not re-adopted — no repersist of the same snapshot, no revision
                // bump, no whole-index rebuild just because a refresh ran.
                if !hasSnapshot || freshEntries != entries || membershipMap != membership {
                    adopt(entries: freshEntries, membership: membershipMap, persist: true)
                }
                hasSnapshot = true
                refreshFailed = memberships == nil
                isStale = refreshFailed
                lastRefreshAt = Date()
                requestRosters()
                return
            } catch {
                if generation == refreshGeneration, userId == supabase.auth.currentSession?.user.id, !Task.isCancelled {
                    // Access can change while the device is away. Keep committed
                    // private drafts and history available without persisting shared data.
                    withdrawShared()
                    refreshFailed = true
                }
                return
            }
        }
    }

    private func fetchAllPages<T: Decodable & Sendable>(
        generation: UUID, key: KeyPath<T, UUID>,
        _ page: (_ before: UUID?) async throws -> [T]
    ) async throws -> [T] {
        var all: [T] = []
        var cursor: UUID?
        for _ in 0..<Self.corpusMaxPages {
            guard generation == refreshGeneration else { throw CancellationError() }
            let rows = try await page(cursor)
            guard let last = rows.last else { return all }
            let next = last[keyPath: key]
            if let cursor, next.uuidString >= cursor.uuidString { throw URLError(.cannotParseResponse) }
            all.append(contentsOf: rows)
            cursor = next
        }
        throw URLError(.dataLengthExceedsMaximum)
    }

    // MARK: - Immediate local truth

    /// A confirmed delete: the thought (or comment subtree) leaves the corpus
    /// now, without waiting for a refetch.
    func finishDeletion(id: UUID) {
        deleting.remove(id)
        markStale()
        if deleting.isEmpty, resumeAfterDeletion {
            resumeAfterDeletion = false
            Task { await refreshIfNeeded() }
        }
    }

    func invalidateSharedThread(_ rootID: UUID) -> [Entry] {
        let removed = entries.filter { $0.id == rootID || $0.root_id == rootID }
        let ids = Set(removed.map(\.id))
        rosters[rootID] = nil
        resetRosterRead()
        adopt(entries: entries.filter { !ids.contains($0.id) },
              membership: membership.filter { !ids.contains($0.key) }, persist: true)
        markStale()
        return removed
    }

    /// Immediately cut shared projection from the active search session when
    /// the app can no longer prove current authorization.
    func sceneChanged(isBackgrounded: Bool) {
        guard self.isBackgrounded != isBackgrounded else { return }
        self.isBackgrounded = isBackgrounded
        if isBackgrounded { withdrawShared() }
    }

    func connectivityChanged(isOnline: Bool) {
        guard self.isOnline != isOnline else { return }
        self.isOnline = isOnline
        if !isOnline {
            withdrawShared()
            refreshFailed = true
        }
    }

    private func withdrawShared() {
        resetRosterRead()
        rosters = [:]
        if entries.contains(where: { $0.share_context_id != nil }) {
            let owned = entries.filter { $0.share_context_id == nil }
            let ids = Set(owned.map(\.id))
            adopt(entries: owned, membership: membership.filter { ids.contains($0.key) }, persist: false)
        }
        markStale()
    }

    func invalidateRosters() {
        resetRosterRead()
        rosters = [:]
        pushToEngine()
        requestRosters()
    }

    private func resetRosterRead() {
        rosterGeneration = UUID()
        rosterTask?.cancel()
        rosterTask = nil
    }

    private func requestRosters() {
        guard multiplayerEnabled, hasActiveAccount, isOnline, !isBackgrounded, rosterTask == nil else { return }
        let ids = entries.filter {
            $0.parent_id == nil && $0.share_context_id != nil && !$0.isContentHidden && rosters[$0.id] == nil
        }.map(\.id)
        guard !ids.isEmpty else { return }
        let epoch = rosterGeneration
        let repository = MultiplayerRepository(supabase: supabase)
        rosterTask = Task { [weak self] in
            var loaded: [UUID: [EntryIdentity.Person]] = [:]
            for offset in stride(from: 0, to: ids.count, by: 4) {
                guard !Task.isCancelled, self?.hasActiveAccount == true else { return }
                await withTaskGroup(of: (UUID, [EntryIdentity.Person]?).self) { group in
                    for id in ids.dropFirst(offset).prefix(4) {
                        group.addTask { @MainActor in (id, try? await repository.participants(for: id)) }
                    }
                    for await (id, people) in group { loaded[id] = people }
                }
            }
            guard let self, epoch == rosterGeneration, hasActiveAccount, !Task.isCancelled else { return }
            rosterTask = nil
            let active = loaded.filter { canPresent(entryID: $0.key, rootID: $0.key) }
            if !active.isEmpty {
                rosters.merge(active, uniquingKeysWith: { _, fresh in fresh })
                pushToEngine()
            }
        }
    }

    var searchablePeople: [SearchPerson] {
        guard hasActiveAccount else { return [] }
        var people: [UUID: String] = [:]
        if let userId, let name = viewerNameProvider?(), !name.isEmpty { people[userId] = name }
        for entry in indexedEntries() {
            if let author = entry.identity?.author { people[entry.user_id] = author.name }
        }
        for person in rosters.values.joined() {
            if let id = person.person_id { people[id] = person.name }
        }
        return people.map { SearchPerson(id: $0.key, name: $0.value) }.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func canPresent(entryID: UUID, rootID: UUID) -> Bool {
        guard hasActiveAccount, !deleting.contains(entryID), !deleting.contains(rootID),
              let row = indexedEntry(id: entryID), let root = indexedEntry(id: rootID),
              root.parent_id == nil, (row.root_id ?? row.id) == rootID,
              row.share_context_id == root.share_context_id else { return false }
        return !row.isTombstone && !root.isTombstone && !row.isContentHidden && !root.isContentHidden
    }

    func removeEntry(id: UUID) {
        deleting.insert(id)
        guard entryById[id] != nil else { return }
        var doomed: Set<UUID> = [id]
        var changed = true
        while changed {
            changed = false
            for entry in entries {
                if let parent = entry.parent_id,
                   doomed.contains(parent), !doomed.contains(entry.id) {
                    doomed.insert(entry.id)
                    changed = true
                }
            }
        }
        adopt(
            entries: entries.filter { !doomed.contains($0.id) },
            membership: membership.filter { !doomed.contains($0.key) },
            persist: true
        )
        markStale()
    }

    /// An in-place patch or a newly promoted row, already reflected in the
    /// feed model: mirror it without a refetch.
    func updateMembership(entryId: UUID, collectionId: UUID?) {
        mutationRevision += 1
        membership[entryId] = collectionId
        schedulePersist()
        pushToEngine()
    }

    func upsert(_ entry: Entry) {
        if entry.isTombstone {
            removeEntry(id: entry.id)
            finishDeletion(id: entry.id)
            return
        }
        if let context = entry.share_context_id {
            // A feed event can turn a private root into a shared context.
            // Only refresh may establish visibility for a previously unknown context.
            guard entries.contains(where: { $0.share_context_id == context }) else {
                if entryById[entry.id] != nil {
                    _ = invalidateSharedThread(entry.root_id ?? entry.id)
                } else {
                    markStale()
                }
                return
            }
        }
        mutationRevision += 1
        if entryById[entry.id] != nil {
            adopt(
                entries: entries.map { $0.id == entry.id ? entry : $0 },
                membership: membership,
                persist: true
            )
        } else {
            adopt(entries: [entry] + entries, membership: membership, persist: true)
        }
    }

    /// An in-place patch to a row already mirrored; anything else is ignored.
    func patch(_ entry: Entry) {
        guard entryById[entry.id] != nil else { return }
        upsert(entry)
    }

    /// Pending outbox content changed (created or discarded): rebuild the
    /// index from the current mirror + pending, no network involved.
    func rebuildIndex() {
        pushToEngine()
    }

    // MARK: - Lookups (exact-context restoration)

    func entry(id: UUID) -> Entry? {
        entryById[id]
    }

    func rootEntry(of id: UUID) -> Entry? {
        guard let entry = entryById[id] else { return nil }
        guard let rootId = entry.root_id, entry.parent_id != nil else { return entry }
        return entryById[rootId]
    }

    /// `entry(id:)` that also finds pending outbox entries — for surfaces
    /// built over `indexedEntries()`.
    func indexedEntry(id: UUID) -> Entry? {
        entryById[id] ?? pendingProvider?().first { $0.id == id }
    }

    /// A root as the feed would render it. The corpus fetch carries neither
    /// comment counts nor collection breadcrumbs, so those derive from the
    /// mirror; pending entries already carry their own.
    func feedEntry(id: UUID, collectionInfo: ((UUID) -> CollectionDisplayInfo?)?) -> Entry? {
        guard let entry = indexedEntry(id: id) else { return nil }
        guard !entry.isPending else { return entry }
        let collectionId = membership[id]
        return Self.feedRepresentation(
            of: entry,
            commentCount: threadActivity.descendants(of: id),
            collectionId: collectionId,
            collection: collectionId.flatMap { collectionInfo?($0) }
        )
    }

    static func feedRepresentation(
        of entry: Entry,
        commentCount: Int,
        collectionId: UUID?,
        collection: CollectionDisplayInfo?
    ) -> Entry {
        entry
            .withCommentCount(commentCount)
            .withCollection(
                id: collectionId,
                name: collection?.name,
                parentId: collection?.parentId,
                parentName: collection?.parentName
            )
    }

    private var threadActivity: ThreadActivity {
        if let cachedThreadActivity { return cachedThreadActivity }
        let activity = ThreadActivity(entries: entries)
        cachedThreadActivity = activity
        return activity
    }

    /// The mirror plus pending outbox entries — exactly what the engine
    /// indexes, and what the Explore lenses compute over.
    func indexedEntries() -> [Entry] {
        guard hasActiveAccount else { return [] }
        return Self.searchableEntries(committed: entries, pending: pendingProvider?() ?? [], owner: userId)
    }

    nonisolated static func searchableEntries(committed: [Entry], pending: [Entry], owner: UUID?) -> [Entry] {
        guard let owner else { return [] }
        let merged = committed.filter { $0.share_context_id != nil || $0.user_id == owner }
        var ids = Set(merged.map(\.id))
        let rows = merged + pending.filter { $0.user_id == owner && $0.share_context_id == nil && ids.insert($0.id).inserted }
        let visibleRoots = Set(rows.filter { $0.parent_id == nil && !$0.isTombstone && !$0.isContentHidden }.map(\.id))
        return rows.filter { entry in
            !entry.isContentHidden && !entry.isTombstone
                && (entry.parent_id == nil || entry.root_id.map { visibleRoots.contains($0) } == true)
        }
    }

    func containsRoot(_ id: UUID) -> Bool {
        if let entry = entryById[id] { return entry.parent_id == nil }
        return false
    }

    /// Every comment in a thread, from the mirror — the offline substitute
    /// for a failed `fetchComments` (same shape: comments only, no root).
    func threadComments(rootId: UUID) -> [Entry] {
        entries.filter { $0.root_id == rootId && $0.parent_id != nil }
    }

    // MARK: - Internals

    private func adopt(entries newEntries: [Entry], membership newMembership: [UUID: UUID], persist: Bool) {
        // Surfaces rendering rows from the mirror (lens lists) update in the
        // same beat; `revision` only follows the debounced index rebuild.
        objectWillChange.send()
        let before = entryById
        var seen: Set<UUID> = []
        entries = newEntries.filter {
            ($0.share_context_id != nil || $0.user_id == userId) && !$0.isTombstone && seen.insert($0.id).inserted
        }
        membership = newMembership
        entryById = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        rosters = rosters.filter { entryById[$0.key]?.share_context_id != nil }
        cachedThreadActivity = nil
        let ids = Set(before.compactMap { id, row -> UUID? in
            guard let next = entryById[id] else { return id }
            return next.isContentHidden || next.share_context_id != row.share_context_id ? id : nil
        })
        if !ids.isEmpty { withdrawn.send(ids) }
        if persist {
            schedulePersist()
        }
        pushToEngine()
    }

    /// Debounced, strictly ordered, off-main persistence of the whole-corpus
    /// snapshot. A burst of mutations produces one encode+write, on a
    /// background thread; the writer chain guarantees the latest snapshot is
    /// the one that ends up on disk. A crash can lose at most the last
    /// not-yet-flushed update — the server remains authoritative.
    private func schedulePersist() {
        persistDebounce?.cancel()
        let privateEntries = entries.filter { $0.user_id == userId && $0.share_context_id == nil }
        let privateIDs = Set(privateEntries.map(\.id))
        let snapshot = DiskSnapshot(entries: privateEntries, membership: membership.filter { privateIDs.contains($0.key) })
        let key = cacheKey
        let writeGeneration = LocalStore.writeGeneration
        persistDebounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            let previous = self.persistChain
            self.persistChain = Task(priority: .utility) {
                await previous.value
                await Task.detached(priority: .utility) {
                    LocalStore.save(snapshot, as: key, generation: writeGeneration)
                }.value
            }
        }
    }

    /// Rebuilds the engine index from the current mirror plus any pending
    /// outbox entries, then bumps `revision` so an active query re-evaluates.
    /// Coalesced: closely spaced corpus changes fold into one rebuild instead
    /// of queueing N full re-tokenizations on the engine actor.
    private func pushToEngine() {
        indexPush?.cancel()
        indexPush = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }
            let snapshot = SearchCorpusSnapshot(
                entries: self.indexedEntries(),
                membership: self.membership,
                collectionNames: self.collectionNamesProvider?() ?? [:],
                collectionParents: self.collectionParentsProvider?() ?? [:],
                participants: self.rosters,
                viewerID: self.userId,
                viewerName: self.viewerNameProvider?()
            )
            let generation = self.refreshGeneration
            await self.engine.update(snapshot: snapshot)
            guard !Task.isCancelled, self.refreshGeneration == generation else { return }
            self.revision += 1
        }
    }

    private nonisolated struct CorpusPage: Encodable, Sendable {
        let p_before_id: UUID?
        let p_limit: Int

        init(before: UUID?, limit: Int) {
            p_before_id = before
            p_limit = limit
        }
    }

    private nonisolated struct MembershipRow: Decodable, Sendable {
        let entry_id: UUID
        let collection_id: UUID
    }
}
