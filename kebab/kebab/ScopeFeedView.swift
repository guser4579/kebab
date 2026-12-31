import SwiftUI

struct FeedExpansionState: Equatable {
    nonisolated enum Visibility: Equatable, Sendable {
        case outside
        case atEdge
        case visible

        init(row: CGRect, viewport: CGRect) {
            let maximumVisibleHeight = min(row.height, viewport.height)
            let overlap = row.intersection(viewport)
            guard maximumVisibleHeight > 0, !overlap.isEmpty else {
                self = .outside
                return
            }
            let fraction = overlap.height / maximumVisibleHeight
            if fraction <= 0.25 { self = .outside }
            else if fraction < 0.3 { self = .atEdge }
            else { self = .visible }
        }
    }

    private(set) var expandedIDs: [UUID] = []
    private var visibleIDs: Set<UUID> = []

    var entryToCollapse: UUID? {
        expandedIDs.last(where: visibleIDs.contains)
    }

    mutating func expand(_ id: UUID) {
        guard !expandedIDs.contains(id) else { return }
        expandedIDs.append(id)
        // The user just activated the row's on-screen control.
        visibleIDs.insert(id)
    }

    mutating func updateVisibility(of id: UUID, to visibility: Visibility) {
        guard expandedIDs.contains(id) else { return }
        switch visibility {
        case .outside: visibleIDs.remove(id)
        case .atEdge: break
        case .visible: visibleIDs.insert(id)
        }
    }

    mutating func remove(_ id: UUID) {
        expandedIDs.removeAll { $0 == id }
        visibleIDs.remove(id)
    }
}

/// One feed scope's surface: the feed scroll container + its FeedStore + the
/// scope's own three-state jump-to-newest FAB, pinned below the collection
/// navigation. MainAppView keeps one of these alive per visited scope, so
/// switching scopes swaps already-open surfaces.
struct ScopeFeedView: View {

    @ObservedObject var store: FeedStore
    /// Scoped collection name for the empty state; nil for All.
    let scopeName: String?
    let suppressEmpty: Bool
    let firstOwner: UUID?
    @ObservedObject var feedViewModel: FeedViewModel
    let containerHeight: CGFloat
    let bottomClearance: CGFloat
    let visibilityBottomInset: CGFloat
    let tracksExpandedVisibility: Bool
    let settlingEntryId: UUID?
    let expandedEntries: [UUID]
    let onExpand: (UUID) -> Void
    let onExpandedVisibility: (UUID, FeedExpansionState.Visibility) -> Void
    let onMoreTapped: (Entry) -> Void
    let onResurfaceTapped: (Entry) -> Void
    let onPendingWarningTapped: (Entry) -> Void
    let onReminderTapped: (Entry) -> Void
    let collectionDestination: (UUID) -> (() -> Void)?

    /// Reminder metadata for the rows. Observed so a reminder set, removed,
    /// or fired anywhere re-renders the affected row — and nothing else.
    @ObservedObject var reminderStore: ReminderStore

    @Environment(\.activityCenterStore) private var activityCenter
    @State private var heldUnreadCounts: [UUID: Int]?
    @State private var scrolling = false
    @State private var scrollToLiveEdgeSignal = 0
    /// Whether the user is more than one screen back from the live edge — the
    /// only thing this view ever needed from the scroll distance. Deliberately
    /// a threshold crossing, not the raw offset: storing the distance itself
    /// re-evaluated this body (and re-diffed the entire scroll content and
    /// every row closure) on every scroll frame, purely to decide whether one
    /// overlay button is visible.
    @State private var isBeyondOneScreen = false
    @State private var recordedFirstFeed = false
    @State private var recordedFirstLayout = false

    /// Newest-first: outbox pending entries (except ones held while away)
    /// render at the live edge ahead of the server rows.
    private var displayEntries: [Entry] {
        store.displayEntries(pending: feedViewModel.pendingDisplayEntries)
    }

