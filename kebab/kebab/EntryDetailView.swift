//
//  EntryDetailView.swift
//  kebab
//

import Combine
import SwiftUI
import Supabase

struct EntryDetailView: View {

    let entry: Entry
    @ObservedObject var feedViewModel: FeedViewModel
    /// When non-nil, the view is in collection context: resurface is hidden,
    /// the action sheet shows "Move entry" instead of "Add to collection".
    var onRemoveFromCollection: (() async -> Void)? = nil
    /// Focuses the comment composer on arrival (post-capture Comment quick
    /// action): keyboard up, zero extra taps between jot and think.
    var autoFocusComposer: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    // Search infrastructure: deliberate opens and thread actions are resume
    // signals; thread mutations mark the search corpus stale.
    @EnvironmentObject private var recentActivityStore: RecentActivityStore
    @EnvironmentObject private var searchCorpusStore: SearchCorpusStore
    // Warm scope stores + transient notices: deletes from this screen use the
    // same optimistic remove/restore path as the feed, and surface a failure
    // from a place that still exists after this screen dismisses.
    @EnvironmentObject private var scopeCoordinator: FeedScopeCoordinator
    @EnvironmentObject private var noticeCenter: TransientNoticeCenter
    @EnvironmentObject private var collectionsViewModel: CollectionsViewModel
    /// Reminder truth for this entry: the affordance, the delivered-note
    /// banner, and the editor all read from here.
    @EnvironmentObject private var reminderStore: ReminderStore

    @State private var didRecordOpen = false
    @State private var displayedRootEntry: Entry
    @State private var composerText: String
    private let composerDraftKey: String?
    @State private var composerFocusRequest = false
    @State private var isReplyEditorOpen = false
    @State private var replyShowsAttachments = false
    @StateObject private var replyEditor: ReplyEditorDraft
    @Environment(\.accessibilityReduceMotion) private var reduceEditorMotion

    private var replyText: Binding<String> {
        Binding(get: { composerText }, set: { content in
            composerText = content
            ComposerReplyDraft.save(content, key: composerDraftKey)
        })
    }

    private func openReplyEditor(focused: Bool, attachments: Bool = false) {
        replyEditor.selection.returnsToKeyboard = focused
        replyShowsAttachments = attachments
        withAnimation(reduceEditorMotion ? nil : .easeOut(duration: 0.25)) { isReplyEditorOpen = true }
    }

    private func closeReplyEditor() {
        if replyEditor.selection.returnsToKeyboard { composerFocusRequest = true }
        else { dismissEditorKeyboard() }
        withAnimation(reduceEditorMotion ? nil : .easeOut(duration: 0.25)) { isReplyEditorOpen = false }
    }

    private func sendReply(_ content: String) -> Bool {
        let saved = replyEditor.send(content, parent: displayedRootEntry, feed: feedViewModel)
        replySaveFailed = !saved
        return saved
    }
    @State private var activeEntryMenuEntry: Entry?
    @State private var isEntryActionSheetVisible = false
    @State private var fullScreenEditEntry: Entry?
    @State private var isFullScreenEditVisible = false
    @State private var isAddToCollectionVisible = false
    /// Source of truth for the thread: optimistic mutations edit this array
    /// directly; `threadData` is always derived from it in the same beat.
    @State private var threadEntries: [Entry] = []
    @State private var threadData: ThreadData?
    /// Revision of the last complete fetch applied to this screen.
    @State private var loadedThreadRevision: Int?
    @State private var replySaveFailed = false
    @State private var isReminderSheetVisible = false
    @State private var isReminderSheetPresented = false

