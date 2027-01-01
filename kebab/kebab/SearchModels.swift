import Foundation

// MARK: - Corpus snapshot

/// Immutable input handed to the search engine: the user's full committed
/// corpus (roots + comments) plus the collection metadata needed for display
/// and for the collection-name relevance signal.
nonisolated struct SearchCorpusSnapshot: Sendable {
    let entries: [Entry]
    /// Root entry id → collection id (single canonical home).
    let membership: [UUID: UUID]
    /// Collection id → display name.
    let collectionNames: [UUID: String]
    var collectionParents: [UUID: UUID] = [:]
    var participants: [UUID: [EntryIdentity.Person]] = [:]
    var viewerID: UUID?
    var viewerName: String?
}

nonisolated enum SearchFilterFacet: String, CaseIterable, Identifiable, Sendable {
    case collection, content, results, access, person, date, sort

    var id: Self { self }
    var label: String { rawValue.capitalized }
}

nonisolated struct SearchFilters: Equatable, Sendable {
    enum Object: String, CaseIterable, Sendable { case all = "Entries and comments", entries = "Entries", comments = "Comments" }
    enum Audience: String, CaseIterable, Sendable { case all = "Personal and shared", personal = "Personal", shared = "Shared" }
    enum PersonRole: String, CaseIterable, Sendable { case author = "Author", participant = "Participant" }
    enum Content: String, CaseIterable, Sendable {
        case any = "Any content", link = "Links", image = "Images", attachment = "Attachments", checklist = "Checklists"
    }
    enum DateField: String, CaseIterable, Sendable { case created = "Created", edited = "Edited", activity = "Activity" }
    enum Sort: String, CaseIterable, Sendable {
        case match = "Best match", newest = "Newest", oldest = "Oldest", edited = "Recently edited", active = "Recently active"
    }

    var collectionID: UUID?
    var object: Object = .all
    var audience: Audience = .all
    var personID: UUID?
    var personRole: PersonRole = .author
    var content: Content = .any
    var dateField: DateField = .created
    var from: Date?
    var until: Date?
    var sort: Sort = .match

    var hasContentFilters: Bool {
        object != .all || audience != .all || personID != nil || content != .any || from != nil || until != nil
    }

    /// A facet draft can outlive a change elsewhere in this session. Only the
    /// fields owned by that facet are eligible to be applied.
    func applying(_ facet: SearchFilterFacet, from draft: SearchFilters) -> SearchFilters {
        var result = self
        switch facet {
        case .collection: result.collectionID = draft.collectionID
        case .content: result.content = draft.content
        case .results: result.object = draft.object
        case .access: result.audience = draft.audience
        case .person:
            result.personID = draft.personID
            result.personRole = draft.personRole
        case .date:
            result.dateField = draft.dateField
            result.from = draft.from
            result.until = draft.until
        case .sort: result.sort = draft.sort
        }
        return result
    }
}

nonisolated struct SearchPerson: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
}

// MARK: - Thread activity

/// Per-root thread facts over a flat corpus: how many comments sit under each
/// root, and the latest `created_at` across the root and its comments. The
/// ONE definition of "last activity" — the engine's ranking and the Explore
/// lenses both read it from here.
nonisolated struct ThreadActivity: Sendable {
    private(set) var descendantCount: [UUID: Int] = [:]
    private(set) var lastActivityByRoot: [UUID: Date] = [:]

    init(entries: [Entry]) {
        for entry in entries {
            let rootId = entry.root_id ?? entry.id
            if entry.parent_id != nil {
                descendantCount[rootId, default: 0] += 1
            }
            let existing = lastActivityByRoot[rootId] ?? .distantPast
            if entry.created_at > existing {
                lastActivityByRoot[rootId] = entry.created_at
            }
        }
    }

    /// Latest activity in `root`'s thread (its own creation at minimum).
    func lastActivity(of root: Entry) -> Date {
        lastActivityByRoot[root.id] ?? root.created_at
    }

    func descendants(of rootId: UUID) -> Int {
        descendantCount[rootId] ?? 0
    }
}

// MARK: - Snippet

/// A compact preview built around the strongest matching phrase, with the
/// actually-matched character ranges (offsets into `text`) for highlighting.
/// Offsets — not String.Index — so the value is trivially Equatable/Sendable
/// and safe to carry across actors.
nonisolated struct SearchSnippet: Equatable, Sendable {
    let text: String
    let highlights: [Range<Int>]
}

// MARK: - Results

/// One exact match with its authorized root context and source snippet.
nonisolated struct SearchResultItem: Identifiable, Equatable, Sendable {
    let entry: Entry
    let snippet: SearchSnippet
    /// The thought this match lives in (== entry.id for root matches).
    let rootId: UUID
    let collectionId: UUID?
    let collectionName: String?
    let score: Double
    var root: Entry?
    var authorName: String?
    var sourceLabel: String?

    var id: UUID { entry.id }
    var isComment: Bool { entry.parent_id != nil }
}

nonisolated struct SearchResultGroup: Identifiable, Equatable, Sendable {
    let id: UUID
    let matches: [SearchResultItem]

    static func grouping(_ results: [SearchResultItem]) -> [Self] {
        var ids: [UUID] = []
        var grouped: [UUID: [SearchResultItem]] = [:]
        for item in results {
            if grouped[item.rootId] == nil { ids.append(item.rootId) }
            grouped[item.rootId, default: []].append(item)
        }
        return ids.map { Self(id: $0, matches: grouped[$0, default: []]) }
    }
}

nonisolated struct SearchCollectionResult: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let parentName: String?
}

/// The atomic output of one query evaluation. Swapped in wholesale — the UI
/// never renders a partial or intermediate state.
nonisolated struct SearchResultSet: Equatable, Sendable {
    let query: String
    let results: [SearchResultItem]
    /// Near-miss candidates, never interleaved with true matches. Max ~3.
    let possible: [SearchResultItem]
    var collections: [SearchCollectionResult] = []
    var clarification: String?

    var isEmpty: Bool { results.isEmpty && possible.isEmpty && collections.isEmpty }

    func preservingOrder(from previous: Self) -> Self {
        let fresh = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })
        var stable = previous.results.compactMap { fresh[$0.id] }
        let survivors = Set(stable.map(\.id))
        stable += results.filter { !survivors.contains($0.id) }
        return Self(query: query, results: stable, possible: possible,
                    collections: collections, clarification: clarification)
    }

    static let none = SearchResultSet(query: "", results: [], possible: [])
}
