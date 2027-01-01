import Combine
import Foundation

@MainActor
final class SearchFieldModel: ObservableObject {
    @Published var query = ""
}

@MainActor
final class SearchResultsModel: ObservableObject {
    @Published fileprivate(set) var hasActiveQuery = false
    @Published fileprivate(set) var isEvaluating = false
    @Published fileprivate(set) var resultSet: SearchResultSet = .none
    @Published fileprivate(set) var filters = SearchFilters()
    @Published var anchor: UUID?
    @Published var expanded: Set<UUID> = []
    @Published var visibleCount = 24

    func resetPosition() {
        anchor = nil
        expanded = []
        visibleCount = 24
    }
}

@MainActor
struct PreparedSearchTarget {
    let entry: Entry
    let root: Entry
    let thread: FeedViewModel.LocalThread
}

/// One suspended workspace per push. It owns the query, scope, visible
/// result window and random session, independently of entry editing.
@MainActor
final class SearchWorkspace {
    let field = SearchFieldModel()
    let results: SearchResultsModel
    let corpus: SearchCorpusStore
    let recentSearches: RecentSearchesStore

    private var searchTask: Task<Void, Never>?
    private var generation = 0
    private var random = ArchiveRandom()
    private var cancellables: Set<AnyCancellable> = []

    init(corpus: SearchCorpusStore, recentSearches: RecentSearchesStore) {
        self.corpus = corpus
        self.recentSearches = recentSearches
        results = SearchResultsModel()
        field.$query
            .map(Self.trimQuery)
            .removeDuplicates()
            .sink { [weak self] query in
                guard let self else { return }
                recentSearches.queryChanged(to: query)
                evaluate(query: query, preserveOrder: false)
            }
            .store(in: &cancellables)

        corpus.$revision.dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                evaluate(query: effectiveQuery, preserveOrder: true)
            }
            .store(in: &cancellables)

