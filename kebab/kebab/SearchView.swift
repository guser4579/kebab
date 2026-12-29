import SwiftUI

/// Search: a suspended workspace pushed over the feed. The push transition,
/// header geometry, and swipe-back are unchanged from the previous
/// implementation; the field — not a title — is the screen's identity.
///
/// Three states:
///   1. field unfocused, query empty  → Explore tiles (lenses over the corpus,
///                                      plus Random) above Recent Activity
///                                      (resume stack)
///   2. field focused, query empty    → Recent Searches
///   3. query has ≥ 1 character       → live results (local, instantaneous)
struct SearchView: View {

    let workspace: SearchWorkspace
    @ObservedObject var feedViewModel: FeedViewModel

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            SearchHeaderView(
                field: workspace.field,
                isFieldFocused: $isFieldFocused,
                onBack: { dismiss() },
                onSubmit: { workspace.recordSubmit() }
            )

            SearchContentView(
                workspace: workspace,
                results: workspace.results,
                recentSearches: workspace.recentSearches,
                recentActivity: workspace.recentActivity,
                corpus: workspace.corpus,
                lenses: workspace.lenses,
                feedViewModel: feedViewModel,
                isFieldFocused: isFieldFocused
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Style.Color.background)
        .foregroundColor(Style.Color.primaryText)
        .ignoresSafeArea(edges: .top)
        .background(Style.Color.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
    }
}

// MARK: - Header

/// Back + field. Observes only the field model, so keystrokes never
/// invalidate the content below.
private struct SearchHeaderView: View {

