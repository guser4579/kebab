import SwiftUI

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
            HStack(spacing: 12) {
                BackChevronButton(footprint: .fullTarget, action: onBack)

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

private enum SearchRoute: Hashable {
    case result(UUID)
    case random
    case collections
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
    @Environment(\.partialSheets) private var sheets
    @State private var route: SearchRoute?
    @State private var target: PreparedSearchTarget?
    @State private var openTask: Task<Void, Never>?
    @State private var opening = false
    @State private var status: String?
    @State private var visibleQuery: String?

    private var scopeName: String {
        guard let id = results.filters.collectionID,
              let selected = collections.collections.first(where: { $0.id == id }) else { return "All" }
        return selected.name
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
            }
        }
    }

    private var landing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SearchNavigationRow(title: "Random", subtitle: nil, icon: "dices", action: startRandom)
                    .accessibilityIdentifier("search-random")
                SearchNavigationRow(title: "Collections", subtitle: nil, icon: "folder") {
                    onDismissKeyboard()
                    route = .collections
                }
                .accessibilityIdentifier("search-collections")
                if corpus.confirmsEmptyArchive {
                    message("Entries you save will appear here.")
                }
                if !history.items.isEmpty {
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
                                Icon("close", glyphSize: Style.Icon.glyphSmall)
                                    .foregroundStyle(Style.Color.secondary)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(item.query) from recent searches")
                        }
                        .padding(.horizontal, Style.Spacing.x4)
                    }
                }
            }
            .padding(.vertical, Style.Spacing.x3)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var refinements: some View {
        VStack(alignment: .leading, spacing: 0) {
            refinementsBar
            if !filterSummary.isEmpty {
                Button {
                    workspace.apply(SearchFilters(collectionID: results.filters.collectionID))
                } label: {
                    HStack(spacing: Style.Spacing.x2) {
                        Text(filterSummary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Icon("close", glyphSize: Style.Icon.glyphSmall)
                    }
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
                .padding(.horizontal, Style.Spacing.x4)
                .accessibilityLabel("Clear filters, \(filterSummary)")
                .accessibilityIdentifier("clear-search-refinements")
            }
        }
        .overlay(alignment: .bottom) { Divider() }
    }

    private var filterSummary: String {
        let filters = results.filters
        let person = filters.personID.flatMap { id in corpus.searchablePeople.first { $0.id == id }?.name }
        return [
            filters.object == .all ? nil : filters.object.rawValue,
            filters.content == .any ? nil : filters.content.rawValue,
            filters.audience == .all ? nil : filters.audience.rawValue,
            person,
            filters.from == nil && filters.until == nil ? nil : filters.dateField.rawValue + " dates",
            filters.sort == .match ? nil : filters.sort.rawValue
        ].compactMap { $0 }.joined(separator: " · ")
    }

    private var refinementsBar: some View {
        HStack(spacing: Style.Spacing.x2) {
            Button {
                if results.filters.collectionID == nil { showFilters() }
                else {
                    var filters = results.filters
                    filters.collectionID = nil
                    workspace.apply(filters)
                }
            } label: {
                HStack(spacing: Style.Spacing.x2) {
                    Text(scopeName).lineLimit(1)
                    if results.filters.collectionID != nil {
                        Icon("close", glyphSize: Style.Icon.glyphSmall)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(results.filters.collectionID == nil ? "Scope, All" : "Scope, \(scopeName). Clear scope")
            .accessibilityIdentifier("search-scope")

            Spacer(minLength: Style.Spacing.x2)
            Button(action: showFilters) {
                Text(results.filters.hasContentFilters ? "Filters applied" : "Filters")
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Style.Color.linkAccent)
            .accessibilityIdentifier("search-filters")
        }
        .font(Style.Typography.meta())
        .padding(.horizontal, Style.Spacing.x4)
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
                SearchNavigationRow(title: collection.name, subtitle: collection.parentName, icon: "folder") {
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
                if results.expanded.contains(group.id) {
                    ForEach(other) { match in
                        SearchMatchRow(item: match, showsParent: false) { open(match) }
                    }
                }
                if !other.isEmpty {
                    let expanded = results.expanded.contains(group.id)
                    Button(expanded ? "Show fewer matches" : (other.count == 1 ? "1 more match" : "\(other.count) more matches")) {
                        if expanded { results.expanded.remove(group.id) }
                        else { results.expanded.insert(group.id) }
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

    private func showFilters() {
        guard let sheets, !sheets.isPresented else { return }
        onDismissKeyboard()
        sheets.present { actions in
            SearchFiltersSheet(filters: results.filters, collections: collections.collections,
                               people: corpus.searchablePeople, onDismiss: { actions.dismiss() }) { filters in
                workspace.apply(filters)
                actions.dismiss()
            }
        }
    }

    private func startRandom() {
        workspace.recordSubmit()
        onDismissKeyboard()
        workspace.field.query = ""
        workspace.apply(SearchFilters(collectionID: results.filters.collectionID))
        route = .random
    }
}

struct SearchNavigationRow: View {
    let title: String
    let subtitle: String?
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Style.Spacing.x3) {
                Icon(icon).foregroundStyle(Style.Color.secondary)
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
            .frame(minHeight: Style.Icon.actionHit)
            .padding(.vertical, Style.Spacing.x2)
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
                if model.collections.isEmpty {
                    Text("No collections yet").font(Style.Typography.body())
                        .foregroundStyle(Style.Color.secondary)
                        .padding(Style.Spacing.x4)
                }
                ForEach(model.parentCollections) { parent in
                    SearchNavigationRow(title: parent.name, subtitle: nil, icon: "folder") { onSelect(parent.id) }
                    ForEach(model.subCollections(for: parent.id)) { child in
                        SearchNavigationRow(title: child.name, subtitle: nil, icon: "folder") { onSelect(child.id) }
                            .padding(.leading, Style.Spacing.x4)
                    }
                    Divider()
                }
            }
        }
        .background(Style.Color.background.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
    }
}