    var body: some View {
        let entries = displayEntries
        let unreadCounts = store.usesActivityOrder ? heldUnreadCounts ?? activityCenter?.unreadReplyCounts ?? [:] : [:]
        Group {
            if entries.isEmpty {
                if store.initialLoadFailed {
                    VStack(spacing: 12) {
                        Text("Couldn’t load entries")
                        Button("Retry") { Task { await store.revalidateNewest() } }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.hasAuthoritativePage {
                    if !suppressEmpty {
                        if store.scope != .all {
                            collectionEmptyState(name: scopeName)
                        } else if let firstOwner, !FirstExperience(owner: firstOwner).hasKeptEntry {
                            AllFeedEmptyStateView()
                        } else {
                            Text("No entries here").font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    } else {
                        Color.clear
                    }
                } else {
                    feedSkeleton
                }
            } else {
                InvertedFeedScrollView(
                    items: entries,
                    scrollToLiveEdgeSignal: $scrollToLiveEdgeSignal,
                    bottomClearance: bottomClearance,
                    onLiveEdgeChange: { live in
                        if live {
                            if !scrolling { heldUnreadCounts = nil }
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) { store.didReachLiveEdge() }
                        } else {
                            store.didLeaveLiveEdge(displayedPendingIDs: entries.filter(\.isPending).map(\.id))
                        }
                    },
                    historyDistance: containerHeight,
                    onScrollActivity: { moving in
                        if store.usesActivityOrder {
                            scrolling = moving
                            if moving {
                                heldUnreadCounts = heldUnreadCounts ?? activityCenter?.unreadReplyCounts
                            } else {
                                heldUnreadCounts = nil
                            }
                            store.setFeedManipulating(moving)
                        }
                    },
                    onBeyondOneScreen: { isBeyondOneScreen = $0 },
                    onApproachHistoryEnd: {
                        Task { await store.loadOlderIfNeeded() }
                    },
                    onVisibleAnchorChange: { anchor in
                        if anchor != nil, store.scope == .all, !recordedFirstLayout {
                            recordedFirstLayout = true
                            LatencyDiagnostics.mark(.firstFeedLayout, since: LatencyDiagnostics.launchStart,
                                                    count: entries.count)
                        }
                        store.setVisibleAnchor(anchor)
                    }
                ) { entry in
                    let isExpanded = expandedEntries.contains(entry.id)
                    EntryRowView(
                        entry: entry,
                        feedViewModel: feedViewModel,
                        // The oldest (last) row ends the feed: no trailing
                        // hairline into empty space below it.
                        showBottomSeparator: entry.id != entries.last?.id,
                        feedExpansion: .init(isExpanded: isExpanded) {
                            onExpand(entry.id)
                        },
                        onMoreTapped: { onMoreTapped(entry) },
                        onResurfaceTapped: { onResurfaceTapped(entry) },
                        onPendingWarningTapped: { onPendingWarningTapped(entry) },
                        isSettling: entry.id == settlingEntryId,
                        reminder: reminderStore.reminder(for: entry.id),
                        remindersCanDeliver: reminderStore.authorization.canDeliver,
                        onReminderTapped: { onReminderTapped(entry) },
                        // Only All shows an entry's collection home —
                        // collection scopes already are that context.
                        showsCollectionProvenance: store.scope == .all,
                        onCollectionTapped: store.scope == .all
                            ? entry.collection_id.flatMap(collectionDestination) : nil,
                        unreadMeaningfulActivity: unreadCounts[entry.id] ?? 0,
                        lastMeaningfulActivity: entry.share_context_id == nil ? nil : store.lastMeaningfulActivity(for: entry.id)
                    )
                    .overlay {
                        if isExpanded && tracksExpandedVisibility {
                            Color.clear
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                                .onGeometryChange(for: FeedExpansionState.Visibility.self) { geometry in
                                    let space = NamedCoordinateSpace.scrollView(axis: .vertical)
                                    let row = geometry.frame(in: space)
                                    let size = geometry.bounds(of: space)?.size ?? .zero
                                    // Exclude the floating composer's area only from
                                    // the visibility calculation, not from the viewport.
                                    let viewport = CGRect(x: 0, y: 0, width: size.width,
                                                          height: max(0, size.height - visibilityBottomInset))
                                    return FeedExpansionState.Visibility(row: row, viewport: viewport)
                                } action: { onExpandedVisibility(entry.id, $0) }
                                .onDisappear { onExpandedVisibility(entry.id, .outside) }
                        }
                    }
                }
            }
        }
        .onDisappear { heldUnreadCounts = nil }
        .onChange(of: feedViewModel.pendingDisplayEntries.map(\.id), initial: true) { _, ids in
            store.pruneHeldEntries(keeping: ids)
        }
        .overlay(alignment: .top) { fab }
        .overlay(alignment: .bottom) {
            if store.olderLoadFailed {
                Button("Retry older entries") { Task { await store.loadOlderIfNeeded() } }
                    .buttonStyle(.bordered)
                    .padding(.bottom, bottomClearance)
            }
        }
        .onChange(of: store.hasLoadedOnce, initial: true) { _, loaded in
            EditorPrewarm.trackKeyboard()
            if loaded { EditorPrewarm.schedule() }
        }
        .task(id: entries.isEmpty) {
            guard !entries.isEmpty, !recordedFirstFeed, store.scope == .all else { return }
            recordedFirstFeed = true
            LatencyDiagnostics.mark(store.hasAuthoritativePage ? .firstAuthorizedFeed : .firstCachedFeed,
                                    since: LatencyDiagnostics.launchStart, count: entries.count)
        }
    }

    /// Quiet empty state for a collection or sub-collection scope, in the
    /// comment empty state's visual language: meta/secondary text with two
    /// trace glyphs anchored just outside its corners, centered in the empty
    /// feed area. The composer below remains the action. Deliberately exempt
    /// from the 24-character display rule: the full stored name shows here,
    /// wrapping naturally within a capped width. Chips and other compact
    /// labels keep the truncated form.
    private func collectionEmptyState(name: String?) -> some View {
        VStack(spacing: 10) {
            Text(name ?? "Collection unavailable")
                .font(Style.Typography.body())
                .foregroundStyle(Style.Color.primaryText)
            Text(name == nil ? "Choose All or another collection." :
                    "Write here, or choose Add to collection from an entry’s menu.")
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
                .lineSpacing(4)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 300)
        .padding(.horizontal, Style.Spacing.emptyStateMargin)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Three-state FAB (All only)

    /// The FAB exists only on All: it communicates newness at the live edge.
    /// Collection scopes preserve the user's context quietly and render no
    /// FAB under any scroll condition — their stores still buffer arrivals
    /// underneath exactly as before, revealed on returning to the live edge.
    private var showFAB: Bool {
        store.scope == .all
            && (store.unseenCount > 0 || isBeyondOneScreen)
    }

    private var newEntriesLabel: String? {
        switch store.unseenCount {
        case 0: nil
        case 1: "1 new entry"
        case let count: "\(count) new entries"
        }
    }

    private var fab: some View {
        Group {
            if showFAB {
                Button {
                    scrollToLiveEdgeSignal += 1
                } label: {
                    HStack(spacing: 6) {
                        Icon("arrow-up", glyphSize: Style.Icon.glyphSmall)
                            .foregroundColor(Style.Color.primaryText)
                        if let newEntriesLabel {
                            Text(newEntriesLabel)
                                .font(Style.Typography.meta())
                                .foregroundColor(Style.Color.primaryText)
                                .fixedSize(horizontal: true, vertical: false)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, store.unseenCount > 0 ? 14 : 0)
                    .frame(minWidth: 36)
                    .frame(height: 36)
                    .kebabGlass(in: Capsule())
                    .padding(.vertical, 4)
                    .frame(minWidth: Style.Icon.actionHit)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -4)
                .accessibilityLabel("Jump to newest entry")
                .accessibilityValue(newEntriesLabel ?? "")
                .padding(.top, 12)
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showFAB)
        .animation(.easeInOut(duration: 0.2), value: store.unseenCount)
    }

    /// Restrained fallback for a true cold launch with no usable cache.
    private var feedSkeleton: some View {
        VStack(spacing: Style.Spacing.x4) {
            ForEach(0..<4, id: \.self) { _ in
                VStack(alignment: .leading, spacing: Style.Spacing.x2) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Style.Color.separator)
                        .frame(width: 42, height: 10)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Style.Color.separator.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .frame(height: 14)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Style.Color.separator.opacity(0.6))
                        .frame(width: 220, height: 14)
                }
                .padding(.horizontal, Style.Layout.entryContentPadding)
            }
            Spacer()
        }
        .padding(.top, Style.Spacing.x4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