    @ObservedObject var field: SearchFieldModel
    var isFieldFocused: FocusState<Bool>.Binding
    let onBack: () -> Void
    let onSubmit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 60)

            // One navigation row: chevron + field, chevron centered against
            // the field. The push/pop behavior itself is unchanged.
            HStack(spacing: 12) {
                Button {
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Style.Color.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")

                searchField
            }
            .padding(.horizontal, Style.Spacing.x4)

            Color.clear
                .frame(height: 16)

            Rectangle()
                .fill(Style.Color.separator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .background(Style.Color.background)
    }

    private var searchField: some View {
        TextField(
            "",
            text: $field.query,
            prompt: Text("Search your thoughts")
                .font(Style.Typography.body())
                .foregroundColor(Style.Color.tertiary)
        )
        .font(Style.Typography.body())
        .foregroundColor(Style.Color.primaryText)
        .tint(Style.Color.composerSend)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .lineLimit(1)
        .focused(isFieldFocused)
        .submitLabel(.search)
        .onSubmit { onSubmit() }
        .accessibilityLabel("Search your thoughts")
        .accessibilityIdentifier("search-thoughts-field")
        .padding(.leading, Style.Spacing.x4)
        .padding(.trailing, Style.Spacing.x4 + Style.Icon.grid)
        .padding(.vertical, Style.Spacing.x3)
        .background(Style.Color.composerBackground)
        .clipShape(Capsule())
        .overlay(alignment: .trailing) {
            if !field.query.isEmpty {
                // X: clears the query, keeps the keyboard — landing on
                // Recent Searches (state 2), never ending the session.
                Button {
                    field.query = ""
                    isFieldFocused.wrappedValue = true
                } label: {
                    Icon("close", glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .padding(.trailing, Style.Spacing.base)
            }
        }
    }
}

// MARK: - Explore navigation

/// Programmatic pushes from the Explore row: Random lands on a thought drawn
/// at tap time; every other tile opens its lens list.
private enum SearchExploreRoute: Hashable {
    case thought(Entry)
    case lens(SearchTile)
    case recentActivity

    func hash(into hasher: inout Hasher) {
        switch self {
        case .thought(let entry):
            hasher.combine(0)
            hasher.combine(entry.id)
        case .lens(let tile):
            hasher.combine(1)
            hasher.combine(tile)
        case .recentActivity:
            hasher.combine(2)
        }
    }
}

// MARK: - Content (three states)

private struct SearchContentView: View {

    let workspace: SearchWorkspace
    @ObservedObject var results: SearchResultsModel
    @ObservedObject var recentSearches: RecentSearchesStore
    @ObservedObject var recentActivity: RecentActivityStore
    @ObservedObject var corpus: SearchCorpusStore
    @ObservedObject var lenses: SearchLensModel
    let feedViewModel: FeedViewModel
    let isFieldFocused: Bool

    @State private var exploreRoute: SearchExploreRoute?

    private let tileWidth: CGFloat = 156
    @ScaledMetric(relativeTo: .subheadline) private var tileHeight: CGFloat = 88
    private let tileSpacing: CGFloat = 8

    var body: some View {
        Group {
            if results.hasActiveQuery {
                resultsList
            } else if isFieldFocused {
                recentSearchesList
            } else {
                recentActivityList
            }
        }
        .onAppear {
            workspace.surfaceDidAppear()
        }
        .navigationDestination(item: $exploreRoute) { route in
            switch route {
            case .thought(let entry):
                SearchEntryDestination(entry: entry, rootID: entry.id, feedViewModel: feedViewModel)
            case .lens(let tile):
                SearchLensListView(
                    tile: tile,
                    workspace: workspace,
                    feedViewModel: feedViewModel
                )
            case .recentActivity:
                VStack(spacing: 0) {
                    RecentSearchActivityHeader()
                    ScrollView { recentActivitySection(showHeading: false) }
                }
                .background(Style.Color.background.ignoresSafeArea())
                .ignoresSafeArea(edges: .top)
                .navigationBarBackButtonHidden(true)
                .enablesSwipeBack()
            }
        }
    }

    // MARK: - State 3 · Live results

    private var displayResults: [SearchResultItem] {
        guard let refinement = results.collectionRefinement else {
            return results.resultSet.results
        }
        return results.resultSet.results.filter { $0.collectionId == refinement }
    }

    /// Refinement surfaces only when breadth makes it useful, and only
    /// collections actually represented in the current result set.
    private var showsRefinement: Bool {
        results.resultSet.results.count >= 8 && results.resultSet.facets.count >= 2
    }

    private var resultsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if showsRefinement {
                    refinementRow
                }

                searchRetry
                if results.resultSet.isEmpty {
                    // "No matches" only when evaluation for the CURRENT query
                    // has definitively come back empty — never while a fresh
                    // query is still evaluating (no false-negative flash).
                    if !results.resultSet.query.isEmpty,
                       results.resultSet.query == workspace.effectiveQuery {
                        Text(corpus.hasSnapshot ? "No matches" : (corpus.refreshFailed ? "Couldn’t load search" : "Loading entries…"))
                            .font(Style.Typography.body())
                            .foregroundColor(Style.Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 120)
                    }
                } else {
                    ForEach(displayResults) { item in
                        row(for: item)
                    }

                    if !results.resultSet.possible.isEmpty && results.collectionRefinement == nil {
                        Text("Possible matches")
                            .font(Style.Typography.meta())
                            .foregroundColor(Style.Color.secondary)
                            .padding(.horizontal, Style.Layout.entryContentPadding)
                            .padding(.top, 24)
                            // A section heading attaches to its content: the
                            // first row's own 16pt inset minus this pull-up
                            // leaves ~8pt under the overline, while the
                            // larger gap stays above it.
                            .padding(.bottom, -8)

                        ForEach(results.resultSet.possible) { item in
                            row(for: item)
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func row(for item: SearchResultItem) -> some View {
        SearchResultRowView(
            item: item,
            reacquisitionEntryId: results.reacquisitionEntryId,
            feedViewModel: feedViewModel,
            onOpen: { entryId in
                workspace.noteOpened(entryId: entryId)
            },
            onReacquisitionShown: {
                results.reacquisitionEntryId = nil
            }
        )
    }

    /// Refinement pills reuse the sub-collection chip language: ink fill with
    /// inverted text when selected; white fill with Kebab's quiet border when
    /// not. No Search-specific chip style.
    private var refinementRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Style.Spacing.x2) {
                ForEach(results.resultSet.facets) { facet in
                    let isActive = results.collectionRefinement == facet.collectionId
                    Button {
                        results.collectionRefinement = isActive ? nil : facet.collectionId
                    } label: {
                        Text(facet.name.collectionCompactDisplayName)
                            .font(Style.Typography.pill(selected: isActive))
                            .foregroundColor(
                                isActive ? Style.Color.composerSendForeground : Style.Color.secondary
                            )
                            .lineLimit(1)
                            .padding(.horizontal, Style.Spacing.x3)
                            .frame(height: 32)
                            .background(
                                Capsule()
                                    .fill(isActive ? Style.Color.composerSend : Style.Color.composerBackground)
                                    .overlay(
                                        Capsule().stroke(
                                            isActive ? SwiftUI.Color.clear : Style.Color.separator,
                                            lineWidth: 1
                                        )
                                    )
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Style.Spacing.x4)
        }
        .padding(.vertical, Style.Spacing.x3)
    }

    // MARK: - State 2 · Recent Searches

    private var recentSearchesList: some View {
        Group {
            if recentSearches.items.isEmpty {
                recentActivityList
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        sectionHeader(title: "Recent searches")

                        ForEach(recentSearches.items) { item in
                            recentSearchRow(item)
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }

    /// Quiet section heading shared by the two landing states — the surface
    /// names itself; rows stay lightweight.
    private func sectionHeader(title: String, trailing: (() -> AnyView)? = nil) -> some View {
        HStack(alignment: .center) {
            Text(title)
                .font(Style.Typography.face(16, .medium))
                .foregroundColor(Style.Color.primaryText)

            Spacer(minLength: 0)

            if let trailing {
                trailing()
            }
        }
        .padding(.horizontal, Style.Spacing.x4)
        .padding(.top, Style.Spacing.x4)
        .padding(.bottom, Style.Spacing.x2)
    }

    private func recentSearchRow(_ item: RecentSearch) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Button {
                    // Re-runs immediately: the query pipeline reacts to the
                    // field change; the keyboard stays as it is.
                    workspace.field.query = item.query
                } label: {
                    Text(item.query)
                        .font(Style.Typography.body())
                        .foregroundColor(Style.Color.primaryText)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    recentSearches.delete(id: item.id)
                } label: {
                    Icon("close", glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.secondary)
                }
            }
            .padding(.horizontal, Style.Spacing.x4)
            .padding(.vertical, Style.Spacing.x3)

            Rectangle()
                .fill(Style.Color.separator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: - State 1 · Recent Activity

    /// Items resolvable against the corpus (deleted thoughts drop away).
    private var resolvedActivityItems: [(item: RecentActivityItem, root: Entry)] {
        // Reading corpus.revision ties this to index updates.
        _ = corpus.revision
        return recentActivity.items.compactMap { item in
            guard let root = corpus.entry(id: item.rootId), root.parent_id == nil,
                  !root.isContentHidden, !root.isTombstone else { return nil }
            return (item, root)
        }
    }

    private var recentActivityList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                searchRetry
                exploreSection
                recentActivitySection(showHeading: true)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var searchRetry: some View {
        if corpus.refreshFailed {
            Button("Retry search sync") { Task { await corpus.refreshIfNeeded() } }
                .font(Style.Typography.meta())
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    @ViewBuilder
    private func recentActivitySection(showHeading: Bool) -> some View {
        let resolved = resolvedActivityItems
        if showHeading {
            sectionHeader(title: "Recent activity") {
                AnyView(resolved.isEmpty ? nil : clearActivityButton)
            }
        } else if !resolved.isEmpty {
            clearActivityButton
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, Style.Spacing.x4)
        }

        if resolved.isEmpty {
            Text(corpus.hasSnapshot ? "Nothing recent yet" : (corpus.refreshFailed ? "Couldn’t load search" : "Loading entries…"))
                .font(Style.Typography.body())
                .foregroundStyle(Style.Color.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Style.Spacing.x4)
        } else {
            ForEach(resolved, id: \.item.id) { pair in
                activityRow(pair.item, root: pair.root)
            }
        }
    }

    private var clearActivityButton: some View {
        Button("Clear") { recentActivity.clear() }
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
    }

    private func activityRow(_ item: RecentActivityItem, root: Entry) -> some View {
        // Exact-context restoration: a deeply nested comment reopens that
        // comment; anything else reopens the thought.
        let context = item.contextEntryId != item.rootId
            ? corpus.entry(id: item.contextEntryId)
            : nil

        return VStack(spacing: 0) {
            ZStack(alignment: .leading) {
                NavigationLink(destination: activityDestination(root: root, context: context)) {
                    Color.clear
                        .contentShape(Rectangle())
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(item.kind.label) · \(Style.Timestamp.relative(for: item.date))")
                        .font(Style.Typography.meta())
                        .foregroundColor(Style.Color.secondary)
                        .lineLimit(1)

                    // Same checklist-aware renderer as results (no highlights
                    // here) — markers never leak as raw text.
                    SearchSnippetView(
                        snippet: SearchSnippet(
                            text: SearchDisplay.previewText(for: root),
                            highlights: []
                        ),
                        maxSourceLines: 2,
                        perLineLimit: 1
                    )
                }
                .allowsHitTesting(false)
            }
            .padding(.horizontal, Style.Spacing.x4)
            .padding(.vertical, Style.Spacing.x3)

            Rectangle()
                .fill(Style.Color.separator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: State 1 · Explore

    /// Two-row, column-major tile grid scrolling sideways; the cut-off third
    /// column hints that there's more.
    private var exploreSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader(title: "Explore")

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(
                    rows: [
                        GridItem(.fixed(tileHeight), spacing: tileSpacing),
                        GridItem(.fixed(tileHeight), spacing: tileSpacing)
                    ],
                    spacing: tileSpacing
                ) {
                    ForEach(SearchLenses.shortcuts(from: lenses.tiles)) { tile in
                        SearchTileView(tile: tile, width: tileWidth, height: tileHeight) {
                            open(tile)
                        }
                    }
                }
                .padding(.horizontal, Style.Spacing.x4)
            }
            .frame(height: tileHeight * 2 + tileSpacing)
            .accessibilityIdentifier("search-explore")
        }
    }

    private func open(_ tile: SearchTile) {
        if tile.id == "recentActivity" {
            exploreRoute = .recentActivity
            return
        }
        switch tile.behavior {
        case .random:
            guard let entry = workspace.drawRandom(from: tile) else {
                exploreRoute = .lens(tile)
                return
            }
            workspace.noteOpened(entryId: entry.id)
            exploreRoute = .thought(entry)
        case .list:
            exploreRoute = .lens(tile)
        }
    }

    private func activityDestination(root: Entry, context: Entry?) -> some View {
        SearchEntryDestination(entry: context ?? root, rootID: root.id, feedViewModel: feedViewModel)
    }

    private func resignKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
    }
}


private struct RecentSearchActivityHeader: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DetailHeaderBar(title: "Recent activity", onBack: { dismiss() })
    }
}