        corpus.withdrawn
            .sink { [weak self] ids in self?.removeWithdrawn(ids) }
            .store(in: &cancellables)
    }

    var effectiveQuery: String { Self.trimQuery(field.query) }

    private static func trimQuery(_ query: String) -> String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    func apply(_ facet: SearchFilterFacet, from draft: SearchFilters) {
        apply(results.filters.applying(facet, from: draft))
    }

    func apply(_ filters: SearchFilters) {
        guard filters != results.filters else { return }
        results.filters = filters
        evaluate(query: effectiveQuery, preserveOrder: false)
    }

    private func evaluate(query: String, preserveOrder: Bool) {
        searchTask?.cancel()
        generation += 1
        let version = generation
        let filters = results.filters
        let active = !query.isEmpty || filters.hasContentFilters
        if results.hasActiveQuery != active { results.hasActiveQuery = active }
        if !preserveOrder { results.resetPosition() }
        guard active else {
            results.resultSet = .none
            results.isEvaluating = false
            return
        }

        // Keep the last snapshot during edits and background refresh. Result
        // interaction checks query freshness before opening a retained row.
        if !preserveOrder || results.resultSet.isEmpty { results.isEvaluating = true }
        let started = LatencyDiagnostics.clock.now
        searchTask = Task { [weak self] in
            guard let self, corpus.hasActiveAccount, !Task.isCancelled else { return }
            let evaluated = await corpus.engine.search(rawQuery: query, filters: filters)
            guard version == generation, corpus.hasActiveAccount, !Task.isCancelled else { return }
            let current = readable(evaluated)
            let previous = results.resultSet
            let next = preserveOrder && previous.query == query
                ? current.preservingOrder(from: previous) : current
            if results.resultSet != next { results.resultSet = next }
            results.isEvaluating = false
            recentSearches.resultsDidArrive(for: query)
            LatencyDiagnostics.mark(.searchEvaluated, since: started, count: next.results.count)
        }
    }

    private func readable(_ set: SearchResultSet) -> SearchResultSet {
        func allowed(_ item: SearchResultItem) -> Bool {
            corpus.canPresent(entryID: item.id, rootID: item.rootId)
        }
        let matching = set.results.filter(allowed)
        let possible = set.possible.filter(allowed)
        let allReadable = matching.count == set.results.count && possible.count == set.possible.count
        return SearchResultSet(query: set.query, results: matching,
                               possible: possible, collections: set.collections,
                               clarification: allReadable ? set.clarification : nil)
    }

    private func removeWithdrawn(_ ids: Set<UUID>) {
        searchTask?.cancel()
        generation += 1
        let set = results.resultSet
        func keep(_ item: SearchResultItem) -> Bool {
            !ids.contains(item.id) && !ids.contains(item.rootId)
        }
        results.resultSet = SearchResultSet(query: set.query, results: set.results.filter(keep),
                                            possible: set.possible.filter(keep), collections: set.collections)
    }

    func recordSubmit() {
        recentSearches.recordExplicitSubmit(query: effectiveQuery, resultsAreCurrent: results.resultSet.query == effectiveQuery)
    }

    func noteOpened(entryId: UUID) {
        if results.hasActiveQuery { recentSearches.recordResultActivation(query: results.resultSet.query) }
    }

    func surfaceDidAppear() {
        Task { await corpus.refreshIfNeeded() }
    }

    var randomChoices: [Entry] { corpus.indexedEntries().filter(ArchiveRandom.isEligibleRoot) }

    func nextRandom(after currentID: UUID?, feed: FeedViewModel) async throws -> PreparedSearchTarget? {
        let entries = corpus.indexedEntries()
        let index = Dictionary(grouping: entries.filter { $0.parent_id != nil }) { $0.root_id ?? $0.id }
        var candidates = entries.filter(ArchiveRandom.isEligibleRoot)
        var generator = SystemRandomNumberGenerator()
        var failedPreparation: Error?
        while let root = random.pick(from: candidates, current: currentID, membership: corpus.membership, using: &generator) {
            let reply = ArchiveRandom.context(for: root, replies: index[root.id] ?? [])
            do {
                if let ready = try await prepare(entry: reply ?? root, rootID: root.id, feed: feed) {
                    random.record(root.id)
                    return ready
                }
            } catch {
                // One slow collaborative thread need not block a private draw.
                failedPreparation = error
            }
            if Task.isCancelled { return nil }
            candidates.removeAll { $0.id == root.id || (failedPreparation != nil && $0.share_context_id != nil) }
        }
        if let failedPreparation { throw failedPreparation }
        return nil
    }

    func prepare(entry: Entry, rootID: UUID, feed: FeedViewModel) async throws -> PreparedSearchTarget? {
        guard corpus.canPresent(entryID: entry.id, rootID: rootID),
              let seedRoot = corpus.indexedEntry(id: rootID) else { return nil }
        let started = LatencyDiagnostics.clock.now
        let current: Entry
        let root: Entry

        if let context = entry.share_context_id, let repository = feed.multiplayer, let owner = feed.currentUserId {
            let rows = try await ReadModelHydration.withDeadline {
                async let visible = repository.isVisibleInSearch(context, viewer: owner)
                async let authorized = feed.authorizedEntry(id: rootID)
                let exact = entry.id == rootID ? nil : try await feed.authorizedEntry(id: entry.id)
                return try await (visible, authorized, exact)
            }
            guard !Task.isCancelled, corpus.hasActiveAccount else { return nil }
            guard rows.0, let candidate = rows.1, candidate.share_context_id == context,
                  !candidate.isTombstone, !candidate.isContentHidden else {
                _ = corpus.invalidateSharedThread(rootID)
                return nil
            }
            root = candidate
            guard let target = entry.id == rootID ? candidate : rows.2,
                  (target.root_id ?? target.id) == rootID, target.share_context_id == context,
                  !target.isTombstone, !target.isContentHidden else {
                corpus.removeEntry(id: entry.id)
                corpus.finishDeletion(id: entry.id)
                return nil
            }
            current = target
        } else {
            root = seedRoot
            current = corpus.indexedEntry(id: entry.id) ?? entry
        }

        let thread = await feed.prepareSearchThread(root: root, focus: current)
        guard !Task.isCancelled, corpus.canPresent(entryID: current.id, rootID: rootID) else { return nil }
        LatencyDiagnostics.mark(.searchTargetPrepared, since: started, count: thread.comments.count)
        return PreparedSearchTarget(entry: current, root: root, thread: thread)
    }
}