    init(
        entry: Entry,
        feedViewModel: FeedViewModel,
        onRemoveFromCollection: (() async -> Void)? = nil,
        autoFocusComposer: Bool = false
    ) {
        self.entry = entry
        self.feedViewModel = feedViewModel
        self.onRemoveFromCollection = onRemoveFromCollection
        self.autoFocusComposer = autoFocusComposer
        let draftKey = feedViewModel.currentUserId.map { ComposerReplyDraft.key(owner: $0, parent: entry.id) }
        composerDraftKey = draftKey
        _replyEditor = StateObject(wrappedValue: ReplyEditorDraft(parent: entry.id))
        _composerText = State(initialValue: ComposerReplyDraft.read(key: draftKey))
        _displayedRootEntry = State(initialValue: entry)
        // Thread geometry is decided before the first frame, not after the
        // fetch: the comments are already on-device, so seed from them here.
        // A cold miss yields the normal zero-comment layout and the fetch
        // fills it in.
        let seed = feedViewModel.localThread(rootId: entry.id).comments
        _threadEntries = State(initialValue: seed)
        _threadData = State(initialValue: seed.isEmpty ? nil : ThreadData(entries: seed))
    }

    private var presentation: FocusedThread {
        FocusedThread(rootID: displayedRootEntry.id, root: displayedRootEntry, focus: displayedRootEntry,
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
                DetailHeaderBar(title: "Entry", onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        entryContentSection

                        // The reminder's own words, kept where they are
                        // useful: below the entry, above the conversation.
                        // Never a comment, never auto-dismissed.
                        if let note = reminderStore.pendingNote(for: displayedRootEntry.id) {
                            ReminderNoteBannerView(note: note) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    reminderStore.dismissNote(entryId: displayedRootEntry.id)
                                }
                            }
                        }

                        ThreadReplyList(
                            presentation: presentation,
                            snapshot: .init(root: displayedRootEntry, comments: threadEntries, data: threadData),
                            feedViewModel: feedViewModel,
                            rootID: displayedRootEntry.id,
                            onMoreTapped: showCommentMenu
                        )
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .frame(maxWidth: .infinity)
                .onAppear { syncDisplayedRootFromWarmScopes() }
                .background(Style.Color.background)
                .foregroundColor(Style.Color.primaryText)
            }
            .safeAreaInset(edge: .bottom) {
                ComposerView(
                    text: replyText,
                    maxHeight: geometry.size.height * Style.Layout.composerMaxHeightFraction,
                    placeholder: "Add comment", photoDraft: replyEditor.photos,
                    requestFocus: $composerFocusRequest, sendLabel: "Send comment", onSent: sendReply,
                    fileStager: replyEditor.files, selection: replyEditor.selection,
                    onExpand: { openReplyEditor(focused: $0) },
                    onOpenAttachments: { openReplyEditor(focused: $0, attachments: true) }
                )
                .disabled(displayedRootEntry.isTombstone)
                .hiddenBehindFullScreen(fullScreenEditEntry != nil || isReplyEditorOpen)
            }
            .accessibilityHidden(isReplyEditorOpen || activeEntryMenuEntry != nil || fullScreenEditEntry != nil || isAddToCollectionVisible)
            .task {
                if autoFocusComposer {
                    do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                    guard !Task.isCancelled, fullScreenEditEntry == nil, activeEntryMenuEntry == nil else { return }
                    composerFocusRequest = true
                }
            }
            .task(id: feedViewModel.currentUserId) {
                replyEditor.configure(owner: feedViewModel.currentUserId) { noticeCenter.show($0) }
            }
            .overlay {
                if isReplyEditorOpen {
                    FullScreenEntryEditor(text: replyText, photos: replyEditor.photos, files: replyEditor.files,
                        retained: .constant([]), stagedLink: .constant(nil), selection: replyEditor.selection,
                        title: "New comment", actionLabel: "Send comment",
                        attachmentMenuInitiallyOpen: replyShowsAttachments,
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
                                    if sheetEntry.parent_id != nil {
                                        deleteCommentOptimistically(sheetEntry)
                                    } else {
                                        performRootDelete(sheetEntry)
                                    }
                                },
                                onToggleContentHidden: {
                                    // Optimistic: this screen's copy updates in
                                    // the same beat as the tap; the shared model
                                    // patch fans out to warm scopes underneath.
                                    let wasHidden = sheetEntry.isContentHidden
                                    if sheetEntry.parent_id != nil {
                                        setThread(threadEntries.map {
                                            $0.id == sheetEntry.id ? $0.withIsContentHidden(!wasHidden) : $0
                                        })
                                    } else {
                                        displayedRootEntry = displayedRootEntry.withIsContentHidden(!wasHidden)
                                    }
                                    feedViewModel.persistThreadChange(rootId: sheetEntry.root_id) {
                                        let succeeded = await feedViewModel.toggleEntryHidden(
                                            id: sheetEntry.id,
                                            currentValue: wasHidden
                                        )
                                        if !succeeded {
                                            if sheetEntry.parent_id != nil {
                                                setThread(threadEntries.map {
                                                    $0.id == sheetEntry.id ? $0.withIsContentHidden(wasHidden) : $0
                                                })
                                            } else {
                                                displayedRootEntry = displayedRootEntry.withIsContentHidden(wasHidden)
                                            }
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
                                onRemindMe: sheetEntry.parent_id == nil ? {
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isEntryActionSheetVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        activeEntryMenuEntry = nil
                                        openReminderSheet()
                                    }
                                } : nil,
                                onAddToCollection: onRemoveFromCollection != nil ? nil : {
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isEntryActionSheetVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        activeEntryMenuEntry = nil
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isAddToCollectionVisible = true
                                        }
                                    }
                                },
                                onMoveEntry: onRemoveFromCollection != nil ? {
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isEntryActionSheetVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        activeEntryMenuEntry = nil
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isAddToCollectionVisible = true
                                        }
                                    }
                                } : nil,
                                canEdit: sheetEntry.share_context_id == nil || sheetEntry.user_id == feedViewModel.currentUserId,
                                onHideFromAll: sheetEntry.parent_id == nil ? sheetEntry.share_context_id.map { contextID in
                                    { updateShare(sheetEntry, contextID: contextID, leave: false) }
                                } : nil,
                                onLeaveShare: sheetEntry.parent_id == nil && sheetEntry.user_id != feedViewModel.currentUserId ?
                                    sheetEntry.share_context_id.map { contextID in
                                        { updateShare(sheetEntry, contextID: contextID, leave: true) }
                                    } : nil,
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
                    .transition(.move(edge: .bottom))
                }
            }
            .overlay {
                if isAddToCollectionVisible {
                    AddToCollectionFullScreenView(
                        entry: displayedRootEntry,
                        title: onRemoveFromCollection != nil ? "Move entry" : "Add to collection",
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
                                isAddToCollectionVisible = false
                            }
                        },
                        onConfirm: { oldId, newId in
                            // Local-first move; the fan-out patches this
                            // screen's root via the shared model sync.
                            searchCorpusStore.markStale()
                            Task {
                                let ok = await feedViewModel.moveEntry(
                                    id: displayedRootEntry.id,
                                    from: oldId,
                                    to: newId
                                )
                                collectionsViewModel.refreshQuietly()
                                if !ok {
                                    noticeCenter.show("Couldn\u{2019}t move entry")
                                }
                            }
                        }
                    )
                    .transition(.move(edge: .bottom))
                }
            }
            .overlay(alignment: .bottom) {
                EntryPartialSheetOverlay(presented: isReminderSheetPresented, visible: isReminderSheetVisible,
                                         dismiss: dismissReminderSheet) {
                    ReminderSheetView(
                        entry: displayedRootEntry,
                        existing: reminderStore.activeReminder(for: displayedRootEntry.id),
                        authorization: reminderStore.authorization,
                        onSet: { mode, fireAt, note in
                            await reminderStore.save(entry: displayedRootEntry, mode: mode, fireAt: fireAt, note: note)
                        },
                        onRemove: { Task { await reminderStore.removeReminder(entryId: displayedRootEntry.id) } },
                        onDismiss: dismissReminderSheet
                    )
                }
            }
            .entryShareHost(feedViewModel: feedViewModel)
            .background(Style.Color.background)
            .ignoresSafeArea(edges: .top)
        }
        .background(Style.Color.background.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .enablesSwipeBack()
        .task(id: feedViewModel.readableThreadRevision(rootId: displayedRootEntry.id)) {
            await feedViewModel.refreshThread(rootId: displayedRootEntry.id, since: loadedThreadRevision) { entries, revision in
                if threadData == nil || !FeedViewModel.isSameThread(entries, threadEntries) {
                    setThread(entries)
                }
                loadedThreadRevision = revision
            }
        }
        .task(id: scenePhase == .active ? displayedRootEntry.share_context_id : nil) {
            guard scenePhase == .active, displayedRootEntry.share_context_id != nil else { return }
            while !Task.isCancelled {
                do {
                    guard let fresh = try await feedViewModel.authorizedEntry(id: displayedRootEntry.id) else {
                        setThread([])
                        dismiss()
                        return
                    }
                    guard !Task.isCancelled else { return }
                    // The one-row read doesn't project the count from the All feed.
                    let current = feedViewModel.checklistEntry(fresh)
                    if current.revision >= displayedRootEntry.revision {
                        displayedRootEntry = current.withCommentCount(displayedRootEntry.comment_count)
                    }
                    await feedViewModel.refreshThread(rootId: fresh.id, since: nil) { entries, revision in
                        if !FeedViewModel.isSameThread(entries, threadEntries) { setThread(entries) }
                        loadedThreadRevision = revision
                    }
                } catch {
                    // No new access projection was obtained. The local
                    // composer and its outbox remain usable while offline.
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
            if displayedRootEntry.id == update.entry.id {
                displayedRootEntry = update.applying(to: displayedRootEntry)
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
            if displayedRootEntry.id == id {
                displayedRootEntry = snapshot.merging(into: displayedRootEntry)
            }
        }
        .onReceive(feedViewModel.replyConfirmed) { reply in
            applyReply(reply)
        }
        .onReceive(feedViewModel.sharedEntryChanged.merge(with: feedViewModel.attachmentEditConfirmed)) { row in
            if row.id == displayedRootEntry.id {
                displayedRootEntry = row.withCommentCount(displayedRootEntry.comment_count)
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
            // Deliberate open — a valid (weaker) resume signal, recorded once
            // per visit so returning from deeper pushes doesn't overwrite a
            // stronger action taken inside.
            if !didRecordOpen {
                didRecordOpen = true
                recentActivityStore.record(
                    rootId: displayedRootEntry.id,
                    contextEntryId: displayedRootEntry.id,
                    kind: .viewed
                )
            }
            // Revisiting is what ends a delivered reminder's unread state —
            // and while we're here, a reminder that fires for THIS entry
            // shouldn't interrupt with a banner.
            reminderStore.currentlyViewedEntryId = displayedRootEntry.id
            reminderStore.markOpened(entryId: displayedRootEntry.id)
        }
        .onDisappear {
            if reminderStore.currentlyViewedEntryId == displayedRootEntry.id {
                reminderStore.currentlyViewedEntryId = nil
            }
        }
    }

    private func openReminderSheet() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
        isReminderSheetPresented = true
        withAnimation(.easeOut(duration: 0.25)) {
            isReminderSheetVisible = true
        }
    }

    private func dismissReminderSheet() {
        withAnimation(.easeOut(duration: 0.25)) {
            isReminderSheetVisible = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            isReminderSheetPresented = false
        }
    }

    private func applyReply(_ row: Entry) {
        let updated = FocusedThread.mergingReply(row, into: threadEntries, rootID: displayedRootEntry.id)
        if updated != threadEntries { setThread(updated) }
    }

    private func setThread(_ entries: [Entry]) {
        threadEntries = entries
        threadData = ThreadData(entries: entries)
    }

    /// Optimistic root deletion, matching the feed's behavior: the entry
    /// leaves every warm scope and this screen dismisses in the same beat;
    /// the backend delete (with its own transport retries) runs invisibly.
    /// A genuine failure restores the entry everywhere and surfaces a
    /// transient notice from the feed, which is what's on screen by then.
    private func performRootDelete(_ entry: Entry) {
        if entry.share_context_id != nil {
            Task {
                if await !feedViewModel.deleteSharedEntry(entry) { noticeCenter.show("Couldn’t delete shared entry") }
            }
            return
        }
        let removals = scopeCoordinator.removeForDelete(id: entry.id)
        // The entry's whole thread dies with it (parent_id cascade). Tombstone
        // it in the same beat so a Recent Activity item pointing into this
        // thread can't push a comment screen onto a deleted object.
        let doomed = Set([entry.id] + threadEntries.map(\.id))
        feedViewModel.noteEntriesDeleted(doomed)
        dismiss()
        Task {
            let deleted = await feedViewModel.deleteEntry(id: entry.id)
            if !deleted {
                feedViewModel.retractEntriesDeleted(doomed)
                scopeCoordinator.restoreAfterFailedDelete(removals)
                noticeCenter.show("Failed to delete")
            }
        }
    }

    /// Local-first comment deletion: the subtree and the counter update
    /// immediately; a genuine backend failure restores both from truth.
    private func deleteCommentOptimistically(_ comment: Entry) {
        if comment.share_context_id != nil {
            Task {
                if await !feedViewModel.deleteSharedEntry(comment) { noticeCenter.show("Couldn’t delete comment") }
            }
            return
        }
        let doomed = subtreeIds(of: comment.id)
        let removedCount = (threadData?.subtreeCount(for: comment.id) ?? 0) + 1
        setThread(threadEntries.filter { !doomed.contains($0.id) })
        // Same tombstone contract as CommentDetailView: the cascade is dead
        // everywhere at once, so nothing (a Recent Activity deep link, a
        // still-open comment screen) can open a member of the subtree and
        // render a ghost until the server answers.
        feedViewModel.noteEntriesDeleted(doomed)
        feedViewModel.applyCommentCountDelta(rootId: displayedRootEntry.id, delta: -removedCount)

        feedViewModel.persistThreadChange(rootId: displayedRootEntry.id) {
            let ok = await feedViewModel.deleteEntry(id: comment.id)
            if !ok {
                feedViewModel.retractEntriesDeleted(doomed)
                feedViewModel.applyCommentCountDelta(rootId: displayedRootEntry.id, delta: removedCount)
            }
        }
    }

    private func updateShare(_ entry: Entry, contextID: UUID, leave: Bool) {
        guard let repository = feedViewModel.multiplayer else { return }
        Task {
            do {
                if leave { try await repository.leave(contextID) }
                else { try await repository.hide(contextID) }
                scopeCoordinator.removeEverywhere(id: entry.id)
                if leave { dismiss() }
            } catch {
                noticeCenter.show("Couldn’t update sharing")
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

    /// Realigns local root state with the warm scope stores on appearance —
    /// mutations made elsewhere (feed row actions while this screen was
    /// deeper in the stack) land here without any whole-corpus mirror.
    private func syncDisplayedRootFromWarmScopes() {
        if let updated = scopeCoordinator.entry(id: displayedRootEntry.id), !updated.isPending {
            displayedRootEntry = updated
        }
    }

    // MARK: - Content

    private var entryContentSection: some View {
        entryContent
            .padding(.vertical, Style.Spacing.x4)
    }

    // Shared presentation with the thread spine in CommentDetailView; this
    // host wires the fully interactive variant.
    private var entryContent: some View {
        VStack(alignment: .leading, spacing: 0) {
        EntryContentView(
            entry: displayedRootEntry,
            commentCount: threadData.map(\.totalCount) ?? displayedRootEntry.comment_count ?? 0,
            showResurface: onRemoveFromCollection == nil,
            reminder: reminderStore.reminder(for: displayedRootEntry.id),
            remindersCanDeliver: reminderStore.authorization.canDeliver,
            onReminderTapped: { openReminderSheet() },
            onMoreTapped: {
                activeEntryMenuEntry = displayedRootEntry
                withAnimation(.easeOut(duration: 0.25)) {
                    isEntryActionSheetVisible = true
                }
            },
            onResurfaceTapped: {
                let current = displayedRootEntry
                recentActivityStore.record(rootId: current.id, contextEntryId: current.id, kind: .resurfaced)
                feedViewModel.resurfaceEntry(entry: current)
            },
            onCommentTapped: { composerFocusRequest = true },
            sharingViewModel: feedViewModel,
            onToggleChecklistItem: displayedRootEntry.share_context_id != nil &&
                displayedRootEntry.user_id != feedViewModel.currentUserId ? nil : { entry, lineIndex in
                feedViewModel.toggleChecklistItem(entry: entry, lineIndex: lineIndex)
            }
        )
        if displayedRootEntry.share_context_id != nil {
            MultiplayerReferencesView(entry: displayedRootEntry, feedViewModel: feedViewModel)
        }
        }
    }

}
