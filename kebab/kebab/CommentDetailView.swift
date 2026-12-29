//
//  CommentDetailView.swift
//  kebab
//

import Combine
import SwiftUI

struct CommentDetailView: View {

    let comment: Entry
    let rootId: UUID
    @ObservedObject var feedViewModel: FeedViewModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    // Search infrastructure: deliberate opens and thread actions are resume
    // signals; thread mutations mark the search corpus stale.
    @EnvironmentObject private var recentActivityStore: RecentActivityStore
    @EnvironmentObject private var noticeCenter: TransientNoticeCenter
    @EnvironmentObject private var reminderStore: ReminderStore

    @State private var didRecordOpen = false
    @State private var displayedComment: Entry
    @State private var composerText: String
    private let composerDraftKey: String?
    @State private var composerFocusRequest = false
    @State private var isReplyEditorOpen = false
    @StateObject private var replyEditor: ReplyEditorDraft
    @Environment(\.accessibilityReduceMotion) private var reduceEditorMotion

    private var replyText: Binding<String> {
        Binding(get: { composerText }, set: { content in
            composerText = content
            ComposerReplyDraft.save(content, key: composerDraftKey)
        })
    }

    private func openReplyEditor(focused: Bool) {
        replyEditor.selection.returnsToKeyboard = focused
        withAnimation(reduceEditorMotion ? nil : .easeOut(duration: 0.25)) { isReplyEditorOpen = true }
    }

    private func closeReplyEditor() {
        if replyEditor.selection.returnsToKeyboard { composerFocusRequest = true }
        else { dismissEditorKeyboard() }
        withAnimation(reduceEditorMotion ? nil : .easeOut(duration: 0.25)) { isReplyEditorOpen = false }
    }

    private func sendReply(_ content: String) -> Bool {
        let saved = replyEditor.send(content, parent: displayedComment, feed: feedViewModel)
        replySaveFailed = !saved
        return saved
    }
    @State private var activeEntryMenuEntry: Entry?
    @State private var isEntryActionSheetVisible = false
    @State private var fullScreenEditEntry: Entry?
    @State private var isFullScreenEditVisible = false
    /// Source of truth for the thread: optimistic mutations edit this array
    /// directly; `threadData` (and the spine derived with it) is always
    /// rebuilt from it in the same beat.
    @State private var threadEntries: [Entry] = []
    @State private var threadData: ThreadData?
    @State private var contextRoot: Entry?
    @State private var reminderSheetRequest: EntryReminderRequest?
    @State private var isReminderSheetVisible = false
    @State private var resolvedMissingRoot = false
    @State private var focusTop: CGFloat?
    @State private var viewportHeight: CGFloat = 0
    @State private var hasPositionedFocus = false
    @Namespace private var threadContentSpace
    /// Revision of the last complete fetch applied to this screen.
    @State private var loadedThreadRevision: Int?
    @State private var replySaveFailed = false

    nonisolated private struct FocusMeasurement: Equatable, Sendable {
        let top: CGFloat
        let historyReady: Bool
    }

    init(
        comment: Entry,
        rootId: UUID,
        feedViewModel: FeedViewModel,
        snapshot: FeedViewModel.LocalThread? = nil
    ) {
        self.comment = comment
        self.rootId = rootId
        self.feedViewModel = feedViewModel
        let draftKey = feedViewModel.currentUserId.map { ComposerReplyDraft.key(owner: $0, parent: comment.id) }
        composerDraftKey = draftKey
        _replyEditor = StateObject(wrappedValue: ReplyEditorDraft(parent: comment.id))
        _composerText = State(initialValue: ComposerReplyDraft.read(key: draftKey))
        _displayedComment = State(initialValue: comment)
        // Confirmed rows from the previous focus are already authorized
        // and let the new screen present its history on the first frame.
        let local = snapshot ?? feedViewModel.localThread(rootId: rootId)
        _threadEntries = State(initialValue: local.comments)
        _threadData = State(initialValue: local.data ?? (local.comments.isEmpty ? nil : ThreadData(entries: local.comments)))
        _contextRoot = State(initialValue: local.root)
    }

