import SwiftUI

enum SearchGeometry {
    static let chevronWidth: CGFloat = 8
    static let glyphToField: CGFloat = 24
    static let shortcutGap = Style.Spacing.x4
    static let backToFieldSpacing = Style.Layout.entryContentPadding + chevronWidth + glyphToField -
        Style.Icon.actionHit
    // close.svg is 24 units wide with its rightmost stroke at unit 19.
    static let clearGutter = Style.Layout.entryContentPadding - Style.Icon.glyphSmall * 5 / 24
}

struct SearchView: View {
    let workspace: SearchWorkspace
    let feedViewModel: FeedViewModel
    let openCollection: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            SearchHeaderView(field: workspace.field, isFieldFocused: $isFieldFocused,
                             onBack: { dismiss() }, onSubmit: workspace.recordSubmit)
            SearchContentView(workspace: workspace, feed: feedViewModel,
                              results: workspace.results, history: workspace.recentSearches,
                              corpus: workspace.corpus, openCollection: openCollection,
                              onDismissKeyboard: { isFieldFocused = false })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Style.Color.primaryText)
        .background(Style.Color.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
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
                .frame(height: Style.Layout.pageHeaderTopOffset)

            // One navigation row: chevron + field, chevron centered against
            // the field. The push/pop behavior itself is unchanged.
            HStack(spacing: SearchGeometry.backToFieldSpacing) {
                BackChevronButton(footprint: .search, action: onBack)
                    .accessibilityIdentifier("search-back")
                searchField
            }
            .padding(.trailing, Style.Layout.entryContentPadding)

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

private enum SearchRoute: Hashable {
    case result(UUID)
    case random
    case collections
    case recent(SearchRecentKind)
}

private struct SearchContentView: View {
    let workspace: SearchWorkspace
    let feed: FeedViewModel
    @ObservedObject var results: SearchResultsModel
    @ObservedObject var history: RecentSearchesStore
    @ObservedObject var corpus: SearchCorpusStore
    let openCollection: (UUID) -> Void
    let onDismissKeyboard: () -> Void

    @EnvironmentObject private var collections: CollectionsViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.partialSheets) private var sheets
    @State private var route: SearchRoute?
    @State private var target: PreparedSearchTarget?
    @State private var openTask: Task<Void, Never>?
    @State private var opening = false
    @State private var status: String?
    @State private var visibleQuery: String?
    @State private var filterAnchor: SearchFilterFacet?

    private var scopeName: String {
        guard let id = results.filters.collectionID else { return "All" }
        return collections.collections.first { $0.id == id }?.name ?? "Selected collection"
    }

    var body: some View {
        VStack(spacing: 0) {
            if results.hasActiveQuery || results.filters.collectionID != nil { refinements }
            if results.hasActiveQuery { resultList }
            else { landing }
        }
        .onAppear { workspace.surfaceDidAppear() }
        .onChange(of: route) { _, next in
            if next == nil { target = nil }
        }
        .onChange(of: results.filters) { _, _ in status = nil }
        .onChange(of: results.resultSet.query) { _, _ in status = nil }
        .onDisappear { openTask?.cancel() }
        .navigationDestination(item: $route) { destination in
            switch destination {
            case .result:
                if let target {
                    SearchResolvedView(target: target, corpus: corpus, feed: feed)
                }
            case .random:
                SearchRandomView(workspace: workspace, feed: feed, corpus: corpus)
            case .collections:
                SearchCollectionsView(model: collections, onSelect: openCollection)
            case .recent(let kind):
                SearchRecentsView(kind: kind, workspace: workspace, corpus: corpus, feed: feed)
            }
        }
    }

    private var landing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(SearchRecentKind.allCases) { kind in
                    SearchNavigationRow(title: kind.title, subtitle: nil, icon: kind.icon,
                                        density: .compact, mark: .landing) {
                        onDismissKeyboard()
                        route = .recent(kind)
                    }
                    .accessibilityIdentifier("search-recent-\(kind.rawValue)")
                }
                VStack(spacing: SearchGeometry.shortcutGap) {
                    SearchNavigationRow(title: "Random entry", subtitle: nil, icon: "shuffle",
                                        density: .compact, mark: .whiteShortcut, action: startRandom)
                        .accessibilityIdentifier("search-random")
                    SearchNavigationRow(title: "Collections", subtitle: nil, icon: "folder-01",
                                        density: .compact, mark: .whiteShortcut) {
                        onDismissKeyboard()
                        route = .collections
                    }
                    .accessibilityIdentifier("search-collections")
                }
                .padding(.top, SearchGeometry.shortcutGap)
                if !history.items.isEmpty {
                    Divider()
                        .accessibilityIdentifier("recent-search-divider")
                        .padding(.top, SearchGeometry.shortcutGap)
                    HStack {
                        Text("Recent searches")
                            .font(Style.Typography.meta())
                            .foregroundStyle(Style.Color.secondary)
                        Spacer()
                        Button("Clear") { history.clear() }
                            .font(Style.Typography.meta())
                            .frame(minHeight: Style.Icon.actionHit)
                            .accessibilityLabel("Clear recent searches")
                    }
                    .padding(.horizontal, Style.Spacing.x4)
                    .padding(.top, Style.Spacing.x4)
                    ForEach(history.items.prefix(5)) { item in
                        HStack {
                            Button { workspace.field.query = item.query } label: {
                                Text(item.query).font(Style.Typography.body())
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Button { history.delete(id: item.id) } label: {
                                Icon("close", glyphSize: Style.Icon.glyphSmall, gridSize: Style.Icon.glyphSmall)
                                    .foregroundStyle(Style.Color.secondary)
                                    .frame(width: 44, height: 44, alignment: .trailing)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(item.query) from recent searches")
                        }
                        .padding(.leading, Style.Layout.entryContentPadding)
                        .padding(.trailing, SearchGeometry.clearGutter)
                    }
                }
            }
            .padding(.vertical, Style.Spacing.x3)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var refinements: some View {
        let filters = results.filters
        return ScrollView(.horizontal) {
            HStack(spacing: Style.Spacing.x2) {
                ForEach(SearchFilterFacet.allCases) { facet in
                    let value = activeValue(for: facet, filters: filters)
                    SearchFilterChip(title: value ?? (facet == .collection ? "All" : facet.label),
                                     selected: value != nil) { showFilters(facet) }
                        .accessibilityLabel(facet == .collection ? "Scope, \(value ?? "All")" : facet.label)
                        .accessibilityValue(facet == .collection ? "" : value ?? (facet == .sort ? "Best match" : "Any"))
                        .accessibilityIdentifier(facet == .collection ? "search-scope" : "search-filter-\(facet.rawValue)")
                        .id(facet)
                    if facet == .collection, filters.collectionID != nil {
                        SearchFilterChip(title: "Clear scope", selected: false, showsDisclosure: false) {
                            workspace.apply(.collection, from: .init())
                        }
                        .accessibilityIdentifier("clear-search-scope")
                    }
                }
                if filters != SearchFilters(collectionID: filters.collectionID) {
                    SearchFilterChip(title: "Clear filters", selected: false, showsDisclosure: false) {
                        workspace.apply(SearchFilters(collectionID: results.filters.collectionID))
                    }
                    .accessibilityIdentifier("clear-search-refinements")
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.vertical, Style.Spacing.base)
        }
        .scrollPosition(id: $filterAnchor, anchor: .leading)
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityIdentifier("search-filter-chips")
    }

    private func activeValue(for facet: SearchFilterFacet, filters: SearchFilters) -> String? {
        switch facet {
        case .collection: filters.collectionID == nil ? nil : scopeName
        case .content: filters.content == .any ? nil : filters.content.rawValue
        case .results: filters.object == .all ? nil : filters.object.rawValue
        case .access: filters.audience == .all ? nil : filters.audience.rawValue
        case .person:
            filters.personID.map { id in corpus.searchablePeople.first { $0.id == id }?.name ?? "Selected person" }
        case .date: dateChipTitle(filters)
        case .sort: filters.sort == .match ? nil : filters.sort.rawValue
        }
    }

    private func dateChipTitle(_ filters: SearchFilters) -> String? {
        let format = Date.FormatStyle().day().month(.abbreviated).year(.twoDigits)
        let start = filters.from?.formatted(format)
        let end = filters.until.flatMap { Calendar.current.date(byAdding: .day, value: -1, to: $0) }?.formatted(format)
        switch (start, end) {
        case (let start?, let end?): return "\(filters.dateField.rawValue) \(start) – \(end)"
        case (let start?, nil): return "\(filters.dateField.rawValue) from \(start)"
        case (nil, let end?): return "\(filters.dateField.rawValue) through \(end)"
        case (nil, nil): return nil
        }
    }

    private var resultList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let status { message(status) }
                if corpus.refreshFailed {
                    Button("Retry search sync") { Task { await corpus.refreshIfNeeded() } }
                        .font(Style.Typography.meta())
                        .foregroundStyle(Style.Color.linkAccent)
                        .frame(minHeight: 44)
                        .padding(.horizontal, Style.Layout.entryContentPadding)
                }

                if results.resultSet.isEmpty && (results.isEvaluating || !corpus.hasSnapshot && !corpus.refreshFailed) {
                    SearchLoadingRows().accessibilityLabel("Searching archive")
                } else {
                    resultRows
                    if results.resultSet.isEmpty { emptyResults }
                }
            }
            .scrollTargetLayout()
            .padding(.bottom, Style.Spacing.x4)
        }
        .scrollPosition(id: $results.anchor, anchor: .top)
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("search-result-list")
    }

    @ViewBuilder
    private var resultRows: some View {
        let set = results.resultSet
        let groups = SearchResultGroup.grouping(set.results)
        if !set.collections.isEmpty {
            section("Collections")
            ForEach(set.collections.prefix(results.visibleCount)) { collection in
                SearchNavigationRow(title: collection.name, subtitle: collection.parentName, icon: "folder-01") {
                    workspace.noteOpened(entryId: collection.id)
                    openCollection(collection.id)
                }
                .id(collection.id)
            }
        }
        ForEach(groups.prefix(results.visibleCount)) { group in
            groupRow(group)
                .id(group.id)
                .onAppear {
                    if groups.first?.id == group.id, visibleQuery != set.query {
                        visibleQuery = set.query
                        LatencyDiagnostics.mark(.searchResultsVisible, count: groups.count)
                    }
                }
        }
        if !set.possible.isEmpty {
            section("Possible matches")
            ForEach(SearchResultGroup.grouping(set.possible)) { group in
                groupRow(group).id(group.id)
            }
        }
        if groups.count > results.visibleCount || set.collections.count > results.visibleCount {
            Button("Show more results") { results.visibleCount += 24 }
                .font(Style.Typography.body())
                .foregroundStyle(Style.Color.linkAccent)
                .frame(minHeight: 44)
                .padding(.horizontal, Style.Layout.entryContentPadding)
        }

        if let adjustment = set.clarification, adjustment != workspace.effectiveQuery {
            Button("Try “\(adjustment)”") { workspace.field.query = adjustment }
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.linkAccent)
                .frame(minHeight: 44)
                .padding(.horizontal, Style.Layout.entryContentPadding)
        }
    }

    @ViewBuilder
    private func groupRow(_ group: SearchResultGroup) -> some View {
        if let primary = group.matches.first(where: \.isComment) ?? group.matches.first {
            let other = group.matches.filter { $0.id != primary.id }
            VStack(alignment: .leading, spacing: 0) {
                SearchMatchRow(item: primary, showsParent: primary.isComment) { open(primary) }
                if !other.isEmpty {
                    let expanded = results.expanded.contains(group.id)
                    VerticalReveal(isExpanded: expanded) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(other) { match in
                                SearchMatchRow(item: match, showsParent: false) { open(match) }
                            }
                        }
                    }
                    Button(expanded ? "Show fewer matches" : (other.count == 1 ? "1 more match" : "\(other.count) more matches")) {
                        withTransaction(Style.Animation.verticalReveal(reduceMotion: reduceMotion)) {
                            if expanded { results.expanded.remove(group.id) }
                            else { results.expanded.insert(group.id) }
                        }
                    }
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.linkAccent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                    .accessibilityIdentifier("search-group-matches")
                }
                Divider()
            }
        }
    }

    private var emptyResults: some View {
        VStack(alignment: .leading, spacing: Style.Spacing.x2) {
            if corpus.refreshFailed && !corpus.hasSnapshot { message("Couldn’t load search") }
            else if corpus.confirmsEmptyArchive, results.filters.collectionID == nil, !results.filters.hasContentFilters {
                message("No entries to search yet.")
            } else {
                message(corpus.refreshFailed ? "No matches in saved entries" : "No matches")
                Text(results.filters.hasContentFilters ? "Try removing a filter." : "Try a shorter clue.")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                if results.filters.collectionID != nil {
                    Button("Search all collections") {
                        var filters = results.filters
                        filters.collectionID = nil
                        workspace.apply(filters)
                    }
                    .font(Style.Typography.body())
                    .foregroundStyle(Style.Color.linkAccent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Style.Layout.entryContentPadding)
                } else if !corpus.confirmsEmptyArchive && !corpus.refreshFailed {
                    Button("Random", action: startRandom)
                        .font(Style.Typography.body())
                        .foregroundStyle(Style.Color.linkAccent)
                        .frame(minHeight: 44)
                        .padding(.horizontal, Style.Layout.entryContentPadding)
                }
            }
        }
        .padding(.top, Style.Spacing.x4)
    }

    private func section(_ label: String) -> some View {
        Text(label)
            .font(Style.Typography.meta())
            .foregroundStyle(Style.Color.secondary)
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.top, Style.Spacing.x4)
            .accessibilityAddTraits(.isHeader)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(Style.Typography.body())
            .foregroundStyle(Style.Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.top, Style.Spacing.x3)
    }

    private func open(_ item: SearchResultItem) {
        guard !opening, results.resultSet.query == workspace.effectiveQuery, !results.isEvaluating else { return }
        opening = true
        let query = workspace.effectiveQuery
        let filters = results.filters
        openTask = Task {
            defer { opening = false }
            do {
                let ready = try await workspace.prepare(entry: item.entry, rootID: item.rootId, feed: feed)
                guard !Task.isCancelled, query == workspace.effectiveQuery, filters == results.filters else { return }
                guard let ready else { status = "Entry unavailable"; return }
                workspace.noteOpened(entryId: item.id)
                onDismissKeyboard()
                target = ready
                route = .result(item.id)
            } catch {
                if !Task.isCancelled { status = "Couldn’t open the entry. Try again." }
            }
        }
    }

    private func showFilters(_ facet: SearchFilterFacet) {
        guard let sheets, !sheets.isPresented else { return }
        onDismissKeyboard()
        sheets.present { actions in
            SearchFiltersSheet(facet: facet, filters: results.filters, collections: collections.collections,
                               people: corpus.searchablePeople, onDismiss: { actions.dismiss() }) { draft in
                workspace.apply(facet, from: draft)
                actions.dismiss()
            }
        }
    }

    private func startRandom() {
        workspace.recordSubmit()
        onDismissKeyboard()
        // Random is a separate browse route. Its Back destination is the
        // landing screen, and its corpus never takes Search filter state.
        workspace.field.query = ""
        workspace.apply(SearchFilters(collectionID: results.filters.collectionID))
        route = .random
    }
}

