import Foundation
import Combine
import Supabase

/// One row from `get_feed_page`. Wraps the standard Entry plus the row's
/// cursor value kept as the VERBATIM server string — the keyset cursor
/// carries microseconds, and a round-trip through a Date formatter would
/// corrupt it.
nonisolated struct FeedPageRow: Decodable {
    var entry: Entry
    let feedOrderAtRaw: String
    let meaningfulActivityAt: Date?
    let reminderResurfacedAt: Date?

    private enum RawKeys: String, CodingKey { case feed_order_at, meaningful_activity_at, reminder_resurfaced_at }

    init(entry: Entry, feedOrderAtRaw: String, meaningfulActivityAt: Date? = nil,
         reminderResurfacedAt: Date? = nil) {
        self.entry = entry
        self.feedOrderAtRaw = feedOrderAtRaw
        self.meaningfulActivityAt = meaningfulActivityAt
        self.reminderResurfacedAt = reminderResurfacedAt
    }

    init(from decoder: Decoder) throws {
        entry = try Entry(from: decoder)
        let c = try decoder.container(keyedBy: RawKeys.self)
        feedOrderAtRaw = try c.decode(String.self, forKey: .feed_order_at)
        meaningfulActivityAt = try c.decodeIfPresent(String.self, forKey: .meaningful_activity_at)
            .flatMap { try? DatabaseTimestamp.parse($0) }
        reminderResurfacedAt = try c.decodeIfPresent(String.self, forKey: .reminder_resurfaced_at)
            .flatMap { try? DatabaseTimestamp.parse($0) }
    }
}

private nonisolated struct FeedPageParams: Encodable, Sendable {
    let p_collection_id: UUID?
    let p_include_subs: Bool
    let p_limit: Int
    let p_before_order_at: String?
    let p_before_id: UUID?
}

private nonisolated struct MultiplayerPageParams: Encodable, Sendable {
    let p_limit: Int
    let p_before_order_at: String?
    let p_before_id: UUID?
}

/// Paged, stale-while-revalidate store for ONE feed scope (All, a parent
/// aggregate, or a sub-collection). Owns the canonical
/// newest-first entry array, keyset pagination into history, ID-based merge
/// reconciliation, and the pending-arrival buffer that backs the unseen-entry
/// FAB state. Knows nothing about inverted coordinates — it reasons only in
/// product terms: newest, older, live edge, arrivals.
@MainActor
final class FeedStore: ObservableObject {

    /// Loaded server entries, newest first. Never wholesale-replaced after
    /// first render — every update is an ID-based merge or append.
    @Published private(set) var entries: [Entry] = []
    /// True while the newest loaded entry is (or should be) on screen.
    /// Written by the scroll container; read by send/arrival logic.
    @Published var isAtLiveEdge: Bool = true
    @Published private(set) var hasLoadedOnce: Bool = false
    @Published private(set) var hasAuthoritativePage = false
    @Published private(set) var isLoadingOlder: Bool = false

    private(set) var hasMoreHistory: Bool = true
    @Published private var pendingArrivals: [Entry] = []  // newest first
    /// Outbox entry ids created while away — excluded from display until the
    /// user returns to the live edge (their creation still happens normally).
    @Published private(set) var heldPendingIds: Set<UUID> = []
    /// The pending prefix already shown when this scope scrolled into history.
    /// Keep its slots through confirmation, even if confirmations arrive out of order.
    private var displayedPendingIDs: [UUID] = []

    private var arrivalIDs: Set<UUID> {
        heldPendingIds.union(pendingArrivals.lazy.map(\.id))
    }

    @Published private var newArrivalIDs: Set<UUID> = []
    /// Keep previously observed IDs even after a row is removed or access changes.
    private var observedIDs: Set<UUID> = []
    private var arrivalWindowStart: Date?
    private var visibleAnchorID: UUID?

    var unseenCount: Int {
        newArrivalIDs.union(heldPendingIds).subtracting(displayedPendingIDs).count
    }