    private var presentation: FocusedThread {
        FocusedThread(rootID: rootId, root: contextRoot, focus: displayedComment,
                      data: threadData, pending: feedViewModel.pendingReplies)
    }

    private func showCommentMenu(_ comment: Entry) {
        activeEntryMenuEntry = comment
        withAnimation(.easeOut(duration: 0.25)) {
            isEntryActionSheetVisible = true
        }
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                DetailHeaderBar(title: "Comment", onBack: { dismiss() })

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            let thread = presentation
                            let historyReady = threadData != nil && (contextRoot != nil || resolvedMissingRoot)
                            VStack(alignment: .leading, spacing: 0) {
                                if let root = contextRoot {
                                    rootContext(root)
                                }

                                ForEach(thread.ancestors) { ancestor in
                                    CommentRowView(
                                        comment: ancestor,
                                        feedViewModel: feedViewModel,
                                        showsReplyAffordance: false,
                                        inHistory: true,
                                        onMoreTapped: { showCommentMenu(ancestor) }
                                    )
                                }

                                focusedComment
                                    .id(displayedComment.id)
                                    .onGeometryChange(for: FocusMeasurement.self) {
                                        FocusMeasurement(top: $0.frame(in: .named(threadContentSpace)).minY,
                                                         historyReady: historyReady)
                                    } action: {
                                        focusTop = $0.historyReady ? $0.top : nil
                                        positionInitialFocus(proxy)
                                    }
                            }
                            .threadHistoryConnectors(nodes: thread.historyNodes)

                            ThreadReplyList(
                                presentation: thread,
                                snapshot: .init(root: contextRoot, comments: threadEntries, data: threadData),
                                feedViewModel: feedViewModel,
                                rootID: rootId,
                                onMoreTapped: showCommentMenu
                            )
                        }
                        .coordinateSpace(name: threadContentSpace)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        viewportHeight = $0
                        positionInitialFocus(proxy)
                    }
                    .onScrollPhaseChange { _, phase in
                        if phase == .interacting {
                            hasPositionedFocus = true
                        }
                    }
                    .onAppear {
                        if feedViewModel.isEntryDeleted(displayedComment.id) { dismiss() }
                        positionInitialFocus(proxy)
                    }
                    .background(Style.Color.background)
                    .foregroundColor(Style.Color.primaryText)
                }
            }
            .safeAreaInset(edge: .bottom) {
                ComposerView(
                    text: replyText,
                    maxHeight: geometry.size.height * Style.Layout.composerMaxHeightFraction,
                    placeholder: "Add comment", photoDraft: replyEditor.photos,
                    requestFocus: $composerFocusRequest, sendLabel: "Send comment", onSent: sendReply,
                    fileStager: replyEditor.files, selection: replyEditor.selection,
                    onOpenRichText: { openReplyEditor(focused: $0) }
                )
                .disabled(displayedComment.isTombstone)
                .hiddenBehindFullScreen(fullScreenEditEntry != nil || isReplyEditorOpen)
            }
            .composerOptionsHost()
            .accessibilityHidden(isReplyEditorOpen || activeEntryMenuEntry != nil || fullScreenEditEntry != nil || reminderSheetRequest != nil)
            .task(id: feedViewModel.currentUserId) {
                replyEditor.configure(owner: feedViewModel.currentUserId) { noticeCenter.show($0) }
            }
            .overlay {
                if isReplyEditorOpen {
                    FullScreenEntryEditor(text: replyText, photos: replyEditor.photos, files: replyEditor.files,
                        retained: .constant([]), stagedLink: .constant(nil), selection: replyEditor.selection,
                        title: "Reply", actionLabel: "Send comment",
                        onClose: closeReplyEditor, onSubmit: { sendReply($0) }) { EmptyView() }
                    .transition(reduceEditorMotion ? .identity : .move(edge: .bottom))
                }
            }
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
                                        || presentation.ancestors.contains { $0.id == sheetEntry.id }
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
                        }
                    )
                    .transition(reduceEditorMotion ? .identity : .move(edge: .bottom))
                }
            }
            .entryReminderHost(request: $reminderSheetRequest, isVisible: $isReminderSheetVisible)
            .background(Style.Color.background)
            .ignoresSafeArea(edges: .top)
        }
        .background(Style.Color.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .task(id: rootId) {
            guard contextRoot == nil else { return }
            if let root = try? await feedViewModel.authorizedEntry(id: rootId), !Task.isCancelled {
                contextRoot = feedViewModel.checklistEntry(root)
            }
            if !Task.isCancelled { resolvedMissingRoot = true }
        }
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
        .onReceive(feedViewModel.sharedAccessRevoked) { rootID in
            guard rootID == self.rootId else { return }
            feedViewModel.evictDownloadedAttachments(from: [displayedComment] + threadEntries + [contextRoot].compactMap { $0 })
            setThread([])
            dismiss()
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
            if let root = contextRoot, root.id == update.entry.id {
                contextRoot = update.applying(to: root)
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
            if let root = contextRoot, root.id == id {
                contextRoot = snapshot.merging(into: root)
            }
        }
        .onReceive(feedViewModel.replyConfirmed) { reply in
            applyReply(reply)
        }
        .onReceive(feedViewModel.sharedEntryChanged.merge(with: feedViewModel.attachmentEditConfirmed)) { row in
            if row.id == contextRoot?.id {
                contextRoot = row
            } else {
                applyReply(row)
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

    private func applyReply(_ row: Entry) {
        let updated = FocusedThread.mergingReply(row, into: threadEntries, rootID: rootId)
        guard updated != threadEntries else { return }
        if row.id == displayedComment.id { displayedComment = row }
        setThread(updated)
    }

    private func setThread(_ entries: [Entry]) {
        threadEntries = entries
        threadData = ThreadData(entries: entries)
        if let root = feedViewModel.localThread(rootId: rootId).root,
           contextRoot.map({ root.revision > $0.revision }) ?? true {
            contextRoot = root
        }
    }

    private func positionInitialFocus(_ proxy: ScrollViewProxy) {
        guard !hasPositionedFocus, let focusTop, viewportHeight > 0 else { return }
        hasPositionedFocus = true

        // Keep short context visible on arrival. For a tall path reveal the
        // focus once, leaving some history above it as an upward cue.
        if ThreadRailGeometry.needsFocusReveal(contextHeight: focusTop, viewportHeight: viewportHeight) {
            let focusedID = displayedComment.id
            DispatchQueue.main.async {
                proxy.scrollTo(focusedID, anchor: UnitPoint(x: 0, y: 0.2))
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

    // MARK: - History and focus

    private func rootContext(_ root: Entry) -> some View {
        ZStack(alignment: .leading) {
            NavigationLink(destination: EntryDetailView(entry: root, feedViewModel: feedViewModel)) {
                Color.clear.contentShape(Rectangle())
            }

            EntryContentView(
                entry: root,
                commentCount: threadData?.totalCount ?? root.comment_count ?? 0,
                showsEllipsis: false,
                showsEntryActions: false,
                inHistory: true,
                reminder: reminderStore.reminder(for: root.id),
                remindersCanDeliver: reminderStore.authorization.canDeliver,
                onReminderTapped: {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    reminderSheetRequest = EntryReminderRequest(entry: root, start: .editCurrent)
                    withAnimation(.easeOut(duration: 0.25)) { isReminderSheetVisible = true }
                },
                sharingViewModel: feedViewModel,
                onToggleChecklistItem: { entry, index in
                    feedViewModel.toggleChecklistItem(entry: entry, lineIndex: index)
                }
            )
            .padding(.vertical, Style.Spacing.x4)
        }
    }

    private var focusedComment: some View {
        CommentRowView(
            comment: displayedComment,
            feedViewModel: feedViewModel,
            subtreeCount: threadData?.subtreeCount(for: displayedComment.id) ?? 0,
            inHistory: true,
            onMoreTapped: { showCommentMenu(displayedComment) },
            onReplyTapped: { composerFocusRequest = true }
        )
    }
}
