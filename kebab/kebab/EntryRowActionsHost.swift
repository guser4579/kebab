//
//  EntryRowActionsHost.swift
//  kebab
//
//  What a list of EntryRowViews needs its host to present: the "…" action
//  sheet and everything it leads to, the reminder sheet, and the failed-sync
//  alert. The feed and the Explore lens lists both host them through these
//  modifiers; each owner keeps its own state and passes it in as bindings.
//

import SwiftUI

extension View {

    /// The "…" action sheet, plus the full-screen editor and collection
    /// picker it opens. `onEntryMoved` runs after a collection move persists.
    func entryActionsHost(
        menuEntry: Binding<Entry?>,
        isMenuVisible: Binding<Bool>,
        editEntry: Binding<Entry?>,
        isEditVisible: Binding<Bool>,
        addToCollectionEntry: Binding<Entry?>,
        isAddToCollectionVisible: Binding<Bool>,
        addToCollectionAppearsInPlace: Binding<Bool>,
        feedViewModel: FeedViewModel,
        openReminderSheet: @escaping (Entry) -> Void,
        onEntryMoved: (() -> Void)? = nil
    ) -> some View {
        modifier(EntryActionsHost(
            menuEntry: menuEntry,
            isMenuVisible: isMenuVisible,
            editEntry: editEntry,
            isEditVisible: isEditVisible,
            addToCollectionEntry: addToCollectionEntry,
            isAddToCollectionVisible: isAddToCollectionVisible,
            addToCollectionAppearsInPlace: addToCollectionAppearsInPlace,
            feedViewModel: feedViewModel,
            openReminderSheet: openReminderSheet,
            onEntryMoved: onEntryMoved
        ))
    }

    /// The reminder sheet: same contextual-sheet chrome as the entry actions.
    /// Deliberately NOT ignoring the keyboard region — the optional note field
    /// needs the sheet to lift.
    func entryReminderHost(entry: Binding<Entry?>, isVisible: Binding<Bool>) -> some View {
        modifier(EntryReminderHost(entry: entry, isVisible: isVisible))
    }

    /// Retry / Discard for a pending entry the server permanently rejected.
    func entryPendingWarningAlert(id: Binding<UUID?>, feedViewModel: FeedViewModel) -> some View {
        let pending = feedViewModel.pendingEntries.first { $0.id == id.wrappedValue }
        let saved = pending?.savedAttachments != nil
        return alert(saved ? "Entry saved" : "Entry couldn’t sync", isPresented: Binding(
            get: { id.wrappedValue != nil && pending != nil },
            set: { if !$0 { id.wrappedValue = nil } }
        ), presenting: pending) { item in
            Button(saved ? "Retry" : "Try again") {
                feedViewModel.retryPending(id: item.id)
            }
            if saved {
                Button("Keep in All") { feedViewModel.keepPendingInAll(id: item.id) }
            } else {
                Button("Discard entry", role: .destructive) { feedViewModel.discardPending(id: item.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text(saved ? "Couldn’t add it to this collection." :
                    "This entry is saved on your phone. Check that its attachments are available and try again, or discard the entry.")
        }
    }
}

// MARK: - Action sheet, editor, collection picker

private struct EntryActionsHost: ViewModifier {

    @Binding var menuEntry: Entry?
    @Binding var isMenuVisible: Bool
    @Binding var editEntry: Entry?
    @Binding var isEditVisible: Bool
    @Binding var addToCollectionEntry: Entry?
    @Binding var isAddToCollectionVisible: Bool
    @Binding var addToCollectionAppearsInPlace: Bool
    let feedViewModel: FeedViewModel
    let openReminderSheet: (Entry) -> Void
    let onEntryMoved: (() -> Void)?

    @EnvironmentObject private var scopeCoordinator: FeedScopeCoordinator
    @EnvironmentObject private var noticeCenter: TransientNoticeCenter
    @EnvironmentObject private var recentActivityStore: RecentActivityStore
    @EnvironmentObject private var searchCorpusStore: SearchCorpusStore
    @EnvironmentObject private var collectionsViewModel: CollectionsViewModel

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if menuEntry != nil {
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.4)
                            .ignoresSafeArea()
                            .transaction { transaction in
                                transaction.animation = nil
                            }
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    isMenuVisible = false
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    menuEntry = nil
                                }
                            }

                        if isMenuVisible, let entry = menuEntry {
                            EntryActionSheetView(
                                entry: entry,
                                onDelete: {
                                    performDelete(entry)
                                },
                                onToggleContentHidden: {
                                    // Optimistic inside toggleEntryHidden: the
                                    // row updates instantly; a genuine failure
                                    // rolls back and surfaces quietly.
                                    Task {
                                        let ok = await feedViewModel.toggleEntryHidden(
                                            id: entry.id,
                                            currentValue: entry.isContentHidden
                                        )
                                        if !ok {
                                            noticeCenter.show("Couldn\u{2019}t update entry")
                                        }
                                    }
                                },
                                onBeginTextEdit: {
                                    let toEdit = entry
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isMenuVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        menuEntry = nil
                                        editEntry = toEdit
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isEditVisible = true
                                        }
                                    }
                                },
                                onRemindMe: {
                                    let target = entry
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isMenuVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        menuEntry = nil
                                        openReminderSheet(target)
                                    }
                                },
                                onAddToCollection: {
                                    let toAdd = entry
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isMenuVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        menuEntry = nil
                                        addToCollectionEntry = toAdd
                                        addToCollectionAppearsInPlace = false
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isAddToCollectionVisible = true
                                        }
                                    }
                                },
                                canEdit: entry.share_context_id == nil || entry.user_id == feedViewModel.currentUserId,
                                onHideFromAll: entry.share_context_id.map { contextID in
                                    { updateShare(entry, contextID: contextID, leave: false) }
                                },
                                onLeaveShare: entry.user_id == feedViewModel.currentUserId ? nil :
                                    entry.share_context_id.map { contextID in
                                        { updateShare(entry, contextID: contextID, leave: true) }
                                    },
                                onDismiss: {
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isMenuVisible = false
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        menuEntry = nil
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
                if isEditVisible, let entry = editEntry {
                    EditEntryFullScreenView(
                        entry: entry,
                        initialText: entry.content,
                        feedViewModel: feedViewModel,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
                                isEditVisible = false
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                editEntry = nil
                            }
                            // No authoritative reload: the optimistic patch in
                            // updateEntryContent is the visible truth and fans
                            // out to every warm scope. A reload here could
                            // even race the in-flight persist and briefly
                            // revert the edit.
                        },
                        onPersistSuccess: {
                            // Editing is a strong resume signal.
                            recentActivityStore.record(
                                rootId: entry.root_id ?? entry.id,
                                contextEntryId: entry.id,
                                kind: .edited
                            )
                        },
                        onPersistFailure: {
                            // updateEntryContent already rolled the row back.
                            noticeCenter.show("Couldn\u{2019}t save edit")
                        }
                    )
                    .transition(.move(edge: .bottom))
                }
            }
            .overlay {
                if isAddToCollectionVisible, let entry = addToCollectionEntry {
                    AddToCollectionFullScreenView(
                        entry: entry,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
                                isAddToCollectionVisible = false
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                addToCollectionEntry = nil
                                addToCollectionAppearsInPlace = false
                            }
                        },
                        onConfirm: { oldId, newId in
                            // Local-first move: membership patches every warm
                            // scope immediately via the fan-out; persistence
                            // runs behind, counts reconcile quietly.
                            searchCorpusStore.markStale()
                            Task {
                                let ok = await feedViewModel.moveEntry(id: entry.id, from: oldId, to: newId)
                                collectionsViewModel.refreshQuietly()
                                if !ok {
                                    noticeCenter.show("Couldn\u{2019}t move entry")
                                }
                                onEntryMoved?()
                            }
                        }
                    )
                    // Quick-action path appears in place (a quiet fade in its
                    // final position); the ellipsis path keeps its slide.
                    .transition(addToCollectionAppearsInPlace ? .opacity : .move(edge: .bottom))
                }
            }
    }

    private func performDelete(_ entry: Entry) {
        if entry.share_context_id != nil {
            Task {
                if await !feedViewModel.deleteSharedEntry(entry) { noticeCenter.show("Couldn’t delete shared entry") }
            }
            return
        }
        let removals = scopeCoordinator.removeForDelete(id: entry.id)
        Task {
            let deleted = await feedViewModel.deleteEntry(id: entry.id)
            if !deleted {
                scopeCoordinator.restoreAfterFailedDelete(removals)
                noticeCenter.show("Failed to delete")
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
            } catch {
                noticeCenter.show("Couldn’t update sharing")
            }
        }
    }
}

