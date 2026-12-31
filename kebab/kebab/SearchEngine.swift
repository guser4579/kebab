import Foundation
import NaturalLanguage

/// Account-scoped in-memory index. Search evaluation and embedding calls stay
/// on its actor. The index stores no independent copies on disk.
actor SearchEngine {
    private struct Token {
        let text: String
        let start: Int
        let end: Int
    }

    private struct Document {
        let entry: Entry
        let root: Entry
        let text: String
        let body: [Token]
        let metadata: [Token]
        let source: String?
        let sourceTokens: [Token]
        let authorName: String?
        let collectionID: UUID?
        let collectionPath: String?
        let people: [UUID]
        let activity: Date
        let kinds: Set<SearchFilters.Content>
    }

    private struct Hit {
        let document: Document
        let quality: Double
        let highlights: [Range<Int>]
        let tier: Tier
    }

    private enum Tier: Double {
        case possible = 0, conceptual = 500, expanded = 1_000, lexical = 2_000, phrase = 3_000
    }

    private var documents: [Document] = []
    private var lexicon: Set<String> = []
    private var collectionNames: [UUID: String] = [:]
    private var collectionParents: [UUID: UUID] = [:]
    private lazy var sentenceModel = NLEmbedding.sentenceEmbedding(for: .english)

    func update(snapshot: SearchCorpusSnapshot) {
        collectionNames = snapshot.collectionNames
        collectionParents = snapshot.collectionParents
        let visible = snapshot.entries.filter { !$0.isContentHidden && !$0.isTombstone }
        let roots = Dictionary(visible.filter { $0.parent_id == nil }.map { ($0.id, $0) },
                               uniquingKeysWith: { first, _ in first })
        var activity: [UUID: Date] = [:]
        var authorsByRoot: [UUID: [UUID: String]] = [:]
        for row in visible {
            let id = row.root_id ?? row.id
            if let value = row.identity?.author.name {
                authorsByRoot[id, default: [:]][row.user_id] = value
            }
            activity[id] = max(activity[id] ?? .distantPast, row.updated_at ?? row.created_at)
        }

        documents = visible.compactMap { row in
            let rootID = row.root_id ?? row.id
            guard let root = roots[rootID] else { return nil }
            let collection = snapshot.membership[rootID] ?? root.collection_id
            let parent = collection.flatMap { snapshot.collectionParents[$0] }
            let path = [parent, collection].compactMap { $0.flatMap { snapshot.collectionNames[$0] } }
            let ownName = row.user_id == snapshot.viewerID ? snapshot.viewerName ?? "You" : nil
            let author = ownName ?? row.identity?.author.name
            let roster = snapshot.participants[rootID] ?? []
            let authorLabels = authorsByRoot[rootID, default: [:]]
            let people = Set(roster.compactMap(\.person_id) + Array(authorLabels.keys) + [root.user_id, row.user_id])
            let link = row.linkAttachment
            let domain = link.flatMap { URL(string: $0.url)?.host }
            let files = row.fileAttachments.compactMap { $0.file?.name }
            let text = Markup.plainText(row.content)
            var kinds: Set<SearchFilters.Content> = []
            if link != nil { kinds.formUnion([.link, .attachment]) }
            if !row.imageAttachments.isEmpty { kinds.formUnion([.image, .attachment]) }
            if !row.fileAttachments.isEmpty { kinds.insert(.attachment) }
            if Checklist.hasChecklist(row.content) { kinds.insert(.checklist) }
            let attachmentType = Self.attachmentLabel(kinds)
            let source = link?.title ?? domain ?? files.first ?? (attachmentType.isEmpty ? nil : attachmentType)
            let metadata = ([link?.title, domain, link?.xPostSource?.searchableText, author,
                             row.identity?.sharer?.name].compactMap { $0 } + files + path
                + roster.map(\.name) + Array(authorLabels.values)
                + kinds.map(\.rawValue) + [attachmentType]).joined(separator: " ")
            return Document(entry: row, root: root, text: text, body: Self.tokenize(text),
                            metadata: Self.tokenize(metadata), source: source,
                            sourceTokens: source.map(Self.tokenize) ?? [], authorName: author,
                            collectionID: collection, collectionPath: path.isEmpty ? nil : path.joined(separator: " / "),
                            people: Array(people), activity: activity[rootID] ?? root.created_at, kinds: kinds)
        }
        lexicon = Set(documents.flatMap { ($0.body + $0.metadata).map(\.text) })
    }

    func search(rawQuery: String, filters: SearchFilters = .init()) -> SearchResultSet {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty || filters.hasContentFilters else { return .none }

        let plan = Self.interpret(query: query)
        let terms = Array(plan.terms.prefix(16))
        let semanticTerms = terms.map(Self.relatedWords)
        let scores = terms.enumerated().map { index, term in
            var candidates: [String: Double] = [:]
            for word in lexicon {
                var score = Self.tokenScore(term: term, token: word)
                if score == 0, semanticTerms[index].contains(word) { score = 42 }
                if score > 0 { candidates[word] = score }
            }
            return candidates
        }
        var hits: [Hit] = []
        var possible: [Hit] = []
        for (index, doc) in documents.enumerated() {
            if index.isMultiple(of: 32), Task.isCancelled { return .none }
            guard allows(doc, filters: filters, window: plan.window) else { continue }
            if plan.typeFilter == .link && !doc.kinds.contains(.link) { continue }
            if plan.typeFilter == .comment && doc.entry.parent_id == nil { continue }
            if query.isEmpty || terms.isEmpty && plan.window != nil {
                hits.append(Hit(document: doc, quality: 0, highlights: [], tier: .lexical))
                continue
            }
            if terms.count >= 2, let range = doc.text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
                let lower = doc.text.distance(from: doc.text.startIndex, to: range.lowerBound)
                let upper = doc.text.distance(from: doc.text.startIndex, to: range.upperBound)
                hits.append(Hit(document: doc, quality: lower == 0 ? 100 : 95, highlights: [lower..<upper], tier: .phrase))
                continue
            }

            var matched = 0
            var total = 0.0
            var weakest = 100.0
            var highlights: [Range<Int>] = []
            for dictionary in scores {
                var best = 0.0
                var winningToken: Token?
                for token in doc.body {
                    let score = dictionary[token.text, default: 0]
                    if score > best { best = score; winningToken = token }
                    if best == 100 { break }
                }
                if best < 90 {
                    for token in doc.metadata {
                        let score = dictionary[token.text, default: 0] * 0.9
                        if score > best { best = score; winningToken = nil }
                    }
                }
                guard best > 0 else { continue }
                matched += 1
                total += best
                weakest = min(weakest, best)
                if let token = winningToken { highlights.append(token.start..<token.end) }
            }
            guard matched > 0, !terms.isEmpty else { continue }
            let average = total / Double(terms.count)
            highlights = Array(Set(highlights)).sorted { $0.lowerBound < $1.lowerBound }
            if matched == terms.count {
                let tier: Tier = weakest >= 54 ? .lexical : .expanded
                hits.append(Hit(document: doc, quality: average, highlights: highlights, tier: tier))
            } else if terms.count - matched <= 2, average >= 28 {
                possible.append(Hit(document: doc, quality: average, highlights: highlights, tier: .possible))
            }
        }

        // An uncommon literal cue limits the semantic pass. The model
        // compares a bounded set of sources and never sends text off device.
        possible.sort { precedes($0, $1, sort: .match) }
        if hits.isEmpty, terms.count >= 3, !possible.isEmpty,
           let model = sentenceModel, let queryVector = model.vector(for: query) {
            var promoted: Set<UUID> = []
            for candidate in possible.prefix(16) where candidate.quality >= 34 && !candidate.highlights.isEmpty {
                if Task.isCancelled { return .none }
                let text = makeContext(for: candidate)
                guard let vector = model.vector(for: text),
                      Self.cosine(queryVector, vector) >= 0.36 else { continue }
                hits.append(Hit(document: candidate.document, quality: candidate.quality,
                                highlights: candidate.highlights, tier: .conceptual))
                promoted.insert(candidate.document.entry.id)
            }
            possible.removeAll { promoted.contains($0.document.entry.id) }
        }

        let results = hits.sorted { precedes($0, $1, sort: filters.sort) }.map { makeItem($0, scores: scores) }
        let confirmed = Set(results.map(\.rootId))
        let alternatives = possible.filter { !confirmed.contains($0.document.root.id) }.prefix(6).map {
            makeItem($0, scores: scores)
        }
        let collections = collectionResults(for: terms, scope: filters.collectionID)
        let refinement = results.isEmpty && terms.count > 1
            ? terms.max { left, right in
                let leftCount = possible.reduce(0) {
                    $0 + ($1.document.body.contains(where: { $0.text == left }) ? 1 : 0)
                }
                let rightCount = possible.reduce(0) {
                    $0 + ($1.document.body.contains(where: { $0.text == right }) ? 1 : 0)
                }
                return leftCount < rightCount
            } : nil
        let correction = results.first.flatMap { hit in
            terms.count == 1 && hit.score < Tier.lexical.rawValue
                ? Self.tokenize(hit.snippet.text).map(\.text).first {
                    $0 != terms[0] && Self.tokenScore(term: terms[0], token: $0) == 30
                } : nil
        }
        return SearchResultSet(query: query, results: results, possible: alternatives,
                               collections: collections, clarification: correction ?? refinement)
    }

    private func allows(_ doc: Document, filters: SearchFilters, window: DateInterval?) -> Bool {
        if let scope = filters.collectionID, !insideCollection(doc.collectionID, scope: scope) { return false }
        if let window, !window.contains(doc.entry.created_at) { return false }
        if filters.object == .entries && doc.entry.parent_id != nil { return false }
        if filters.object == .comments && doc.entry.parent_id == nil { return false }
        if filters.audience == .personal && doc.root.share_context_id != nil { return false }
        if filters.audience == .shared && doc.root.share_context_id == nil { return false }
        if filters.content != .any && !doc.kinds.contains(filters.content) { return false }
        if let person = filters.personID {
            if filters.personRole == .author && doc.entry.user_id != person { return false }
            if filters.personRole == .participant && !doc.people.contains(person) { return false }
        }
        if filters.from != nil || filters.until != nil {
            let date: Date?
            switch filters.dateField {
            case .created: date = doc.entry.created_at
            case .edited: date = doc.entry.updated_at.flatMap { $0 > doc.entry.created_at ? $0 : nil }
            case .activity: date = doc.activity
            }
            guard let date else { return false }
            if let from = filters.from, date < from { return false }
            if let until = filters.until, date >= until { return false }
        }
        return true
    }

    private func insideCollection(_ id: UUID?, scope: UUID) -> Bool {
        guard let id else { return false }
        return id == scope || collectionParents[id] == scope
    }

    private func collectionResults(for terms: [String], scope: UUID?) -> [SearchCollectionResult] {
        guard !terms.isEmpty else { return [] }
        return collectionNames.compactMap { id, name in
            if let scope, !insideCollection(id, scope: scope) { return nil }
            let parent = collectionParents[id].flatMap { collectionNames[$0] }
            let own = Self.tokenize(name).map(\.text)
            let path = own + Self.tokenize(parent ?? "").map(\.text)
            guard terms.contains(where: { t in own.contains { Self.tokenScore(term: t, token: $0) >= 30 } }),
                  terms.allSatisfy({ t in path.contains { Self.tokenScore(term: t, token: $0) >= 30 } }) else { return nil }
            return SearchCollectionResult(id: id, name: name, parentName: parent)
        }.sorted {
            let order = $0.name.localizedCaseInsensitiveCompare($1.name)
            return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
        }
    }

    private func precedes(_ left: Hit, _ right: Hit, sort: SearchFilters.Sort) -> Bool {
        let a = left.document
        let b = right.document
        switch sort {
        case .match: break
        case .newest: if a.entry.created_at != b.entry.created_at { return a.entry.created_at > b.entry.created_at }
        case .oldest: if a.entry.created_at != b.entry.created_at { return a.entry.created_at < b.entry.created_at }
        case .edited:
            let editA = a.entry.updated_at ?? a.entry.created_at
            let editB = b.entry.updated_at ?? b.entry.created_at
            if editA != editB { return editA > editB }
        case .active: if a.activity != b.activity { return a.activity > b.activity }
        }
        if left.tier != right.tier { return left.tier.rawValue > right.tier.rawValue }
        if left.quality != right.quality { return left.quality > right.quality }
        return a.entry.id.uuidString < b.entry.id.uuidString
    }

    private func makeContext(for hit: Hit) -> String {
        let text = Self.makeSnippet(content: hit.document.text, highlights: hit.highlights).text
        return text.isEmpty ? hit.document.source ?? "" : text
    }

    private func makeItem(_ hit: Hit, scores: [[String: Double]]) -> SearchResultItem {
        let doc = hit.document
        let sourceMatches = hit.highlights.isEmpty ? doc.sourceTokens.compactMap { token in
            scores.contains { $0[token.text, default: 0] > 0 } ? token.start..<token.end : nil
        } : []
        let showsSource = !sourceMatches.isEmpty || doc.body.isEmpty
        let snippet = showsSource
            ? Self.makeSnippet(content: doc.source ?? doc.text, highlights: sourceMatches)
            : Self.makeSnippet(content: doc.text, highlights: hit.highlights)
        return SearchResultItem(entry: doc.entry, snippet: snippet, rootId: doc.root.id,
                                collectionId: doc.collectionID, collectionName: doc.collectionPath,
                                score: hit.tier.rawValue + hit.quality, root: doc.root,
                                authorName: doc.authorName, sourceLabel: showsSource ? nil : doc.source)
    }

    private static func attachmentLabel(_ kinds: Set<SearchFilters.Content>) -> String {
        if kinds.contains(.image) { return "Photo" }
        if kinds.contains(.link) { return "Link" }
        if kinds.contains(.attachment) { return "Attachment" }
        return ""
    }

    private static func cosine(_ left: [Double], _ right: [Double]) -> Double {
        guard left.count == right.count else { return 0 }
        var dot = 0.0, l2 = 0.0, r2 = 0.0
        for (l, r) in zip(left, right) {
            dot += l * r
            l2 += l * l
            r2 += r * r
        }
        guard l2 > 0, r2 > 0 else { return 0 }
        return dot / (l2 * r2)
    }

    private static let concepts: [Set<String>] = [
        ["process", "workflow", "procedure", "system", "pipeline"],
        ["autonomous", "autonomy", "independent", "independently", "self-directed", "delegate", "delegation"],
        ["automate", "automation", "automatic", "streamline"],
        ["trip", "travel", "vacation", "holiday", "itinerary"],
        ["joke", "funny", "humor", "humour", "comedy"],
        ["quote", "quotation", "excerpt", "passage"],
        ["memory", "remember", "recollection", "childhood"],
        ["photo", "image", "picture", "photograph"],
        ["idea", "concept", "thought", "conceptual"],
        ["plan", "planning", "outline", "strategy"],
        ["list", "checklist", "tasks", "todos"]
    ]

    private static func relatedWords(_ term: String) -> Set<String> {
        concepts.reduce(into: []) { words, group in
            if group.contains(term) { words.formUnion(group) }
        }
    }

    // MARK: - Interpretation (constrained, high-confidence only)

    private enum TypeFilter { case link, comment }

    private struct QueryPlan {
        let terms: [String]
        let typeFilter: TypeFilter?
        let window: DateInterval?
    }

    private static let stopwords: Set<String> = [
        "a", "an", "the", "i", "my", "me", "of", "in", "on", "at", "to",
        "from", "about", "for", "with", "that", "this", "it", "is", "was",
        "and", "or", "saved", "wrote", "how", "where", "could", "would",
        "make", "making", "more", "want", "find", "thing", "something", "idea"
    ]

    private static let monthNames = [
        "january": 1, "february": 2, "march": 3, "april": 4, "may": 5,
        "june": 6, "july": 7, "august": 8, "september": 9, "october": 10,
        "november": 11, "december": 12
    ]

    private static let seasonStartMonth = [
        "spring": 3, "summer": 6, "fall": 9, "autumn": 9, "winter": 12
    ]

    private static func interpret(query: String) -> QueryPlan {
        let allTokens = tokenize(fold(query)).map(\.text)
        let significant = allTokens.filter { !stopwords.contains($0) }
        // Nothing but stopwords: search the words as typed.
        let baseTerms = significant.isEmpty ? allTokens : significant

        var window: DateInterval?
        var typeFilter: TypeFilter?
        var consumed = Set<Int>()

        let calendar = Calendar.current
        let now = Date()

        var i = 0
        while i < baseTerms.count {
            let token = baseTerms[i]
            let next = i + 1 < baseTerms.count ? baseTerms[i + 1] : nil

            if window == nil {
                if token == "yesterday" {
                    let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -1, to: now)!)
                    window = DateInterval(start: start, duration: 86_400)
                    consumed.insert(i)
                } else if token == "last", let next {
                    var matched = true
                    switch next {
                    case "week":
                        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now)!
                        window = DateInterval(start: thisWeek.start.addingTimeInterval(-7 * 86_400), end: thisWeek.start)
                    case "month":
                        let thisMonth = calendar.dateInterval(of: .month, for: now)!
                        let prev = calendar.date(byAdding: .month, value: -1, to: thisMonth.start)!
                        window = DateInterval(start: prev, end: thisMonth.start)
                    case "year":
                        let thisYear = calendar.dateInterval(of: .year, for: now)!
                        let prev = calendar.date(byAdding: .year, value: -1, to: thisYear.start)!
                        window = DateInterval(start: prev, end: thisYear.start)
                    default:
                        if let startMonth = seasonStartMonth[next] {
                            window = previousSeason(startMonth: startMonth, calendar: calendar, now: now)
                        } else {
                            matched = false
                        }
                    }
                    if matched {
                        consumed.insert(i)
                        consumed.insert(i + 1)
                        i += 1
                    }
                } else if let month = monthNames[token] {
                    window = mostRecentMonth(month, calendar: calendar, now: now)
                    consumed.insert(i)
                } else if let year = Int(token), (2000...2035).contains(year), token.count == 4 {
                    var comps = DateComponents(); comps.year = year
                    if let start = calendar.date(from: comps) {
                        let end = calendar.date(byAdding: .year, value: 1, to: start)!
                        window = DateInterval(start: start, end: end)
                        consumed.insert(i)
                    }
                }
            }

            if typeFilter == nil {
                if token == "link" || token == "links" {
                    typeFilter = .link
                    consumed.insert(i)
                } else if token == "comment" || token == "comments" {
                    typeFilter = .comment
                    consumed.insert(i)
                }
            }

            i += 1
        }

        let remaining = baseTerms.enumerated()
            .filter { !consumed.contains($0.offset) }
            .map(\.element)

        if remaining.isEmpty, baseTerms.count == 1,
           let year = Int(baseTerms[0]), (2000...2035).contains(year) {
            return QueryPlan(terms: [], typeFilter: nil, window: window)
        }
        // A bare context word may be the source text the user remembers.
        guard !remaining.isEmpty, !consumed.isEmpty else {
            return QueryPlan(terms: baseTerms, typeFilter: nil, window: nil)
        }
        return QueryPlan(terms: remaining, typeFilter: typeFilter, window: window)
    }

    /// The most recent fully-or-partially elapsed occurrence of `month`.
    private static func mostRecentMonth(_ month: Int, calendar: Calendar, now: Date) -> DateInterval? {
        let currentYear = calendar.component(.year, from: now)
        let currentMonth = calendar.component(.month, from: now)
        let year = month <= currentMonth ? currentYear : currentYear - 1
        var comps = DateComponents(); comps.year = year; comps.month = month
        guard let start = calendar.date(from: comps),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// "Last <season>": the most recent completed occurrence of the season.
    private static func previousSeason(startMonth: Int, calendar: Calendar, now: Date) -> DateInterval? {
        let currentYear = calendar.component(.year, from: now)
        for yearOffset in 0...2 {
            var comps = DateComponents()
            comps.year = currentYear - yearOffset
            comps.month = startMonth
            guard let start = calendar.date(from: comps),
                  let end = calendar.date(byAdding: .month, value: 3, to: start) else { continue }
            if end <= now {
                return DateInterval(start: start, end: end)
            }
        }
        return nil
    }

    // MARK: - Matching primitives

    private static func tokenScore(term: String, token: String) -> Double {
        if token == term { return 100 }
        if token.hasPrefix(term) || (term.count >= 4 && stem(token) == stem(term)) { return 60 }
        if term.count >= 5, abs(term.count - token.count) <= 1,
           withinOneEdit(term, token) {
            return 30
        }
        return 0
    }

    private static func stem(_ word: String) -> String {
        guard word.count >= 5 else { return word }
        if word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
        for suffix in ["ing", "ed", "s"] where word.hasSuffix(suffix) {
            return String(word.dropLast(suffix.count))
        }
        return word
    }

    /// True when `a` and `b` are within Levenshtein distance 1.
    private static func withinOneEdit(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let aChars = Array(a), bChars = Array(b)
        if abs(aChars.count - bChars.count) > 1 { return false }
        var i = 0, j = 0, edits = 0
        while i < aChars.count && j < bChars.count {
            if aChars[i] == bChars[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if aChars.count == bChars.count, i + 1 < aChars.count,
               aChars[i] == bChars[j + 1], aChars[i + 1] == bChars[j] {
                i += 2
                j += 2
            } else if aChars.count == bChars.count {
                i += 1; j += 1                       // substitution
            } else if aChars.count > bChars.count {
                i += 1                               // deletion from a
            } else {
                j += 1                               // insertion into a
            }
        }
        edits += (aChars.count - i) + (bChars.count - j)
        return edits <= 1
    }

    // MARK: - Text processing

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    private static func tokenize(_ text: String) -> [Token] {
        guard !text.isEmpty else { return [] }
        var tokens: [Token] = []
        var offset = 0
        var lastIndex = text.startIndex
        text.enumerateSubstrings(
            in: text.startIndex..<text.endIndex,
            options: [.byWords, .localized]
        ) { substring, range, _, _ in
            guard let substring else { return }
            // Incremental offset tracking keeps tokenization linear.
            offset += text.distance(from: lastIndex, to: range.lowerBound)
            let length = text.distance(from: range.lowerBound, to: range.upperBound)
            tokens.append(Token(text: fold(substring), start: offset, end: offset + length))
            offset += length
            lastIndex = range.upperBound
        }
        return tokens
    }

    // MARK: - Snippets

    /// Character budget for a snippet window. Vertical truncation beyond this
    /// is the view's lineLimit; the budget just bounds what we hand it.
    private static let snippetBudget = 280

    /// Builds the preview around the strongest matching phrase — never
    /// defaulting to the beginning of a long text — while PRESERVING the
    /// source's line structure. Lists, checklists, and paragraph breaks
    /// survive into the result; windows are cut at line boundaries, and only
    /// a single overlong prose line is character-windowed within itself.
    private static func makeSnippet(content: String, highlights: [Range<Int>]) -> SearchSnippet {
        let chars = Array(content)

        // Short content: show it whole, structure intact.
        guard chars.count > snippetBudget + 40 else {
            return SearchSnippet(text: content, highlights: highlights)
        }

        // Line ranges over the whole content (empty lines included — they
        // are the paragraph spacing we're preserving).
        var lines: [Range<Int>] = []
        var lineStart = 0
        for (index, char) in chars.enumerated() where char.isNewline {
            lines.append(lineStart..<index)
            lineStart = index + 1
        }
        lines.append(lineStart..<chars.count)

        guard let anchor = highlights.first else {
            // No in-content highlight (attachment or collection-signal
            // match): head of the content, line-preserving.
            return lineWindow(chars: chars, lines: lines, around: 0, highlights: highlights)
        }

        let matchLineIndex = lines.firstIndex {
            $0.lowerBound <= anchor.lowerBound && anchor.lowerBound <= $0.upperBound
        } ?? 0

        // A single overlong prose line: window characters within that line.
        if lines[matchLineIndex].count > snippetBudget {
            return characterWindow(
                chars: chars,
                line: lines[matchLineIndex],
                anchor: anchor,
                highlights: highlights
            )
        }

        return lineWindow(chars: chars, lines: lines, around: matchLineIndex, highlights: highlights)
    }

    /// Whole-line window: the match line, at most one line of lead-in above,
    /// then following lines until the budget runs out.
    private static func lineWindow(
        chars: [Character],
        lines: [Range<Int>],
        around matchLineIndex: Int,
        highlights: [Range<Int>]
    ) -> SearchSnippet {
        var startIndex = matchLineIndex
        var used = lines[matchLineIndex].count
        if matchLineIndex > 0, used + lines[matchLineIndex - 1].count + 1 <= snippetBudget {
            startIndex = matchLineIndex - 1
            used += lines[matchLineIndex - 1].count + 1
        }
        var endIndex = matchLineIndex
        while endIndex + 1 < lines.count, used + lines[endIndex + 1].count + 1 <= snippetBudget {
            used += lines[endIndex + 1].count + 1
            endIndex += 1
        }

        let windowStart = lines[startIndex].lowerBound
        let windowEnd = lines[endIndex].upperBound
        var text = String(chars[windowStart..<windowEnd])
        var local = clip(highlights, to: windowStart..<windowEnd, shiftBy: windowStart)

        if startIndex > 0 {
            text = "… " + text
            local = local.map { ($0.lowerBound + 2)..<($0.upperBound + 2) }
        }
        if endIndex < lines.count - 1 {
            text += " …"
        }
        return SearchSnippet(text: text, highlights: local)
    }

    /// Character window inside one overlong line, snapped to word boundaries.
    private static func characterWindow(
        chars: [Character],
        line: Range<Int>,
        anchor: Range<Int>,
        highlights: [Range<Int>]
    ) -> SearchSnippet {
        let windowSize = 160
        var start = max(line.lowerBound, anchor.lowerBound - 50)
        if start > line.lowerBound {
            var probe = start
            let limit = max(line.lowerBound, start - 12)
            while probe > limit, chars[probe - 1] != " " { probe -= 1 }
            start = probe
        }
        var end = min(line.upperBound, start + windowSize)
        if end < line.upperBound {
            var probe = end
            let limit = min(line.upperBound, end + 12)
            while probe < limit, chars[probe] != " " { probe += 1 }
            end = probe
        }

        var text = String(chars[start..<end]).trimmingCharacters(in: .whitespaces)
        let leadingTrim = String(chars[start..<end]).prefix { $0 == " " }.count
        let base = start + leadingTrim
        var local = clip(highlights, to: base..<(base + text.count), shiftBy: base)

        if base > 0 {
            text = "… " + text
            local = local.map { ($0.lowerBound + 2)..<($0.upperBound + 2) }
        }
        if end < chars.count {
            text += " …"
        }
        return SearchSnippet(text: text, highlights: local)
    }

    private static func clip(
        _ highlights: [Range<Int>],
        to window: Range<Int>,
        shiftBy offset: Int
    ) -> [Range<Int>] {
        highlights.compactMap { range in
            let lower = max(range.lowerBound, window.lowerBound) - offset
            let upper = min(range.upperBound, window.upperBound) - offset
            guard lower < upper else { return nil }
            return lower..<upper
        }
    }
}
