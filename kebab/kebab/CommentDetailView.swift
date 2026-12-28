//
//  CommentDetailView.swift
//  kebab
//

import SwiftUI

struct CommentDetailView: View {

    let comment: Entry
    let rootId: UUID
    /// True when the screen was opened from the Search surface: the anchor
    /// gets a one-time orientation tint after the landing scroll, so the
    /// tapped result is immediately findable. Never set on in-thread
    /// navigation.
    let highlightAnchorOnArrival: Bool
    @ObservedObject var feedViewModel: FeedViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    // Search infrastructure: deliberate opens and thread actions are resume
    // signals; thread mutations mark the search corpus stale.
    @EnvironmentObject private var recentActivityStore: RecentActivityStore
    @EnvironmentObject private var noticeCenter: TransientNoticeCenter

    @State private var didRecordOpen = false
    @State private var displayedComment: Entry
    @State private var composerText: String = ""
    @State private var activeEntryMenuEntry: Entry?
    @State private var isEntryActionSheetVisible = false
    @State private var fullScreenEditEntry: Entry?
    @State private var isFullScreenEditVisible = false
    /// Source of truth for the thread: optimistic mutations edit this array
    /// directly; `threadData` (and the spine derived with it) is always
    /// rebuilt from it in the same beat.
    @State private var threadEntries: [Entry] = []
    @State private var threadData: ThreadData?
    /// The comment chain above the anchor, root-ward first — derived in
    /// `setThread` (never during body evaluation) from `parent_id` truth.
    @State private var spineAncestors: [Entry] = []
    /// The root Entry rendered at the top of the spine. Resolved from warm
    /// feed truth (falling back to the corpus mirror) each time the thread
    /// is set; nil (unresolvable) simply omits the root section.
    @State private var spineRoot: Entry?
    /// The screen positions itself at the anchor exactly once, when the
    /// thread first materializes. After that the user owns scroll position —
    /// reappearances, refetches, and mutations never re-anchor.
    @State private var hasPerformedInitialScroll = false
    /// Revision of the last complete fetch applied to this screen.
    @State private var loadedThreadRevision: Int?
    @State private var replySaveFailed = false
    /// Drives the arrival tint; nonzero only during the one-time animation
    /// (set → brief hold → single fade), keyed off the same initial-arrival
    /// guard as the landing scroll so it can never replay.
    @State private var anchorHighlightOpacity: Double = 0

    init(
        comment: Entry,
        rootId: UUID,
        feedViewModel: FeedViewModel,
        highlightAnchorOnArrival: Bool = false
    ) {
        self.comment = comment
        self.rootId = rootId
        self.feedViewModel = feedViewModel
        self.highlightAnchorOnArrival = highlightAnchorOnArrival
        _displayedComment = State(initialValue: comment)
        // The whole spine is derived here, before the first frame: ancestry,
        // root, children and every rail/node state settle together instead of
        // arriving across separate render passes. Source is purely local (warm
        // scopes + on-device corpus); the fetch below only reconciles.
        let local = feedViewModel.localThread(rootId: rootId)
        let seed = local.comments
        _threadEntries = State(initialValue: seed)
        if seed.isEmpty {
            _threadData = State(initialValue: nil)
            _spineAncestors = State(initialValue: [])
            _spineRoot = State(initialValue: nil)
        } else {
            let data = ThreadData(entries: seed)
            _threadData = State(initialValue: data)
            _spineAncestors = State(initialValue: data.ancestors(of: comment.id))
            _spineRoot = State(initialValue: local.root)
        }
    }

    private var savedReplies: [Entry] {
        feedViewModel.pendingReplies.filter { $0.root_id == rootId && $0.parent_id == displayedComment.id }
    }

    private var directChildren: [Entry] {
        let children = threadData?.directChildren(of: displayedComment.id) ?? []
        guard !savedReplies.isEmpty else { return children }
        // Until confirmation, the recovery row owns both the text and its retry action.
        let savedIDs = Set(savedReplies.map(\.id))
        return children.filter { !savedIDs.contains($0.id) }
    }