// MARK: - Reminder sheet

private struct EntryReminderHost: ViewModifier {

    @Binding var entry: Entry?
    @Binding var isVisible: Bool

    @EnvironmentObject private var reminderStore: ReminderStore

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                EntryPartialSheetOverlay(presented: entry != nil, visible: isVisible, dismiss: dismiss) {
                    if let entry {
                        ReminderSheetView(
                            entry: entry,
                            existing: reminderStore.activeReminder(for: entry.id),
                            authorization: reminderStore.authorization,
                            onSet: { mode, fireAt, note in
                                await reminderStore.save(entry: entry, mode: mode, fireAt: fireAt, note: note)
                            },
                            onRemove: { Task { await reminderStore.removeReminder(entryId: entry.id) } },
                            onDismiss: dismiss
                        )
                    }
                }
            }
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.25)) {
            isVisible = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            entry = nil
        }
    }
}


struct EntryPartialSheetOverlay<Sheet: View>: View {
    let presented: Bool
    let visible: Bool
    let dismiss: () -> Void
    @ViewBuilder let sheet: () -> Sheet

    var body: some View {
        if presented {
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .transaction { $0.animation = nil }
                    .onTapGesture(perform: dismiss)
                    .accessibilityHidden(true)

                if visible {
                    sheet().transition(.move(edge: .bottom))
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }
}

extension EnvironmentValues {
    @Entry var showEntryShare: ((Entry) -> Void)?
}

extension View {
    func entryShareHost(feedViewModel: FeedViewModel) -> some View {
        modifier(EntryShareHost(feedViewModel: feedViewModel))
    }
}

private struct EntryShareHost: ViewModifier {
    let feedViewModel: FeedViewModel
    @State private var entry: Entry?
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .environment(\.showEntryShare) { entry in
                guard self.entry == nil else { return }
                self.entry = entry
                withAnimation(.easeOut(duration: 0.25)) { visible = true }
            }
            .accessibilityHidden(visible)
            .overlay(alignment: .bottom) {
                EntryPartialSheetOverlay(presented: entry != nil, visible: visible, dismiss: dismiss) {
                    if let entry {
                        MultiplayerShareView(entry: entry, feedViewModel: feedViewModel, onDismiss: dismiss)
                            .id(entry.id)
                    }
                }
            }
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.25)) { visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { entry = nil }
    }
}