    private func displayedPrefix(pending: [Entry]) -> [Entry] {
        if isAtLiveEdge { return pending.filter(scope.matches) }
        guard !displayedPendingIDs.isEmpty else { return [] }
        // Prefer the outbox row and its sync actions until its confirmation lands.
        let copies = pending.filter(scope.matches) + pendingArrivals + entries
        let byID = Dictionary(copies.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return displayedPendingIDs.compactMap { byID[$0] }
    }

    func displayEntries(pending: [Entry]) -> [Entry] {
        let prefix = displayedPrefix(pending: pending)
        guard !prefix.isEmpty else { return entries }
        let ids = Set(prefix.map(\.id))
        return prefix + entries.filter { !ids.contains($0.id) }
    }

    private var loadedIds: Set<UUID> = []
    private struct ActivityOrder {
        let raw: String
        let instant: Date

        init(raw: String, fallback: Date) {
            self.raw = raw
            instant = (try? DatabaseTimestamp.parse(raw)) ?? fallback
        }
    }

    private var activityOrder: [UUID: ActivityOrder] = [:]
    @Published private var meaningfulActivity: [UUID: Date] = [:]
    @Published private var reminderOrder: [UUID: Date] = [:]
    @Published private var localReminderOrder: [UUID: Date] = [:]
    private var accessInvalidationRevision: [UUID: Int] = [:]
    private var provisionalReplies: [UUID: UUID] = [:]
    private var provisionalRoots: [UUID] = []
    private var confirmedReplies: [UUID: UUID] = [:]
    private var isManipulatingFeed = false
    private var refreshAgain = false

    var usesActivityOrder: Bool { multiplayerEnabled && scope == .all }
    private var canSettleActivity: Bool { isAtLiveEdge && !isManipulatingFeed }
    /// Cursor of the oldest loaded row: verbatim (feed_order_at, id).
    private var oldestCursor: (raw: String, id: UUID)?
    private var isRevalidating = false {
        willSet {
            // An empty scope needs to redraw when its last in-flight read settles.
            if entries.isEmpty && isRevalidating != newValue { objectWillChange.send() }
        }
    }

    func confirmsEmpty(pending: [Entry]) -> Bool {
        hasAuthoritativePage && belongsToSession && !isRevalidating && !isLoadingOlder &&
        !initialLoadFailed && entries.isEmpty && pendingArrivals.isEmpty &&
        heldPendingIds.isEmpty && !pending.contains(where: scope.matches)
    }
    /// Optimistically deleted ids: an in-flight revalidation that started
    /// before the delete must not resurrect the row. Cleared only when a
    /// failed delete restores the entry.
    private var deletedIds: Set<UUID> = []

    let scope: FeedScope
    var initialPageSize: Int { scope == .all ? 75 : 50 }
    static let olderPageSize = 50
    private let owner: UUID?
    private let cacheGeneration = LocalStore.writeGeneration
    private var cachedPersonal: [Entry]?
    private var cachedOrder: [UUID: String]?
    private var cacheKey: String { scope.cacheKey + "." + (owner?.uuidString ?? "signed-out") }
    private var belongsToSession: Bool { owner != nil && owner == supabase.auth.currentSession?.user.id }
    @Published private(set) var olderLoadFailed = false
    @Published private(set) var initialLoadFailed = false
    private var localRevision = 0
    var membershipIsPending: ((UUID) -> Bool)?


    private let supabase: SupabaseClient
    private let multiplayerEnabled: Bool
    private let reactions: EntryReactionStore?

    private let entryWrites: EntryMutationQueue?

    init(supabase: SupabaseClient, scope: FeedScope, entryWrites: EntryMutationQueue? = nil,
         multiplayerEnabled: Bool = false, reactions: EntryReactionStore? = nil) {
        self.entryWrites = entryWrites
        self.supabase = supabase
        self.scope = scope
        self.multiplayerEnabled = multiplayerEnabled
        self.reactions = reactions
        self.owner = supabase.auth.currentSession?.user.id
        // SWR: open instantly on the cached newest page.
        guard let owner else { return }
        let started = LatencyDiagnostics.clock.now
        if scope == .all { LatencyDiagnostics.mark(.cacheReadStarted, since: LatencyDiagnostics.launchStart) }
        let current = LocalStore.load([Entry].self, from: cacheKey)
        let snapshot = current ?? LocalStore.load([Entry].self, from: scope.cacheKey)
        if scope == .all { LatencyDiagnostics.mark(.cacheReadFinished, since: started, count: snapshot?.count ?? 0) }
        if let cached = snapshot,
           !cached.isEmpty || scope != .all || !multiplayerEnabled,
           cached.allSatisfy({ $0.user_id == owner && $0.share_context_id == nil }) {
            entries = cached
            cachedPersonal = current
            if usesActivityOrder {
                let cursors = LocalStore.load([UUID: String].self, from: cacheKey + ".activity-order") ?? [:]
                cachedOrder = cursors
                activityOrder = Dictionary(uniqueKeysWithValues: cached.compactMap { row in
                    cursors[row.id].map { (row.id, ActivityOrder(raw: $0, fallback: row.created_at)) }
                })
            }
            loadedIds = Set(cached.map(\.id))
            observedIDs = loadedIds
            hasLoadedOnce = true
            // Cache holds only the newest page — cursors come from the network.
            hasMoreHistory = true
            if scope == .all { LatencyDiagnostics.mark(.cachedFeed, since: started, count: cached.count) }
        }
    }

    // MARK: - Fetching

    private func fetchPage(limit: Int, before: (raw: String, id: UUID)?) async throws -> [FeedPageRow] {
        guard belongsToSession else { throw CancellationError() }
        let requestRevision = localRevision
        let protect = entryWrites?.protectPage()
        let rows: [FeedPageRow]
        if multiplayerEnabled && scope == .all {
            rows = try await supabase.rpc("multiplayer_feed_page_146", params: MultiplayerPageParams(
                p_limit: limit, p_before_order_at: before?.raw, p_before_id: before?.id
            )).execute().value
        } else {
            let name = multiplayerEnabled ? "multiplayer_scoped_page_102" : "get_feed_page"
            rows = try await supabase.rpc(name, params: FeedPageParams(
                p_collection_id: scope.collectionId,
                p_include_subs: scope.includeSubs,
                p_limit: limit,
                p_before_order_at: before?.raw,
                p_before_id: before?.id
            ))
            .execute()
            .value
        }
        guard belongsToSession, !Task.isCancelled else { throw CancellationError() }
        if !hasLoadedOnce {
            // An empty, uncached scope already has its loading surface.
            // Prepare this first page as one render; never hold warm content.
            let liveEntries = rows.map(\.entry).filter {
                !deletedIds.contains($0.id) && (accessInvalidationRevision[$0.id] ?? 0) <= requestRevision
            }
            await reactions?.prepare(liveEntries)
            guard belongsToSession, !Task.isCancelled else { throw CancellationError() }
        }
        let current = Dictionary((entries + pendingArrivals).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return rows.compactMap { row in
            guard !deletedIds.contains(row.entry.id),
                  (accessInvalidationRevision[row.entry.id] ?? 0) <= requestRevision else { return nil }
            var pageRow = row
            if let loaded = current[row.entry.id], row.entry.share_context_id != nil, loaded.revision > row.entry.revision {
                pageRow.entry = loaded
            } else {
                pageRow.entry = protect?(row.entry) ?? row.entry
            }
            return pageRow
        }
    }

    /// Silent newest-page revalidation: never replaces the array, never shows
    /// loading UI. New ids flow in at the live edge or into the arrival
    /// buffer; known ids are patched in place; resurfaced ids become
    /// move-to-live-edge events.
    func revalidateNewest(followingChange: Bool = true) async {
        guard !isRevalidating else {
            if usesActivityOrder && followingChange { refreshAgain = true }
            return
        }
        isRevalidating = true
        if initialLoadFailed { initialLoadFailed = false }
        let started = LatencyDiagnostics.clock.now
        // A first uncached All frame needs a viewport-sized server window.
        // Keep the same sort order and real keyset for the remaining history.
        let limit = usesActivityOrder && !hasLoadedOnce ? 24 : initialPageSize
        let revision = localRevision
        let known = loadedIds.union(pendingArrivals.map(\.id))
        let acknowledged = Set(confirmedReplies.keys)
        defer {
            isRevalidating = false
            if refreshAgain {
                refreshAgain = false
                Task { await revalidateNewest() }
            }
        }

        do {
            if scope == .all { LatencyDiagnostics.mark(.feedHydrationStarted, since: LatencyDiagnostics.launchStart) }
            let rows = try await fetchPage(limit: limit, before: nil)
            if scope == .all { LatencyDiagnostics.mark(.feedResponse, since: started, count: rows.count) }
            guard belongsToSession, !Task.isCancelled else { return }
            if !hasAuthoritativePage { hasAuthoritativePage = true }
            if usesActivityOrder {
                let firstPage = oldestCursor == nil
                let returned = Set(rows.map(\.entry.id))
                // Only a response requested after the outbox confirmation can
                // release its provisional placement.
                confirmedReplies = confirmedReplies.filter { !acknowledged.contains($0.key) || !returned.contains($0.value) }
                mergeActivityPage(rows, isHistory: false)
                if firstPage {
                    oldestCursor = rows.last.map { ($0.feedOrderAtRaw, $0.entry.id) }
                    hasMoreHistory = rows.count == limit
                }
            } else if entries.isEmpty && isAtLiveEdge {
                entries = rows.map(\.entry)
                loadedIds = Set(entries.map(\.id))
                observedIDs.formUnion(loadedIds)
                oldestCursor = rows.last.map { ($0.feedOrderAtRaw, $0.entry.id) }
                hasMoreHistory = rows.count == initialPageSize
            } else if !rows.isEmpty {
                mergeNewestPage(rows)
            }
            if !hasLoadedOnce { hasLoadedOnce = true }
            let missing = known.subtracting(rows.map { $0.entry.id })
            if !missing.isEmpty {
                await reconcileMissing(missing, revision: revision)
            }
            if entries.isEmpty && pendingArrivals.isEmpty { hasMoreHistory = false }
            saveCache()
            if scope == .all { LatencyDiagnostics.mark(.feedReconciled, since: started, count: rows.count) }
        } catch {
            if !Task.isCancelled, (!hasLoadedOnce || entries.isEmpty) && belongsToSession { initialLoadFailed = true }
        }
    }


    private struct MembershipCheck: Decodable {
        let id: UUID
        let collection_entries: [Membership]
        struct Membership: Decodable {
            let collection_id: UUID
            let collections: Parent?
        }
        struct Parent: Decodable { let parent_id: UUID? }
    }

    private func reconcileMissing(_ missing: Set<UUID>, revision: Int) async {
        let ids = Array(missing)
        for offset in stride(from: 0, to: ids.count, by: 75) {
            guard revision == localRevision, belongsToSession, !Task.isCancelled else { return }
            let batch = Array(ids[offset..<min(offset + 75, ids.count)])
            if multiplayerEnabled && scope == .all {
                guard let rows: [Visibility] = try? await supabase.rpc("multiplayer_feed_visibility_with_identity", params: [
                    "p_entry_ids": batch
                ]).execute().value, revision == localRevision, belongsToSession, !Task.isCancelled else { return }
                let visible = Set(rows.filter(\.visible).map(\.id))
                removeMissing(Set(batch).subtracting(visible))
                let identities = Dictionary(uniqueKeysWithValues: rows.compactMap { row in
                    row.identity.map { (row.id, $0) }
                })
                refreshIdentities(identities)
                continue
            }
            guard let response: PostgrestResponse<[MembershipCheck]> = try? await supabase.from("entries")
                .select("id,collection_entries(collection_id,collections(parent_id))", count: .exact)
                .in("id", values: batch).execute(),
                response.count == response.value.count, revision == localRevision, belongsToSession,
                !Task.isCancelled else { return }
            let kept = response.value.filter { row in
                switch scope {
                case .all: return true
                case .sub(let id): return row.collection_entries.contains { $0.collection_id == id }
                case .parent(let id): return row.collection_entries.contains { $0.collection_id == id || $0.collections?.parent_id == id }
                }
            }.map(\.id)
            removeMissing(Set(batch).subtracting(kept))
        }
    }

    private struct Visibility: Decodable {
        let id: UUID
        let visible: Bool
        let identity: EntryIdentity?
    }

    private func refreshIdentities(_ identities: [UUID: EntryIdentity]) {
        for index in entries.indices {
            if let current = identities[entries[index].id], entries[index].identity != current {
                entries[index].identity = current
            }
        }
        for index in pendingArrivals.indices {
            if let current = identities[pendingArrivals[index].id], pendingArrivals[index].identity != current {
                pendingArrivals[index].identity = current
            }
        }
    }

    private func removeMissing(_ ids: Set<UUID>) {
        let gone = ids.filter { membershipIsPending?($0) != true }
        if !gone.isEmpty {
            localRevision += 1
            for id in gone { accessInvalidationRevision[id] = localRevision }
        }
        observedIDs.formUnion(gone)
        newArrivalIDs.subtract(gone)
        heldPendingIds.subtract(gone)
        entries.removeAll { gone.contains($0.id) }
        pendingArrivals.removeAll { gone.contains($0.id) }
        loadedIds.subtract(gone)
        forgetActivity(for: Set(gone))
    }

    /// Inserts arrivals at the live edge (index 0 side of newest-first),
    /// removing any older copies of moved ids.
    private func integrate(arrivals: [Entry]) {
        let ids = Set(arrivals.map(\.id))
        entries.removeAll { ids.contains($0.id) }
        entries.insert(contentsOf: arrivals, at: 0)
        loadedIds.formUnion(ids)
    }

    /// Loads the next older page and appends it. Absence of a previously
    /// loaded id from an older page is NOT deletion — rows are only ever
    /// added or patched here.
    func loadOlderIfNeeded() async {
        guard hasMoreHistory, !isLoadingOlder, !entries.isEmpty else { return }
        // The first network page establishes the cursor when we started from cache.
        if oldestCursor == nil && hasLoadedOnce && isRevalidating { return }
        olderLoadFailed = false
        isLoadingOlder = true
        defer { isLoadingOlder = false }

        do {
            let cursor: (raw: String, id: UUID)
            if let existing = oldestCursor {
                cursor = existing
            } else {
                // Started from cache: fetch newest page once to obtain cursors.
                let rows = try await fetchPage(limit: initialPageSize, before: nil)
                mergeNewestPage(rows)
                guard let last = rows.last else { hasMoreHistory = false; return }
                oldestCursor = (last.feedOrderAtRaw, last.entry.id)
                hasMoreHistory = rows.count == initialPageSize
                guard hasMoreHistory else { return }
                cursor = oldestCursor!
            }

            let rows = try await fetchPage(limit: Self.olderPageSize, before: cursor)
            if let last = rows.last {
                oldestCursor = (last.feedOrderAtRaw, last.entry.id)
            }
            hasMoreHistory = rows.count == Self.olderPageSize
            if usesActivityOrder {
                mergeActivityPage(rows, isHistory: true)
                return
            }
            let buffered = arrivalIDs
            let newOnes = rows.map(\.entry).filter { !loadedIds.contains($0.id) && !buffered.contains($0.id) }
            guard !newOnes.isEmpty else { return }
            entries.append(contentsOf: newOnes)
            loadedIds.formUnion(newOnes.map(\.id))
            observedIDs.formUnion(rows.map(\.entry.id))
        } catch {
            if belongsToSession { olderLoadFailed = true }
        }
    }

    /// Patches known ids from a page without reordering (used when re-fetching
    /// the newest page purely to establish cursors).
    /// Newest-page merge with two modes:
    ///
    /// AT THE LIVE EDGE the page is authoritative for its window: rows are
    /// re-laid in exact server order (arrivals, moves, and drift all settle
    /// visibly at the edge, which is where the user is looking anyway).
    ///
    /// AWAY FROM THE EDGE the merge is conservative: known rows are patched
    /// in place, unknown rows within the window are spliced silently as
    /// backfill, and anything ranked above our local newest — new entries OR
    /// moved (resurfaced) known rows — is staged for the live edge.
    /// Nothing already rendered changes position under the user.
    private func mergeNewestPage(_ rows: [FeedPageRow]) {
        if usesActivityOrder {
            mergeActivityPage(rows, isHistory: false)
            return
        }
        if isAtLiveEdge {
            var window: [Entry] = []
            for row in rows {
                if let idx = pendingArrivals.firstIndex(where: { $0.id == row.entry.id }) {
                    pendingArrivals.remove(at: idx)
                }
                newArrivalIDs.remove(row.entry.id)
                window.append(row.entry)
            }
            let windowIds = Set(window.map(\.id))
            let firstWindowIdx = entries.firstIndex { windowIds.contains($0.id) } ?? entries.count
            var racingFront: [Entry] = []
            var demoted: [Entry] = []
            for (idx, entry) in entries.enumerated() where !windowIds.contains(entry.id) && idx < firstWindowIdx {
                // Local rows above the window: keep just-promoted own sends
                // racing replication; demote stale misplacements below it.
                if Date().timeIntervalSince(entry.created_at) < 300 {
                    racingFront.append(entry)
                } else {
                    demoted.append(entry)
                }
            }
            let olderTail = entries.filter { entry in
                !windowIds.contains(entry.id)
                    && !racingFront.contains(where: { $0.id == entry.id })
                    && !demoted.contains(where: { $0.id == entry.id })
            }
            let ordered = racingFront + window + demoted + olderTail
            if entries != ordered { entries = ordered }
            loadedIds.formUnion(windowIds)
        } else {
            let buffered = arrivalIDs
            let localNewestId = entries.first?.id
            var reachedLocalNewest = false
            var lastKnownLocalIdx: Int? = nil
            var arrivals: [Entry] = []

            for row in rows {
                let e = row.entry
                if e.isTombstone || e.isContentHidden { newArrivalIDs.remove(e.id) }
                if e.id == localNewestId { reachedLocalNewest = true }
                let localIdx = entries.firstIndex { $0.id == e.id }

                if !reachedLocalNewest || (localIdx == nil && buffered.contains(e.id)) {
                    // Ranked above everything the user currently sees: a new
                    // entry or a moved known row — buffer either way. The
                    // moved row's old copy stays rendered; reveal dedupes.
                    if let idx = pendingArrivals.firstIndex(where: { $0.id == e.id }) {
                        pendingArrivals[idx] = e
                    } else if localIdx == nil || localIdx! > 0 {
                        arrivals.append(e)
                        if localIdx == nil { trackNewArrival(e) }
                    }
                } else if let idx = localIdx {
                    entries[idx] = e
                    lastKnownLocalIdx = idx
                } else if let anchor = lastKnownLocalIdx {
                    entries.insert(e, at: anchor + 1)   // silent backfill
                    loadedIds.insert(e.id)
                    lastKnownLocalIdx = anchor + 1
                }
            }

            if !arrivals.isEmpty {
                pendingArrivals = (arrivals + pendingArrivals).uniqued(by: \.id)
            }
        }
        observedIDs.formUnion(rows.map(\.entry.id))
        saveCache()
    }

    /// Keep the wire cursor verbatim for pagination and compare its instant for
    /// rendering, including across time-zone offsets and repeated local hours.
    func mergeActivityPage(_ rows: [FeedPageRow], isHistory: Bool) {
        var displayed = entries
        var currentActivity = meaningfulActivity
        var currentReminders = reminderOrder
        var buffered = Dictionary(pendingArrivals.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        var indices = Dictionary(uniqueKeysWithValues: displayed.enumerated().map { ($0.element.id, $0.offset) })
        let anchor = visibleAnchorID.flatMap { id in displayed.first { $0.id == id } } ?? displayed.first
        for row in rows {
            let id = row.entry.id
            guard !deletedIds.contains(id) else { continue }
            let order = ActivityOrder(raw: row.feedOrderAtRaw, fallback: row.entry.created_at)
            let oldOrder = activityOrder[id]?.instant
            if let oldOrder, oldOrder > order.instant, !row.entry.isTombstone { continue }
            activityOrder[id] = order
            currentActivity[id] = row.meaningfulActivityAt
            currentReminders[id] = row.reminderResurfacedAt
            if row.entry.isTombstone || row.entry.isContentHidden { newArrivalIDs.remove(id) }
            if let index = indices[id] {
                displayed[index] = row.entry
                if buffered[id] != nil || (oldOrder != nil && oldOrder != order.instant) {
                    buffered[id] = row.entry
                }
            } else if isHistory && buffered[id] == nil {
                indices[id] = displayed.count
                displayed.append(row.entry)
            } else {
                if !isHistory, !canSettleActivity, buffered[id] == nil,
                   anchor.map({ activityPrecedes(row.entry, $0) }) == true {
                    trackNewArrival(row.entry)
                }
                buffered[id] = row.entry
            }
            observedIDs.insert(id)
        }
        loadedIds = Set(displayed.map(\.id))
        if meaningfulActivity != currentActivity { meaningfulActivity = currentActivity }
        if reminderOrder != currentReminders { reminderOrder = currentReminders }
        if entries != displayed { entries = displayed }
        let staged = buffered.values.sorted { activityPrecedes($0, $1) }
        if pendingArrivals != staged { pendingArrivals = staged }
        if canSettleActivity { settleActivity() }
    }

    private func trackNewArrival(_ entry: Entry) {
        guard let arrivalWindowStart, entry.created_at >= arrivalWindowStart,
              !observedIDs.contains(entry.id), entry.parent_id == nil,
              !entry.isTombstone, !entry.isContentHidden else { return }
        newArrivalIDs.insert(entry.id)
    }

    private func activityPrecedes(_ a: Entry, _ b: Entry) -> Bool {
        let first = effectiveOrder(for: a)
        let second = effectiveOrder(for: b)
        return first == second ? a.id.uuidString > b.id.uuidString : first > second
    }

    private func effectiveOrder(for entry: Entry) -> Date {
        let base = activityOrder[entry.id]?.instant ?? entry.created_at
        guard !entry.isTombstone, !entry.isContentHidden else { return base }
        return max(base, localReminderOrder[entry.id] ?? .distantPast)
    }

    func reminderResurfacedAt(for id: UUID) -> Date? {
        switch (reminderOrder[id], localReminderOrder[id]) {
        case let (remote?, local?): max(remote, local)
        case let (remote, local): remote ?? local
        }
    }

    @discardableResult
    func applyReminderOccurrences(_ dates: [UUID: Date]) -> Bool {
        guard usesActivityOrder, belongsToSession, localReminderOrder != dates else { return false }
        let addedOccurrence = dates.contains { id, date in date > (localReminderOrder[id] ?? .distantPast) }
        localReminderOrder = dates
        if canSettleActivity { settleActivity() }
        return addedOccurrence
    }

    private func settleActivity() {
        guard !activityOrder.isEmpty || !localReminderOrder.isEmpty || !provisionalRoots.isEmpty else { return }
        let provisional = Set(provisionalReplies.values).union(confirmedReplies.values)
        let byID = Dictionary((entries + pendingArrivals).map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        // A local reply can put its existing root at the front while offline.
        // The outbox's order is provisional and never enters the server cursor.
        provisionalRoots.removeAll { !provisional.contains($0) }
        let optimistic = provisionalRoots.compactMap { byID[$0] }
        let ordered = optimistic + byID.values.filter { !provisional.contains($0.id) }.sorted { activityPrecedes($0, $1) }
        if entries != ordered { entries = ordered }
        loadedIds = Set(ordered.map(\.id))
        if !pendingArrivals.isEmpty { pendingArrivals.removeAll() }
        if !newArrivalIDs.isEmpty { newArrivalIDs.removeAll() }
        saveCache()
    }

    func updatePendingSharedReplies(_ replies: [Entry]) {
        guard usesActivityOrder else { return }
        let pending = replies.filter { $0.share_context_id != nil && !$0.pendingFailed }.compactMap { reply in
            reply.root_id.map { (reply.id, $0) }
        }
        let next = Dictionary(uniqueKeysWithValues: pending)
        guard next != provisionalReplies else { return }
        for (reply, root) in pending where provisionalReplies[reply] == nil {
            provisionalRoots.removeAll { $0 == root }
            provisionalRoots.insert(root, at: 0)
        }
        provisionalReplies = next
        if canSettleActivity {
            settleActivity()
        } else {
            let buffered = Set(pendingArrivals.map(\.id))
            let staged = Set(provisionalRoots).subtracting(buffered)
            pendingArrivals.append(contentsOf: entries.filter { staged.contains($0.id) })
        }
    }

    func confirmSharedReply(_ reply: Entry) {
        if usesActivityOrder, let root = provisionalReplies[reply.id] {
            confirmedReplies[reply.id] = root
        }
    }

    private func forgetActivity(for roots: Set<UUID>) {
        guard usesActivityOrder, !roots.isEmpty else { return }
        activityOrder = activityOrder.filter { !roots.contains($0.key) }
        meaningfulActivity = meaningfulActivity.filter { !roots.contains($0.key) }
        provisionalReplies = provisionalReplies.filter { !roots.contains($0.value) }
        confirmedReplies = confirmedReplies.filter { !roots.contains($0.value) }
        provisionalRoots.removeAll(where: roots.contains)
    }

    func lastMeaningfulActivity(for entryID: UUID) -> Date? {
        usesActivityOrder ? meaningfulActivity[entryID] : nil
    }

    func setFeedManipulating(_ manipulating: Bool) {
        guard usesActivityOrder, isManipulatingFeed != manipulating else { return }
        isManipulatingFeed = manipulating
        if manipulating, arrivalWindowStart == nil { arrivalWindowStart = .now }
        if canSettleActivity { didReachLiveEdge() }
    }

    // MARK: - Live-edge transitions

    /// The user reached the live edge (manually or via the FAB): reveal
    /// buffered arrivals and clear the unseen state.
    func didReachLiveEdge() {
        if usesActivityOrder {
            isAtLiveEdge = true
            guard !isManipulatingFeed else { return }
            settleActivity()
            displayedPendingIDs.removeAll()
            heldPendingIds.removeAll()
            arrivalWindowStart = nil
            return
        }
        if !pendingArrivals.isEmpty {
            // Reveal new arrivals in server order ahead of the previously shown slots.
            let shown = Set(displayedPendingIDs)
            let arrivals = pendingArrivals.filter { !shown.contains($0.id) } + displayedPrefix(pending: [])
            integrate(arrivals: arrivals)
            pendingArrivals.removeAll()
            saveCache()
        }
        displayedPendingIDs.removeAll()
        heldPendingIds.removeAll()
        newArrivalIDs.removeAll()
        arrivalWindowStart = nil
        isAtLiveEdge = true
    }

    func didLeaveLiveEdge(displayedPendingIDs: [UUID] = [], at date: Date = .now) {
        if arrivalWindowStart == nil { arrivalWindowStart = date }
        self.displayedPendingIDs = displayedPendingIDs
        isAtLiveEdge = false
    }

    func setVisibleAnchor(_ id: UUID?) {
        visibleAnchorID = id
    }

    /// Access changes may deliver a pre-existing row the viewer has never seen.
    func noteAccessReconciliation(id: UUID) {
        observedIDs.insert(id)
        newArrivalIDs.remove(id)
    }

    // MARK: - Own entries (outbox integration)

    /// A locally composed entry was queued while away from the live edge:
    /// hold it out of the rendered list and count it as unseen.
    func holdOwnEntry(id: UUID) {
        heldPendingIds.insert(id)
    }

    func pruneHeldEntries(keeping pending: [UUID]) {
        let remaining = heldPendingIds.intersection(pending)
        if remaining != heldPendingIds { heldPendingIds = remaining }
    }

    /// The outbox promoted a pending entry into a server row. Follows this
    /// scope's own live-edge rule (each scope has independent unseen state).
    func adoptPromoted(_ entry: Entry) {
        adopt(entry, newlyCreated: true)
    }

    private func adopt(_ entry: Entry, newlyCreated: Bool) {
        guard !deletedIds.contains(entry.id) else { return }
        localRevision += 1
        let wasHeld = heldPendingIds.remove(entry.id) != nil
        if !isAtLiveEdge, newlyCreated, (wasHeld || !observedIDs.contains(entry.id)),
           !entry.isContentHidden, !entry.isTombstone {
            newArrivalIDs.insert(entry.id)
        }
        observedIDs.insert(entry.id)
        if let existing = self.entry(id: entry.id) {
            // A page may already contain the saved root while its filing retries.
            // Keep newer server content and update just the confirmed membership.
            reconcile(existing.withCollection(id: entry.collection_id, name: entry.collection_name,
                                              parentId: entry.collection_parent_id, parentName: entry.collection_parent_name))
            return
        }
        if isAtLiveEdge {
            entries.insert(entry, at: 0)
            loadedIds.insert(entry.id)
            saveCache()
        } else {
            pendingArrivals.insert(entry, at: 0)
        }
    }

    /// Membership-aware reconciliation after a mutation: patch if it still
    /// belongs here, remove if it left this scope, arrive if it just joined.
    func reconcile(_ entry: Entry) {
        guard !deletedIds.contains(entry.id) else { return }
        localRevision += 1
        if entry.isContentHidden || entry.isTombstone { newArrivalIDs.remove(entry.id) }
        let belongs = scope.matches(entry)
        let known = loadedIds.contains(entry.id)
            || pendingArrivals.contains(where: { $0.id == entry.id })
        if known && belongs {
            patch(entry)
            if let idx = pendingArrivals.firstIndex(where: { $0.id == entry.id }) {
                pendingArrivals[idx] = entry
            }
            saveCache()
        } else if known && !belongs {
            remove(id: entry.id)
        } else if !known && belongs {
            adopt(entry, newlyCreated: false)
        }
    }

    // MARK: - Targeted mutations (no whole-array replacement)

    func remove(id: UUID) {
        localRevision += 1
        accessInvalidationRevision[id] = localRevision
        noteAccessReconciliation(id: id)
        heldPendingIds.remove(id)
        entries.removeAll { $0.id == id }
        if pendingArrivals.contains(where: { $0.id == id }) {
            pendingArrivals.removeAll { $0.id == id }
        }
        loadedIds.remove(id)
        forgetActivity(for: [id])
        saveCache()
    }

    // MARK: - Optimistic deletion

    /// Where a removed entry was, so a failed backend delete can put it back.
    struct RemovalSnapshot {
        let id: UUID
        let displayed: (entry: Entry, index: Int)?
        let buffered: (entry: Entry, index: Int)?
        let countedSince: Date?
        let accessRevision: Int?
    }

    /// Optimistic removal for a confirmed delete: the entry leaves this scope
    /// immediately and is tombstoned so no concurrent revalidation can
    /// resurrect it. Returns nil when the entry isn't in this scope.
    func removeForDelete(id: UUID) -> RemovalSnapshot? {
        deletedIds.insert(id)
        let displayed = entries.firstIndex { $0.id == id }.map { (entries.remove(at: $0), $0) }
        let buffered = pendingArrivals.firstIndex { $0.id == id }.map { (pendingArrivals.remove(at: $0), $0) }
        let countedSince = newArrivalIDs.remove(id) == nil ? nil : arrivalWindowStart
        heldPendingIds.remove(id)
        guard displayed != nil || buffered != nil else { return nil }
        loadedIds.remove(id)
        saveCache()
        return RemovalSnapshot(id: id, displayed: displayed, buffered: buffered, countedSince: countedSince,
                               accessRevision: accessInvalidationRevision[id])
    }

    /// The backend delete genuinely failed: put the entry back where it was.
    func restore(_ snapshot: RemovalSnapshot) {
        localRevision += 1
        deletedIds.remove(snapshot.id)
        guard snapshot.accessRevision == accessInvalidationRevision[snapshot.id] else { return }
        if let displayed = snapshot.displayed, loadedIds.insert(snapshot.id).inserted {
            entries.insert(displayed.entry, at: min(displayed.index, entries.count))
        }
        if let buffered = snapshot.buffered, !pendingArrivals.contains(where: { $0.id == snapshot.id }) {
            pendingArrivals.insert(buffered.entry, at: min(buffered.index, pendingArrivals.count))
            if let countedSince = snapshot.countedSince, countedSince == arrivalWindowStart {
                newArrivalIDs.insert(snapshot.id)
            }
        }
        if isAtLiveEdge { didReachLiveEdge() }
        saveCache()
    }

    /// A delete confirmed elsewhere (e.g. from the detail screen): remove and
    /// tombstone without any restore path.
    func noteDeleted(id: UUID) {
        deletedIds.insert(id)
        remove(id: id)
    }

    func patch(_ entry: Entry) {
        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[idx] = entry
        }
    }

    /// This store's current copy of an entry — rendered list or arrival
    /// buffer. Optimistic mutations resolve their base state through this.
    func entry(id: UUID) -> Entry? {
        entries.first { $0.id == id } ?? pendingArrivals.first { $0.id == id }
    }

    /// Resurface performed locally: the entry moves to the live edge.
    func noteLocalResurface(id: UUID) async {
        await revalidateNewest()
    }

    private func saveCache() {
        guard belongsToSession, let owner else { return }
        // The server must authorize shared content again after a cold start.
        let personal = Array(entries.lazy.filter { $0.share_context_id == nil && $0.user_id == owner }
            .prefix(initialPageSize))
        if cachedPersonal != personal, LocalStore.save(personal, as: cacheKey, generation: cacheGeneration) {
            cachedPersonal = personal
        }
        if usesActivityOrder {
            let keys = Dictionary(uniqueKeysWithValues: personal.compactMap { row in
                activityOrder[row.id].map { (row.id, $0.raw) }
            })
            if cachedOrder != keys, LocalStore.save(keys, as: cacheKey + ".activity-order", generation: cacheGeneration) {
                cachedOrder = keys
            }
        }
    }
}

private extension Array where Element == Entry {
    func uniqued(by key: (Element) -> UUID) -> [Entry] {
        var seen = Set<UUID>()
        return filter { seen.insert(key($0)).inserted }
    }
}