    private var rootCommentDisplayContent: String {
        if displayedComment.isTombstone { return "Comment deleted" }
        if displayedComment.isContentHidden {
            return displayedComment.content.map { char in
                char.isWhitespace ? char : "*"
            }.map(String.init).joined()
        } else {
            return displayedComment.content
        }
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                commentDetailHeader

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            if let root = spineRoot {
                                spineRootSection(root)
                            }

                            conversationLeadIn

                            commentContentSection
                                .id(displayedComment.id)

                            if !directChildren.isEmpty {
                                // Replies are subordinate to the focal comment:
                                // they sit inset in the same gutter column the
                                // context above uses, and own their own spine —
                                // opening on the first node, closing on the
                                // last — rather than continuing through the
                                // focal row. Sibling separators begin at the
                                // rail's right edge so they meet the spine with
                                // no gap; drawn as overlays so the rail stays
                                // unbroken.
                                VStack(spacing: 0) {
                                    ForEach(Array(directChildren.enumerated()), id: \.element.id) { index, child in
                                        CommentRowView(
                                            comment: child,
                                            feedViewModel: feedViewModel,
                                            rootId: rootId,
                                            subtreeCount: threadData?.subtreeCount(for: child.id) ?? 0,
                                            threadRail: .forChild(index: index, of: directChildren.count),
                                            onMoreTapped: {
                                                activeEntryMenuEntry = child
                                                withAnimation(.easeOut(duration: 0.25)) {
                                                    isEntryActionSheetVisible = true
                                                }
                                            }
                                        )
                                        .overlay(alignment: .top) {
                                            if index > 0 {
                                                Rectangle()
                                                    .fill(Style.Color.separator)
                                                    .frame(height: 1)
                                                    .padding(.leading, ThreadRailGeometry.dividerLeading)
                                            }
                                        }
                                    }
                                }
                            }
                            PendingReplyRows(replies: savedReplies, sending: feedViewModel.sendingReplyIDs,
                                             retry: feedViewModel.retryReply)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .frame(maxWidth: .infinity)
                    .onAppear {
                        // Reappearing with a dead anchor (an ancestor's
                        // cascade delete happened above this screen in the
                        // stack): pop to the nearest surviving context —
                        // never render a ghost.
                        if feedViewModel.isEntryDeleted(displayedComment.id) {
                            dismiss()
                            return
                        }
                        // Seed the thread synchronously from the on-device
                        // mirror so the spine exists in the first rendered
                        // hierarchy — ancestors never hydrate in later, and
                        // the screen works offline. The network reload below
                        // reconciles behind it.
                        // No seeding here: init already built the spine from
                        // local state, so the first frame is the settled one.
                        performInitialScrollIfReady(proxy)
                    }
                    .onChange(of: threadData == nil) {
                        performInitialScrollIfReady(proxy)
                    }
                    .background(Style.Color.background)
                    .foregroundColor(Style.Color.primaryText)
                }
            }
            .safeAreaInset(edge: .bottom) {
                ComposerView(
                    text: $composerText,
                    maxHeight: geometry.size.height * Style.Layout.composerMaxHeightFraction,
                    placeholder: "Add comment",
                    sendLabel: "Send comment",
                    onSent: { _ in
                        let saved = feedViewModel.queueReply(content: composerText, parentId: displayedComment.id,
                                                            rootId: rootId, depth: displayedComment.depth + 1,
                                                            shareContextID: displayedComment.share_context_id)
                        replySaveFailed = !saved
                        return saved
                    },
                    onFocus: { }
                )
                .disabled(displayedComment.isTombstone)
                .hiddenBehindFullScreen(fullScreenEditEntry != nil)
            }
            .accessibilityHidden(activeEntryMenuEntry != nil || fullScreenEditEntry != nil)
            .overlay(alignment: .bottom) {
                if activeEntryMenuEntry != nil {
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.4)
                            .ignoresSafeArea()
                            .transaction { transaction in
                                transaction.animation = nil
                            }
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    isEntryActionSheetVisible = false
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    activeEntryMenuEntry = nil
                                }
                            }

                        if isEntryActionSheetVisible, let sheetEntry = activeEntryMenuEntry {
                            EntryActionSheetView(
                                entry: sheetEntry,
                                onDelete: {
                                    // Deleting an ancestor cascades away the
                                    // anchor and everything below it — the
                                    // screen must not stay open rendering a
                                    // deleted object, so it pops exactly like
                                    // deleting the anchor itself.
                                    let removesAnchor = sheetEntry.id == displayedComment.id
                                        || spineAncestors.contains { $0.id == sheetEntry.id }
                                    deleteCommentOptimistically(
                                        sheetEntry,
                                        dismissAfter: removesAnchor
                                    )
                                },
                                onToggleContentHidden: {
                                    // Optimistic: this screen's copies update in
                                    // the same beat as the tap; rollback restores
                                    // them on a genuine failure.
                                    let wasHidden = sheetEntry.isContentHidden
                                    if sheetEntry.id == displayedComment.id {
                                        displayedComment = displayedComment.withIsContentHidden(!wasHidden)
                                    }
                                    setThread(threadEntries.map {
                                        $0.id == sheetEntry.id ? $0.withIsContentHidden(!wasHidden) : $0
                                    })
                                    feedViewModel.persistThreadChange(rootId: sheetEntry.root_id) {
                                        let succeeded = await feedViewModel.toggleEntryHidden(
                                            id: sheetEntry.id,
                                            currentValue: wasHidden
                                        )
                                        if !succeeded {
                                            if sheetEntry.id == displayedComment.id {
                                                displayedComment = displayedComment.withIsContentHidden(wasHidden)
                                            }
                                            setThread(threadEntries.map {
                                                $0.id == sheetEntry.id ? $0.withIsContentHidden(wasHidden) : $0
                                            })
                                        }
                                    }
                                },
                                onBeginTextEdit: {
                                    let toEdit = sheetEntry
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isEntryActionSheetVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        activeEntryMenuEntry = nil
                                        fullScreenEditEntry = toEdit
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isFullScreenEditVisible = true
                                        }
                                    }
                                },
                                canEdit: sheetEntry.share_context_id == nil || sheetEntry.user_id == feedViewModel.currentUserId,
                                onDismiss: {
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isEntryActionSheetVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        activeEntryMenuEntry = nil
                                    }
                                }
                            )
                            .transition(.move(edge: .bottom))
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
            }
            .overlay {
                if isFullScreenEditVisible, let editEntry = fullScreenEditEntry {
                    EditEntryFullScreenView(
                        entry: editEntry,
                        initialText: editEntry.content,
                        feedViewModel: feedViewModel,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
                                isFullScreenEditVisible = false
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                fullScreenEditEntry = nil
                            }
                        },
                        onPersistSuccess: {
                            recentActivityStore.record(
                                rootId: rootId,
                                contextEntryId: editEntry.id,
                                kind: .edited
                            )
                        }
                    )
                    .transition(.move(edge: .bottom))
                }
            }
            .background(Style.Color.background)
            .ignoresSafeArea(edges: .top)
        }
        .background(Style.Color.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .task(id: feedViewModel.readableThreadRevision(rootId: rootId)) {
            await feedViewModel.refreshThread(rootId: rootId, since: loadedThreadRevision) { entries, revision in
                guard let anchor = entries.first(where: { $0.id == displayedComment.id }) else {
                    dismiss()
                    return
                }
                displayedComment = anchor
                if threadData == nil || !FeedViewModel.isSameThread(entries, threadEntries) {
                    setThread(entries)
                }
                loadedThreadRevision = revision
            }
        }
        .task(id: scenePhase == .active ? displayedComment.share_context_id : nil) {
            guard scenePhase == .active, displayedComment.share_context_id != nil else { return }
            while !Task.isCancelled {
                await feedViewModel.refreshThread(rootId: rootId, since: nil) { entries, revision in
                    guard let fresh = entries.first(where: { $0.id == displayedComment.id }) else {
                        setThread([])
                        dismiss()
                        return
                    }
                    displayedComment = fresh
                    if !FeedViewModel.isSameThread(entries, threadEntries) { setThread(entries) }
                    loadedThreadRevision = revision
                }
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
            }
        }
        .onReceive(feedViewModel.entryWrites.updates) { update in
            if let index = threadEntries.firstIndex(where: { $0.id == update.entry.id }) {
                var rows = threadEntries
                rows[index] = update.applying(to: rows[index])
                setThread(rows)
            }
            if displayedComment.id == update.entry.id {
                displayedComment = update.applying(to: displayedComment)
            }
            if let root = spineRoot, root.id == update.entry.id {
                spineRoot = update.applying(to: root)
            }
        }
        .onReceive(feedViewModel.checklistChanged) { id, snapshot in
            if let index = threadEntries.firstIndex(where: { $0.id == id }) {
                let current = threadEntries[index]
                let updated = snapshot.merging(into: current)
                if updated != current {
                    var rows = threadEntries
                    rows[index] = updated
                    setThread(rows)
                }
            }
            if displayedComment.id == id {
                displayedComment = snapshot.merging(into: displayedComment)
            }
            if let root = spineRoot, root.id == id {
                spineRoot = snapshot.merging(into: root)
            }
        }
        .onReceive(feedViewModel.replyConfirmed) { reply in
            guard reply.root_id == rootId else { return }
            setThread(threadEntries.filter { $0.id != reply.id } + [reply])
        }
        .onReceive(feedViewModel.sharedEntryChanged) { row in
            if row.id == displayedComment.id { displayedComment = row }
            if row.id == spineRoot?.id { spineRoot = row }
            if threadEntries.contains(where: { $0.id == row.id }) {
                setThread(threadEntries.map { $0.id == row.id ? row : $0 })
            }
        }
        .alert("Couldn’t save reply", isPresented: $replySaveFailed) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Your text is still in the composer. Try sending it again.")
        }
        .onAppear {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            // Deliberate open of a nested comment: the exact context Recent
            // Activity restores. Recorded once per visit.
            if !didRecordOpen {
                didRecordOpen = true
                recentActivityStore.record(
                    rootId: rootId,
                    contextEntryId: displayedComment.id,
                    kind: .viewed
                )
            }
        }
    }

    private func setThread(_ entries: [Entry]) {
        threadEntries = entries
        let data = ThreadData(entries: entries)
        threadData = data
        // Spine derivation happens here, at the model boundary — one O(depth)
        // walk per thread mutation, never during body evaluation.
        spineAncestors = data.ancestors(of: displayedComment.id)
        // Root resolution: warm feed truth first, corpus mirror second. A
        // double miss keeps the last resolved copy rather than blanking the
        // section mid-session.
        spineRoot = feedViewModel.localThread(rootId: rootId).root ?? spineRoot
    }

    /// One-time landing: position the anchor near the top with a sliver of
    /// its parent visible above — the upward affordance. Runs when the thread
    /// first materializes; guarded so later state changes, reappearances, and
    /// keyboard/composer churn can never re-anchor the user.
    private func performInitialScrollIfReady(_ proxy: ScrollViewProxy) {
        guard !hasPerformedInitialScroll, threadData != nil else { return }
        hasPerformedInitialScroll = true
        // Nothing rendered above the anchor → the natural top is the anchor.
        let needsScroll = spineRoot != nil || !spineAncestors.isEmpty
        // One deterministic hop: the scroll target exists in the hierarchy
        // committed by this beat's state; the async lets that layout land.
        let anchorId = displayedComment.id
        DispatchQueue.main.async {
            if needsScroll {
                proxy.scrollTo(anchorId, anchor: UnitPoint(x: 0, y: 0.09))
            }
            // Orientation tint for Search arrivals: appears with the landed
            // frame, holds briefly, fades once. Bound to this one-shot, so
            // body recomputation, refreshes, keyboard/composer changes, and
            // reappearances can never replay it.
            if highlightAnchorOnArrival {
                anchorHighlightOpacity = 0.55
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    withAnimation(.easeOut(duration: 0.7)) {
                        anchorHighlightOpacity = 0
                    }
                }
            }
        }
    }

    /// Local-first deletion of a comment (possibly this screen's own):
    /// subtree and counters update immediately — and when deleting this
    /// screen's own comment, the pop happens in the same beat, not after the
    /// server answers. Failure restores from truth; the revision bump makes
    /// the parent screen refetch on reappearance either way.
    private func deleteCommentOptimistically(_ comment: Entry, dismissAfter: Bool) {
        if comment.share_context_id != nil {
            Task {
                if await !feedViewModel.deleteSharedEntry(comment) { noticeCenter.show("Couldn’t delete comment") }
            }
            return
        }
        let doomed = subtreeIds(of: comment.id)
        let removedCount = (threadData?.subtreeCount(for: comment.id) ?? 0) + 1
        setThread(threadEntries.filter { !doomed.contains($0.id) })
        // Tombstone the whole cascade in the same beat: any screen deeper in
        // the nav stack anchored inside it pops on reappearance instead of
        // rendering a ghost. Retracted below if the server says no.
        feedViewModel.noteEntriesDeleted(doomed)
        feedViewModel.applyCommentCountDelta(rootId: rootId, delta: -removedCount)
        if dismissAfter {
            dismiss()
        }

        feedViewModel.persistThreadChange(rootId: rootId) {
            let ok = await feedViewModel.deleteEntry(id: comment.id)
            if !ok {
                feedViewModel.retractEntriesDeleted(doomed)
                feedViewModel.applyCommentCountDelta(rootId: rootId, delta: removedCount)
            }
        }
    }

    /// The comment plus all its descendants, resolved from the local thread.
    private func subtreeIds(of id: UUID) -> Set<UUID> {
        var doomed: Set<UUID> = [id]
        var changed = true
        while changed {
            changed = false
            for entry in threadEntries {
                if let parent = entry.parent_id,
                   doomed.contains(parent), !doomed.contains(entry.id) {
                    doomed.insert(entry.id)
                    changed = true
                }
            }
        }
        return doomed
    }

    // MARK: - Header

    private var commentDetailHeader: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 60)

            headerTopBar

            Color.clear
                .frame(height: 12)

            Rectangle()
                .fill(Style.Color.separator)
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .background(Style.Color.background)
    }

    private var headerTopBar: some View {
        ZStack {
            // No depth number: the thread above the anchor communicates depth
            // structurally. Search keeps the numeric mark, where a result is
            // shown outside its conversational context.
            Text("Comment")
                .font(Style.Typography.face(16, .medium))
                .foregroundColor(Style.Color.primaryText)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Style.Color.secondary)
                        .frame(width: 24, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, Style.Spacing.x4)
            .frame(height: 24, alignment: .center)
        }
        .frame(height: 24)
    }

    // MARK: - Thread spine (root Entry + ancestors above the anchor)

    /// The root Entry heading the thread. It always continues (the anchor
    /// is beneath it), so it carries the origin node and the spine flows
    /// from there — no divider, no closing spacer; the first child's own
    /// top inset is the whole transition. Display variant: no ellipsis, no
    /// action row; checklist toggles stay live.
    ///
    /// The root is a real navigation target: the same background-link idiom
    /// as feed and comment rows pushes its normal detail screen onto the
    /// current stack (Search provenance intact), while interactive pieces —
    /// checklist toggles, link cards — absorb their own taps above it.
    private func spineRootSection(_ root: Entry) -> some View {
        ZStack(alignment: .leading) {
            NavigationLink(destination: EntryDetailView(
                entry: root,
                feedViewModel: feedViewModel
            )) {
                Color.clear
                    .contentShape(Rectangle())
            }

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 16)

                EntryContentView(
                    entry: root,
                    commentCount: threadData?.totalCount ?? root.comment_count ?? 0,
                    isThreaded: true,
                    showsEllipsis: false,
                    showsActionRow: false,
                    sharingViewModel: feedViewModel,
                    onToggleChecklistItem: root.share_context_id != nil && root.user_id != feedViewModel.currentUserId ? nil : { snapshot, lineIndex in
                        feedViewModel.toggleChecklistItem(entry: snapshot, lineIndex: lineIndex)
                    }
                )

                Color.clear
                    .frame(height: 16)
            }
        }
        .threadSpine(.origin)
    }

    /// Ancestors between the root and the anchor. Every one continues into
    /// the row beneath it, so each is a node on the spine — no separators
    /// between directly connected ancestry; the rail is the relationship.
    /// Context rows: no reply affordance or navigation, full ellipsis menu.
    @ViewBuilder
    private var conversationLeadIn: some View {
        ForEach(Array(spineAncestors.enumerated()), id: \.element.id) { index, ancestor in
            CommentRowView(
                comment: ancestor,
                feedViewModel: feedViewModel,
                showsReplyAffordance: false,
                threadRail: (index == 0 && spineRoot == nil) ? .origin : .link,
                onMoreTapped: {
                    activeEntryMenuEntry = ancestor
                    withAnimation(.easeOut(duration: 0.25)) {
                        isEntryActionSheetVisible = true
                    }
                }
            )
        }
    }

    // MARK: - Content

    private var anchorHasSpineAbove: Bool {
        spineRoot != nil || !spineAncestors.isEmpty
    }

    /// The anchored comment — the focal object of this screen, and therefore
    /// always the full-width plane. Its avatar anchors the incoming and
    /// outgoing rails without changing its indentation when replies resolve.
    /// The Search-arrival tint wraps it: same token and weight as the
    /// result-row reacquisition tint, zero except during the one-time arrival
    /// animation.
    private var commentContentSection: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(height: 16)

                commentContent

                Color.clear
                    .frame(height: 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Style.Color.composerBackground.opacity(anchorHighlightOpacity))

            bottomSeparator
        }
        .threadSpine(.focus(receives: anchorHasSpineAbove, continues: !directChildren.isEmpty))
    }

    private var bottomSeparator: some View {
        Rectangle()
            .fill(Style.Color.separator)
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }

    private var commentContent: some View {
        EntryProfileRail(entry: displayedComment) {
            VStack(alignment: .leading, spacing: 0) {
                headerRow

                Color.clear
                    .frame(height: 4)

                if !displayedComment.content.isEmpty || displayedComment.isTombstone {
                    contentText

                    Color.clear
                        .frame(height: 12)
                }

                if displayedComment.content.isEmpty && !displayedComment.isTombstone {
                    Color.clear
                        .frame(height: 12)
                }

                commentReplyCounter
            }
        }
        .padding(.leading, Style.Layout.entryContentPadding)
        .padding(.trailing, Style.Layout.entryContentPadding)
    }

    @ViewBuilder
    private var commentReplyCounter: some View {
        let count = threadData?.subtreeCount(for: displayedComment.id) ?? 0
        if count > 0 {
            Text(count == 1 ? "1 comment" : "\(count) comments")
                .font(Style.Typography.face(16))
                .foregroundColor(Style.Color.secondary)
                .frame(height: 24, alignment: .leading)
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: Style.Spacing.x2) {
            EntryIdentityHeader(entry: displayedComment)
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !displayedComment.isTombstone &&
                (displayedComment.share_context_id == nil || displayedComment.user_id == feedViewModel.currentUserId) {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    activeEntryMenuEntry = displayedComment
                    withAnimation(.easeOut(duration: 0.25)) {
                        isEntryActionSheetVisible = true
                    }
                } label: {
                    Icon("ellipsis", glyphSize: Style.Icon.glyphSmall)
                        .foregroundColor(Style.Color.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var contentText: some View {
        if displayedComment.isTombstone {
            MultiplayerTombstoneLabel(entry: displayedComment, repository: feedViewModel.multiplayer, title: "Comment deleted")
                .font(Style.Typography.meta())
                .foregroundStyle(Style.Color.secondary)
        } else {
            FormattedCommentBody(entry: displayedComment, maskedText: rootCommentDisplayContent, feedViewModel: feedViewModel)
        }
    }
}