private struct SearchFilterChip: View {
    let title: String
    let selected: Bool
    var showsDisclosure = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Style.Spacing.x2) {
                Text(title).font(Style.Typography.meta())
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if showsDisclosure {
                    Image(systemName: selected ? "checkmark" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(selected ? Style.Color.selectedForeground : Style.Color.primaryText)
            .frame(maxWidth: 260)
            .padding(.horizontal, Style.Spacing.x3)
            .padding(.vertical, Style.Spacing.base)
            .frame(minHeight: 34)
            .background(selected ? Style.Color.selectedBackground : Style.Color.elevatedSurface, in: Capsule())
            .overlay { Capsule().strokeBorder(Style.Color.separator, lineWidth: selected ? 0 : 1) }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SearchNavigationRow: View {
    enum Mark { case standard, landing, whiteShortcut }
    enum Density {
        case standard, compact, collection

        var verticalInset: CGFloat {
            switch self {
            case .standard: Style.Spacing.x2
            case .compact: Style.Spacing.base
            case .collection: Style.Spacing.x3
            }
        }

        var minimumHeight: CGFloat {
            self == .standard ? Style.Icon.actionHit + Style.Spacing.x4 : Style.Icon.actionHit
        }
    }

    let title: String
    let subtitle: String?
    let icon: String
    var density: Density = .standard
    var mark: Mark = .standard
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Style.Spacing.x3) {
                Icon(icon)
                    .foregroundStyle(mark == .whiteShortcut ? .white : Style.Color.secondary)
                    .frame(width: mark == .standard ? Style.Icon.grid : 32,
                           height: mark == .standard ? Style.Icon.grid : 32)
                    .background {
                        if mark == .whiteShortcut {
                            RoundedRectangle(cornerRadius: Style.Spacing.x2).fill(Style.Color.searchShortcutBackground)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Style.Spacing.base) {
                    Text(title).font(Style.Typography.body())
                    if let subtitle {
                        Text(subtitle).font(Style.Typography.meta()).foregroundStyle(Style.Color.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Style.Typography.meta())
                    .foregroundStyle(Style.Color.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, density.verticalInset)
            .frame(minHeight: density.minimumHeight)
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

private struct SearchCollectionsView: View {
    @ObservedObject var model: CollectionsViewModel
    let onSelect: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            DetailHeaderBar(title: "Collections", onBack: { dismiss() })
            ScrollView {
                VStack(spacing: 0) {
                    if model.collections.isEmpty {
                        Text("No collections yet").font(Style.Typography.body())
                            .foregroundStyle(Style.Color.secondary)
                            .padding(Style.Spacing.x4)
                    }
                    ForEach(model.parentCollections) { parent in
                        collectionRow(parent)
                        ForEach(model.subCollections(for: parent.id)) { child in
                            collectionRow(child).padding(.leading, Style.Spacing.x4)
                        }
                        Divider()
                    }
                }
            }
        }
        .background(Style.Color.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
    }

    private func collectionRow(_ collection: Collection) -> some View {
        SearchNavigationRow(title: collection.name, subtitle: nil, icon: "folder-01", density: .collection) {
            onSelect(collection.id)
        }
    }
}
