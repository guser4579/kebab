import Combine
import SwiftUI
import Supabase

extension EnvironmentValues {
    @Entry var onActivitySourceRevoked: ((UUID) -> Void)?
    @Entry var activityCenterStore: ActivityCenterStore?
    @Entry var acknowledgeVisibleReply: ((ActivityReplyTarget) async -> Void)?
    @Entry var focusedActivityReplyID: UUID?
    @Entry var discardReplyActivity: ((UUID) -> Void)?
    @Entry var sharedPeopleRevision = 0
}

@Observable
private final class FeedTextDraft {
    private let storageKey: String
    var text: String {
        didSet { UserDefaults.standard.set(text, forKey: storageKey) }
    }

    init(storageKey: String) {
        self.storageKey = storageKey
        text = UserDefaults.standard.string(forKey: storageKey) ?? ""
    }
}

/// Read the shared draft inside the editor so typing does not rebuild feed rows.
private struct FeedDraftEditor<Editor: View>: View {
    @Bindable var draft: FeedTextDraft
    @ViewBuilder let editor: (Binding<String>) -> Editor

    var body: some View {
        editor($draft.text)
    }
}

struct MainAppView: View {

    /// UserDefaults key backing the feed composer draft, so an in-progress
    /// message survives app termination and failed sends.
    private static let feedDraftKey = "composer.draft.feed"
    /// A staged link survives alongside the text draft.
    private static let feedLinkDraftKey = "composer.draft.feed.link"

    private let supabase: SupabaseClient
    @StateObject private var feedViewModel: FeedViewModel
    @StateObject private var collectionsViewModel: CollectionsViewModel
    /// Session-lived registry of per-scope feed stores: every visited scope
    /// stays warm with its own pages, position, and unseen state.
    @StateObject private var scopeCoordinator: FeedScopeCoordinator
    @State private var composing = false
    @State private var hasFeedDraft = false
    @State private var restoredTarget = false
    private let draftTargetKey: String
    @State private var composerDraft: FeedTextDraft
    private let linkDraftKey: String
    private var composerPhotos: ComposerPhotoDraft { authViewModel.draftPhotos }
    @StateObject private var composerFiles = ComposerFileStager()
    /// Link staged in the feed composer as a compact chip (pasted URL).
    @State private var composerLink: URL?
    @State private var activeEntryMenuEntry: Entry?
    @State private var fullScreenEditEntry: Entry?
    @State private var isFullScreenEditVisible = false
    @State private var isSettingsOpen: Bool = false
    /// Live finger translation while dragging the settings panel closed.
    @State private var settingsDragOffset: CGFloat = 0
    /// Whether the settings panel has a detail page pushed. While one is
    /// open, the panel's swipe-to-feed dismissal is suspended — the swipe
    /// belongs to the detail's own back navigation, and the hierarchy
    /// unwinds one level at a time (Submenu → Menu → Feed).
    @State private var isSettingsDetailOpen: Bool = false
    @State private var isSearchActive: Bool = false
    @State private var activityPath: [ActivityRoute] = []
    @State private var multiplayerActivityRefreshRevision = 0
    @State private var multiplayerTarget: Entry?
    @State private var notificationReplyID: UUID?
    @State private var activityTarget: Entry?
    @State private var activityOpenedReminder = false
    @State private var hasUnreadActivity = false
    @State private var activityBellRequest = UUID()
    @State private var sharedPeopleRevision = 0
    @Binding private var sharedLink: SharedEntryLink?
    @Binding private var onboarding: PendingInvitation?
    @State private var partialSheets = PartialSheetPresenter()
    @State private var markdownExport: EntryMarkdownExport?
    @State private var reconciledRevocations: Set<UUID> = []
    /// The suspended Search session. Created when Search opens; destroyed when
    /// the user fully backs out (fully backing out ends Search). Never
    /// persisted — a true cold launch starts fresh.
    @State private var searchWorkspace: SearchWorkspace?
    /// App-lived local mirror of the committed corpus — Search's retrieval
    /// layer, offline-complete.
    @StateObject private var searchCorpusStore: SearchCorpusStore
    /// Local-only resume stack behind Search's resting state.
    @StateObject private var recentActivityStore = RecentActivityStore()
    @State private var activityStore: ActivityCenterStore
    @State private var activityOpenedAt: ContinuousClock.Instant?
    @State private var reactionStore: EntryReactionStore
    @StateObject private var recentSearchesStore = RecentSearchesStore()
    @State private var avatarRegistry = ProfileAvatarRegistry()
    @StateObject private var profileStore: ProfileStore
    @State private var addToCollectionEntry: Entry?
    @State private var isAddToCollectionVisible: Bool = false
    /// True when the Add-to-collection surface should appear in place (quick
    /// action, keyboard may be mid-dismissal behind it) instead of sliding up.
    /// Full-screen New Collection creation, entered directly from + while All
    /// is selected (the only relevant action in that state).
    @State private var isNewCollectionVisible = false
    /// Full-screen New Sub-collection, launched from the contextual sheet.
    @State private var newSubParent: Collection?
    @State private var isNewSubVisible = false
    /// Full-screen Rename, launched from the contextual sheet.
    @State private var renameTarget: Collection?
    @State private var isRenameVisible = false
    /// Collection awaiting the descriptive delete confirmation alert.
    @State private var deleteCandidate: Collection?
    /// Pending entry whose sync permanently failed; drives the Retry/Discard alert.
    @State private var pendingWarningId: UUID?
    @State private var isComposerEditorOpen = false
    @State private var composerSelection = ComposerSelection()
    @State private var composerFocusRequest = false
    @Environment(\.accessibilityReduceMotion) private var reduceEditorMotion

    private func openComposer(focused: Bool) {
        composerSelection.returnsToKeyboard = focused
        withAnimation(Style.Animation.fullScreen(reduceMotion: reduceEditorMotion)) { isComposerEditorOpen = true }
    }

    private func closeComposer() {
        if composerSelection.returnsToKeyboard { composerFocusRequest = true }
        else { dismissEditorKeyboard() }
        withAnimation(Style.Animation.fullScreen(reduceMotion: reduceEditorMotion)) { isComposerEditorOpen = false }
    }
    /// Brief acknowledgement on the new row.
    @State private var settlingEntryId: UUID?
    /// Each warm feed keeps its expansion and scroll position when covered.
    @State private var feedExpansions: [FeedScope: FeedExpansionState] = [:]
    @State private var isFeedOnScreen = false
    /// Lightweight transient messages (e.g. "Failed to delete") — a floating
    /// capsule above the composer, never a modal. Shared through the
    /// environment so pushed screens can surface failures after dismissing.
    @StateObject private var noticeCenter = TransientNoticeCenter()
    /// Durable reminder records + their local delivery. Owned here and
    /// shared through the environment so detail screens read the same truth.
    @StateObject private var reminderStore: ReminderStore
    /// Entry whose reminder sheet is open (two-phase, same as the entry
    /// action sheet: `entry` mounts the overlay, `visible` animates it).
    /// Reminder notification tap: the entry to push, resolved locally when
    /// possible and fetched only as a last resort.
    @State private var reminderDeepLinkEntry: Entry?
    @State private var isReminderDeepLinkActive = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var didActivateScene = false
    @State private var recordedScene = false

    let authViewModel: AuthViewModel

    init(supabase: SupabaseClient, authViewModel: AuthViewModel, multiplayerEnabled: Bool = false,
         onboarding: Binding<PendingInvitation?> = .constant(nil),
         sharedLink: Binding<SharedEntryLink?> = .constant(nil)) {
        self.supabase = supabase
        let reactions = EntryReactionStore(supabase: supabase, viewer: authViewModel.currentUserId)
        _reactionStore = State(initialValue: reactions)
        _activityStore = State(initialValue: ActivityCenterStore(
            repository: multiplayerEnabled ? MultiplayerRepository(supabase: supabase) : nil,
            viewer: authViewModel.currentUserId))
        _onboarding = onboarding
        _sharedLink = sharedLink
        let owner = authViewModel.currentUserId?.uuidString ?? "signed-out"
        let textDraftKey = Self.feedDraftKey + "." + owner
        draftTargetKey = textDraftKey + ".collection"
        linkDraftKey = Self.feedLinkDraftKey + "." + owner
        let defaults = UserDefaults.standard
        // The old application kept a single draft and cleared it on sign-out.
        // Claim it once during the first authenticated upgrade.
        if authViewModel.currentUserId != nil {
            for (old, new) in [(Self.feedDraftKey, textDraftKey), (Self.feedLinkDraftKey, linkDraftKey)] {
                if defaults.object(forKey: new) == nil, let draft = defaults.string(forKey: old) {
                    defaults.set(draft, forKey: new)
                }
                defaults.removeObject(forKey: old)
            }
        }
        _composerDraft = State(initialValue: FeedTextDraft(storageKey: textDraftKey))
        _composerLink = State(initialValue: defaults.string(forKey: linkDraftKey).flatMap(URL.init(string:)))
        let entryWrites = EntryMutationQueue()
        _feedViewModel = StateObject(wrappedValue: FeedViewModel(
            supabase: supabase, entryWrites: entryWrites, multiplayerEnabled: multiplayerEnabled))
        _collectionsViewModel = StateObject(wrappedValue: CollectionsViewModel(supabase: supabase))
        _scopeCoordinator = StateObject(wrappedValue: FeedScopeCoordinator(
            supabase: supabase, entryWrites: entryWrites, multiplayerEnabled: multiplayerEnabled,
            reactions: reactions))
        _searchCorpusStore = StateObject(wrappedValue: SearchCorpusStore(
            supabase: supabase, entryWrites: entryWrites, multiplayerEnabled: multiplayerEnabled))
        _profileStore = StateObject(wrappedValue: ProfileStore(supabase: supabase))
        _reminderStore = StateObject(wrappedValue: ReminderStore(
            repository: ReminderRepository(supabase: supabase),
            directDelivery: ActivityPushDelivery.enabled
        ))
        self.authViewModel = authViewModel
    }

    /// Settings panel open/close: a no-bounce spring matched to the feel of a
    /// native navigation transition.
    private static let settingsTransition: Animation = .spring(response: 0.36, dampingFraction: 1.0)

    private func openSettings() {
        // The keyboard is an independent surface: drop it decisively so it
        // isn't left hovering over the settings panel.
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
        withAnimation(Self.settingsTransition) {
            isSettingsOpen = true
        }
    }

    private func closeSettings() {
        withAnimation(Self.settingsTransition) {
            isSettingsOpen = false
            settingsDragOffset = 0
        }
    }

    /// While a collection filter targets the composer, the placeholder is the
    /// active collection/sub-collection name alone — the context is enough.
    private var composerPlaceholder: String {
        guard let filter = feedViewModel.activeCollectionFilter else { return "Make an entry" }
        return collectionsViewModel.collections.first { $0.id == filter.targetCollectionId }?.name
            ?? (collectionsViewModel.hasCompletedInitialLoad ? "Choose a collection" : "Checking collection…")
    }

    /// Where the feed currently is — decides what the Collections sheet offers.
    private var collectionsSheetContext: CollectionsSheetContext {
        switch feedViewModel.activeCollectionFilter {
        case nil:
            return .all
        case .all(let parentId):
            if let parent = collectionsViewModel.collections.first(where: { $0.id == parentId }) {
                return .parent(parent)
            }
            return .all
        case .single(let id):
            if let sub = collectionsViewModel.collections.first(where: { $0.id == id }),
               let parentId = sub.parentId,
               let parent = collectionsViewModel.collections.first(where: { $0.id == parentId }) {
                return .sub(parent: parent, sub: sub)
            }
            return .all
        }
    }

    /// Name of the collection scope the feed is filtered to; nil while on All.
    /// Drives the contextual empty state.
    private var activeScopeName: String? {
        guard let filter = feedViewModel.activeCollectionFilter else { return nil }
        return collectionsViewModel.collections
            .first { $0.id == filter.targetCollectionId }?
            .name
    }

    /// Collection name for a scope's empty state; nil for All.
    private func scopeDisplayName(for scope: FeedScope) -> String? {
        guard let id = scope.collectionId else { return nil }
        let destinations = collectionsViewModel.collections
        guard let target = destinations.first(where: { $0.id == id }) else { return nil }
        if let parent = destinations.first(where: { $0.id == target.parentId }) {
            return parent.name + "  /  " + target.name
        }
        return target.name
    }

    private func selectCollection(_ collection: Collection) {
        if collection.parentId != nil {
            scopeCoordinator.activate(.sub(collection.id))
            feedViewModel.activeCollectionFilter = .single(id: collection.id)
        } else {
            scopeCoordinator.activate(.parent(collection.id))
            feedViewModel.activeCollectionFilter = .all(parentId: collection.id)
            scopeCoordinator.prefetch(collectionsViewModel.subCollections(for: collection.id).map { .sub($0.id) })
        }
    }

    private func showSubcollectionSelector(parent: Collection, children: [Collection]) {
        partialSheets.present { sheet in
            SubcollectionSelectorView(
                parent: parent,
                children: children,
                selection: feedViewModel.activeCollectionFilter,
                onSelect: { destination in
                    sheet.dismiss()
                    selectCollection(destination)
                },
                onDismiss: { sheet.dismiss() }
            )
        }
    }

    private func showCollectionsSheet(_ context: CollectionsSheetContext) {
        partialSheets.present { sheet in
            CollectionsSheetView(
                context: context,
                onNewSubCollection: {
                    guard let parent = context.parent else { return }
                    sheet.dismiss {
                        newSubParent = parent
                        withAnimation(Style.Animation.fullScreen(reduceMotion: reduceEditorMotion)) { isNewSubVisible = true }
                    }
                },
                onRename: {
                    guard let managed = context.managed else { return }
                    sheet.dismiss {
                        renameTarget = managed
                        withAnimation(Style.Animation.fullScreen(reduceMotion: reduceEditorMotion)) { isRenameVisible = true }
                    }
                },
                onRequestDelete: {
                    guard let managed = context.managed else { return }
                    sheet.dismiss { deleteCandidate = managed }
                },
                onDismiss: { sheet.dismiss() }
            )
        }
    }

    /// Descriptive delete confirmation: says what happens to the entries,
    /// never just "Are you sure?".
    private func deleteMessage(for collection: Collection) -> String {
        if let parentId = collection.parentId,
           let parent = collectionsViewModel.collections.first(where: { $0.id == parentId }) {
            return "Entries in \u{201C}\(collection.name)\u{201D} will move to \u{201C}\(parent.name)\u{201D}."
        }
        let hasSubs = !collectionsViewModel.subCollections(for: collection.id).isEmpty
        return hasSubs
            ? "Its sub-collections will also be deleted. Entries will move to All entries."
            : "Entries will move to All entries."
    }

    /// One submission path for every composer state (inline and full-screen):
    /// the draft stays editable until the outbox write succeeds.
    private func rememberDestination() {
        guard let owner = authViewModel.currentUserId, owner == supabase.auth.currentSession?.user.id else { return }
        let scope = FeedScope(filter: feedViewModel.activeCollectionFilter)
        let value = hasFeedDraft ? scope.collectionId.map { (scope.includeSubs ? "p" : "s") + $0.uuidString } : nil
        UserDefaults.standard.set(value, forKey: draftTargetKey)
    }

    private func sendDraft(_ content: String) -> Bool {
        guard let owner = composerPhotos.owner, owner == supabase.auth.currentSession?.user.id,
              !composerPhotos.blocksSend, !composerFiles.isStaging else { return false }
        // Every scope obeys the live-edge rule: at the edge the entry flows
        // in naturally; away from it the viewport is preserved and the entry
        // becomes an unseen arrival in the active scope.
        let activeStore = scopeCoordinator.store(for: FeedScope(filter: feedViewModel.activeCollectionFilter))
        // Active collection filter targets the composer: the new
        // entry lands in the filtered collection.
        let targetId = feedViewModel.activeCollectionFilter?.targetCollectionId
        if let targetId, !collectionsViewModel.collections.contains(where: { $0.id == targetId }) {
            showTransientNotice("Can’t verify this collection. Choose All or another collection to save.")
            return false
        }
        guard let queuedId = feedViewModel.queueEntry(
            content: content,
            files: composerFiles.readyFiles,
            linkURL: composerLink,
            collectionId: targetId,
            photoDraft: composerPhotos.readyRecord,
            attachmentOrder: composerSelection.attachmentOrder
        ) else {
            showTransientNotice("Couldn’t save this entry. Your draft is here to try again.")
            return false
        }
        UserDefaults.standard.removeObject(forKey: draftTargetKey)
        composerFiles.didEnqueue()
        composerPhotos.didEnqueue()
        composerLink = nil
        // Creating is a strong resume signal, and the committed (pending)
        // entry is searchable immediately — offline included.
        recentActivityStore.record(rootId: queuedId, contextEntryId: queuedId, kind: .created)
        searchCorpusStore.rebuildIndex()
        let activeScope = FeedScope(filter: feedViewModel.activeCollectionFilter)
        let belongsInScope: Bool = switch activeScope {
        case .all: true
        case .sub(let id): id == targetId
        case .parent(let id): id == targetId || collectionsViewModel.collections.contains { $0.id == targetId && $0.parentId == id }
        }
        if belongsInScope && !activeStore.isAtLiveEdge {
            // Preserve the reading position: hold the new entry out of
            // the rendered feed and surface it through the FAB count.
            activeStore.holdOwnEntry(id: queuedId)
        }
        settlingEntryId = queuedId
        return true
    }

    // MARK: - Reminders

    private func openReminderSheet(for entry: Entry, start: ReminderSheetStart = .choices) {
        partialSheets.presentReminder(for: entry, start: start, store: reminderStore)
    }

    /// Rows no warm store holds (roots beyond the loaded pages) live only in
    /// the corpus: patched there, and never offered to a feed as an arrival.
    private func wireColdEntryHooks() {
        feedViewModel.coldEntryResolver = { [weak searchCorpusStore, weak feedViewModel] id in
            guard let searchCorpusStore, let row = searchCorpusStore.entry(id: id) else { return nil }
            if row.parent_id != nil { return row }
            return searchCorpusStore.feedEntry(id: id, collectionInfo: feedViewModel?.collectionInfoResolver)
        }
        feedViewModel.onColdEntryChanged = { [weak searchCorpusStore] fresh in
            searchCorpusStore?.patch(fresh)
        }
    }

    /// Personal entries remain available offline. Reauthorize shared
    /// destinations and independently queue the exact notification receipt.
    private func handleReminderDeepLink(_ entryId: UUID) {
        let occurrence = reminderStore.deepLinkOccurrence
        reminderStore.deepLinkEntryId = nil
        if let local = scopeCoordinator.entry(id: entryId) ?? searchCorpusStore.entry(id: entryId),
           !local.isPending, !local.isTombstone,
           local.share_context_id == nil, local.user_id == authViewModel.currentUserId {
            presentReminderDeepLink(local, occurrence: occurrence)
            return
        }
        Task {
            let fetched: Entry?
            if feedViewModel.multiplayer != nil {
                fetched = try? await feedViewModel.authorizedEntry(id: entryId)
            } else {
                fetched = await feedViewModel.fetchEntry(id: entryId)
            }
            if let fetched, !fetched.isTombstone {
                presentReminderDeepLink(fetched, occurrence: occurrence)
            } else {
                // Deleted, or unreachable while offline: never leave a
                // notification tap pointing at a broken screen.
                showTransientNotice("That entry isn\u{2019}t here anymore")
            }
        }
    }

    private func presentReminderDeepLink(_ entry: Entry, occurrence: ReminderOccurrence?) {
        if let occurrence {
            if let schedule = reminderStore.reminder(for: entry.id), ReminderOccurrence(schedule) == occurrence {
                reminderStore.markOpened(entryId: entry.id)
            } else {
                activityStore.markReminderOpened(occurrence)
                Task {
                    await activityStore.sync()
                    await refreshActivityBell()
                }
            }
        }
        reminderDeepLinkEntry = entry
        isReminderDeepLinkActive = true
    }

    private func openMultiplayerEntry(_ id: UUID) async {
        // Always reauthorize the exact entry before reopening it from activity.
        guard let entry = await feedViewModel.fetchEntry(id: id) else {
            showTransientNotice("That entry is unavailable")
            return
        }
        multiplayerTarget = entry
    }

    private func refreshActivityBell() async {
        let request = UUID()
        activityBellRequest = request
        guard let repository = feedViewModel.multiplayer else { return }
        do {
            if let count = try await ActivityPushDelivery.shared.refreshBadge(), !Task.isCancelled,
               activityBellRequest == request {
                hasUnreadActivity = count > 0
            }
        } catch let error as PostgrestError where error.code == "PGRST202" {
            if let value = try? await repository.hasUnread(), !Task.isCancelled, activityBellRequest == request {
                hasUnreadActivity = value
            }
        } catch {
            // A failed refresh preserves the last confirmed badge and bell.
        }
    }

    private func showInvitation(_ invitation: PendingInvitation) {
        guard let user = authViewModel.currentUserId, let repository = feedViewModel.multiplayer else { return }
        guard invitation.belongs(to: user) else { return }
        var request = invitation
        if let saved = InvitationVault.pending, let proof = request.proof, saved.proof == proof,
           saved.belongs(to: user) {
            request = saved
        }
        request.viewer = user
        request.deferred = false
        if request.proof != nil { InvitationVault.save(request) }
        let id = request.id
        let presented = request
        partialSheets.present(id: id, onDismiss: {
            if var saved = InvitationVault.pending, saved.id == id {
                saved.deferred = true
                InvitationVault.save(saved)
            }
        }) { sheet in
            EntryInvitationView(
                invitation: presented, userID: user, repository: repository,
                isCurrent: { partialSheets.isDisplaying(id) && authViewModel.currentUserId == user },
                authorizeArrival: { await arriveAtInvitation($0, invitationID: id) },
                onDismiss: { sheet.dismiss() }
            )
        }
    }

    private func restoreInvitation() {
        guard let user = authViewModel.currentUserId, onboarding == nil, !partialSheets.isPresented,
              let saved = InvitationVault.pending, !saved.deferred,
              saved.belongs(to: user) else { return }
        showInvitation(saved)
    }

    private func arriveAtInvitation(_ id: UUID, invitationID: UUID) async -> Bool {
        guard partialSheets.isDisplaying(invitationID), let user = authViewModel.currentUserId,
              let entry = await feedViewModel.fetchEntry(id: id), !Task.isCancelled,
              partialSheets.isDisplaying(invitationID), authViewModel.currentUserId == user else { return false }
        let session = LocalStore.writeGeneration
        scopeCoordinator.noteAccessReconciliation(id: entry.root_id ?? entry.id)
        partialSheets.dismiss(invitationID) {
            guard session == LocalStore.writeGeneration, user == authViewModel.currentUserId,
                  !reconciledRevocations.contains(entry.root_id ?? entry.id),
                  !feedViewModel.isEntryDeleted(entry.id) else { return }
            if activityPath.last == .center { pushActivityEntry(entry) }
            else { multiplayerTarget = entry }
            scopeCoordinator.revalidateAllWarm()
            multiplayerActivityRefreshRevision &+= 1
            Task { await refreshActivityBell() }
        }
        return true
    }

    private func openActivityPush(_ tap: ActivityPushDelivery.Tap) async {
        let delivery = ActivityPushDelivery.shared
        delivery.clearTap()
        guard let viewer = authViewModel.currentUserId, let binding = delivery.binding(for: viewer) else { return }
        do {
            guard let target = try await delivery.resolve(tap, viewer: viewer, binding: binding) else {
                // A stale alert has no destination under the new login.
                await activityStore.sync()
                if activityPath.last == .center { multiplayerActivityRefreshRevision &+= 1 }
                await refreshActivityBell()
                return
            }
            guard authViewModel.currentUserId == viewer, delivery.binding(for: viewer) == binding else { return }
            if let fireAt = target.fire_at, let createdAt = target.reminder_created_at {
                reminderStore.handleReminderTap(entryId: target.entry_id, occurrence: ReminderOccurrence(
                    entryId: target.entry_id, userId: viewer, createdAt: createdAt, fireAt: fireAt
                ))
                return
            }
            guard let entry = await authorizedActivityEntry(target.entry_id),
                  authViewModel.currentUserId == viewer, delivery.binding(for: viewer) == binding else { return }
            notificationReplyID = entry.parent_id == nil ? nil : entry.id
            if activityPath.last == .center {
                pushActivityEntry(entry)
            } else {
                multiplayerTarget = entry
            }
            await activityStore.refreshReplyReceipts()
        } catch {
            guard authViewModel.currentUserId == viewer, delivery.binding(for: viewer) == binding else { return }
            showTransientNotice("Couldn’t open the update. Try again.")
        }
    }

    private func openActivityEntry(_ id: UUID, reminderFireAt: Date?) async -> Bool {
        guard activityPath.last == .center,
              let entry = await authorizedActivityEntry(id),
              activityPath.last == .center else { return false }
        if let reminderFireAt, let schedule = reminderStore.reminder(for: id),
           DatabaseTimestamp.microseconds(schedule.fireAt) == DatabaseTimestamp.microseconds(reminderFireAt) {
            reminderStore.markOpened(entryId: id)
        }
        pushActivityEntry(entry, openedReminder: reminderFireAt != nil)
        Task { await activityStore.refreshReplyReceipts() }
        return true
    }

    private func authorizedActivityEntry(_ id: UUID) async -> Entry? {
        do {
            guard let entry = try await feedViewModel.authorizedEntry(id: id), !entry.isTombstone else {
                if !Task.isCancelled { showTransientNotice("That update is no longer available") }
                return nil
            }
            return Task.isCancelled ? nil : entry
        } catch {
            if !Task.isCancelled { showTransientNotice("Couldn’t open the update. Try again.") }
            return nil
        }
    }

    private func discardReplyActivity(_ id: UUID) {
        activityStore.discardReplyActivity(for: id)
        Task { await refreshActivityBell() }
    }

    private func acknowledgeVisibleReply(_ target: ActivityReplyTarget) async {
        let ids = activityStore.unreadVisibleIDs(for: target)
        guard activityStore.enqueue(.read, ids: Array(ids)) else { return }
        // Finish the durable acknowledgement even if the row scrolls away
        // and SwiftUI cancels its exposure task.
        Task {
            await activityStore.sync()
            await refreshActivityBell()
            await activityStore.refreshReplyReceipts()
        }
    }

    private func pushActivityEntry(_ entry: Entry, openedReminder: Bool = false) {
        guard activityPath.last == .center else { return }
        activityTarget = entry
        activityOpenedReminder = openedReminder
        activityPath.append(.entry(entry.id))
    }

    private func showReference(_ link: SharedEntryLink) {
        guard let repository = feedViewModel.multiplayer else { return }
        partialSheets.present { sheet in
            SharedEntryLinkView(
                link: link, repository: repository,
                open: { id in sheet.dismiss { Task { await openMultiplayerEntry(id) } } },
                onDismiss: { sheet.dismiss() }
            )
        }
    }

    @ViewBuilder
    private func multiplayerDetail(_ entry: Entry) -> some View {
        if let root = entry.root_id, entry.parent_id != nil {
            CommentDetailView(comment: entry, rootId: root, feedViewModel: feedViewModel).id(entry.id)
        } else {
            EntryDetailView(entry: entry, feedViewModel: feedViewModel).id(entry.id)
        }
    }

    @ViewBuilder
    private func activityDestination(_ route: ActivityRoute) -> some View {
        switch route {
        case .center:
            if let repository = feedViewModel.multiplayer {
                MultiplayerActivityView(
                    repository: repository,
                    activity: activityStore,
                    refreshRevision: multiplayerActivityRefreshRevision,
                    openedAt: activityOpenedAt,
                    open: openActivityEntry,
                    viewerDisplayName: profileStore.displayName,
                    onRead: {
                        await refreshActivityBell()
                        await activityStore.refreshReplyReceipts()
                    },
                    openInvitation: showInvitation
                )
            }
        case .entry(let id):
            if let entry = activityTarget, entry.id == id {
                multiplayerDetail(entry)
                    .environment(\.focusedActivityReplyID, entry.parent_id == nil ? nil : entry.id)
                    .environment(\.activityOwnsReminderAcknowledgement, activityOpenedReminder)
                    .environment(\.onActivitySourceRevoked) { rootID in
                        Task { await reconcileInvitationAccess(rootID) }
                    }
            }
        }
    }

    private func reconcileInvitationAccess(_ rootID: UUID) async {
        scopeCoordinator.noteAccessReconciliation(id: rootID)
        guard !reconciledRevocations.contains(rootID), let user = authViewModel.currentUserId else { return }
        do {
            guard try await feedViewModel.authorizedEntry(id: rootID) == nil,
                  !Task.isCancelled, authViewModel.currentUserId == user else { return }
            reconciledRevocations.insert(rootID)
            activityStore.evict(root: rootID)
            reactionStore.evict(root: rootID)
            reminderStore.handleAccessLoss(entryId: rootID)
            let removed = searchCorpusStore.invalidateSharedThread(rootID)
            feedViewModel.evictDownloadedAttachments(from: removed)
            scopeCoordinator.removeEverywhere(id: rootID)
            feedViewModel.invalidateSharedThread(rootID)
            if multiplayerTarget?.id == rootID || multiplayerTarget?.root_id == rootID {
                multiplayerTarget = nil
            }
            if let target = activityTarget, target.id == rootID || target.root_id == rootID,
               activityPath.last == .entry(target.id) {
                activityPath.removeLast()
                activityTarget = nil
            }
            multiplayerActivityRefreshRevision &+= 1
            await refreshActivityBell()
        } catch {
            // Transport failure is not an authorization decision.
        }
    }

    private func replayInvitationAccessChanges() async {
        guard let repository = feedViewModel.multiplayer,
              let roots = try? await repository.invitationAccessChanges(), !Task.isCancelled else { return }
        for id in roots { await reconcileInvitationAccess(id) }
    }

    @ViewBuilder private var renameEditor: some View {
        if isRenameVisible, let target = renameTarget {
            NewCollectionFullScreenView(
                collectionsViewModel: collectionsViewModel,
                onDismiss: {
                    FullScreenPresentation.dismiss(id: target.id, isVisible: $isRenameVisible,
                                                   item: $renameTarget, reduceMotion: reduceEditorMotion)
                },
                title: target.parentId == nil ? "Rename collection" : "Rename sub-collection",
                existingSiblingNames: target.parentId == nil ? [] :
                    collectionsViewModel.collections
                        .filter { $0.parentId == target.parentId && $0.id != target.id }
                        .map { $0.name },
                renameTarget: target,
                onSuccess: { _ in
                    // The corpus's collection-name signal is stale the
                    // moment the local rename lands.
                    searchCorpusStore.markStale()
                },
                onPersisted: {
                    // Breadcrumb names in warm scopes refresh only
                    // AFTER the server rename commits — revalidating
                    // earlier would refetch the old names.
                    scopeCoordinator.revalidateAllWarm()
                }
            )
            .transition(FullScreenPresentation.transition(reduceMotion: reduceEditorMotion))
        }
    }

    @State private var composerHeight: CGFloat = 0
    private let collapsePillHitHeight: CGFloat = 44
    private let collapsePillGap = Style.Spacing.x3

    private var currentFeedScope: FeedScope {
        FeedScope(filter: feedViewModel.activeCollectionFilter)
    }

    private func feedEndClearance(in scope: FeedScope, bottomSafeArea: CGFloat) -> CGFloat {
        let hasExpansion = !(feedExpansions[scope]?.expandedIDs.isEmpty ?? true)
        let pillSpace = hasExpansion ? collapsePillHitHeight + collapsePillGap : 0
        return bottomSafeArea + max(Style.Layout.feedBottomReserve, composerHeight) + pillSpace + Style.Spacing.base
    }

    private var collapseEntryPill: some View {
        let scope = currentFeedScope
        let visibleEntry = feedExpansions[scope]?.entryToCollapse
        let showsPill = visibleEntry != nil && isFeedOnScreen && !isSettingsOpen
            && !isComposerEditorOpen && fullScreenEditEntry == nil && !isAddToCollectionVisible
            && !isNewCollectionVisible && !isNewSubVisible && !isRenameVisible
        return Group {
            if showsPill, let visibleEntry {
                Button {
                    feedExpansions[scope]?.remove(visibleEntry)
                } label: {
                    Label("Show less", systemImage: "chevron.up")
                        .font(Style.Typography.meta())
                        .foregroundStyle(Style.Color.primaryText)
                        .padding(.horizontal, Style.Spacing.x3)
                        .padding(.vertical, Style.Spacing.x2)
                        .kebabGlass(in: Capsule())
                        .frame(minHeight: collapsePillHitHeight, alignment: .bottom)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("collapse-expanded-entry")
                .transition(reduceEditorMotion ? .identity : .opacity)
            }
        }
        .animation(reduceEditorMotion ? nil : .easeInOut(duration: 0.18), value: showsPill)
    }

    private func showTransientNotice(_ message: String) {
        noticeCenter.show(message)
    }

    /// Local-first collection delete: the collection leaves the local model
    /// and the feed navigates off the dead scope the instant the user
    /// confirms; the RPC runs behind. A genuine failure restores the rows
    /// and surfaces a transient notice.
    private func performDelete(_ collection: Collection) {
        // Deleted sub → land on the parent's aggregate view;
        // deleted parent → back to All.
        if let parentId = collection.parentId {
            scopeCoordinator.activate(.parent(parentId))
            feedViewModel.activeCollectionFilter = .all(parentId: parentId)
        } else {
            scopeCoordinator.activate(.all)
            feedViewModel.activeCollectionFilter = nil
        }
        let removed = collectionsViewModel.removeLocally(collectionId: collection.id)
        // Memberships re-home when a collection dies.
        searchCorpusStore.markStale()
        Task {
            let ok = await collectionsViewModel.persistDelete(id: collection.id)
            if ok {
                // Entries re-homed server-side: warm scopes re-derive their
                // membership on revalidation; counts reconcile quietly.
                scopeCoordinator.revalidateAllWarm()
                collectionsViewModel.refreshQuietly()
            } else {
                collectionsViewModel.restoreLocally(removed)
                showTransientNotice("Couldn\u{2019}t delete collection")
            }
        }
    }

    var body: some View {
        NavigationStack(path: $activityPath) {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Style.Color.background
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    StickyHeaderView(
                        showsControls: !isSettingsOpen,
                        onSettingsTapped: {
                            openSettings()
                        },
                        onSearchTapped: {
                            if searchWorkspace == nil {
                                searchWorkspace = SearchWorkspace(
                                    corpus: searchCorpusStore,
                                    recentSearches: recentSearchesStore
                                )
                            }
                            searchCorpusStore.isInUse = true
                            isSearchActive = true
                        },
                        onActivityTapped: feedViewModel.multiplayer == nil ? nil : {
                            if activityPath.isEmpty {
                                activityOpenedAt = LatencyDiagnostics.clock.now
                                LatencyDiagnostics.mark(.activityOpenRequested)
                                activityPath.append(.center)
                                Task { await activityStore.refresh() }
                            }
                        },
                        notificationBell: hasUnreadActivity ? .unread : .standard,
                        showsBottomSeparator: false
                    )

                    CollectionNavBarView(
                        parentCollections: collectionsViewModel.parentCollections,
                        subCollections: { collectionsViewModel.subCollections(for: $0) },
                        activeFilter: feedViewModel.activeCollectionFilter,
                        parentIdForCollection: { id in
                            collectionsViewModel.collections.first { $0.id == id }?.parentId
                        },
                        onSelectAll: {
                            scopeCoordinator.activate(.all)
                            feedViewModel.activeCollectionFilter = nil
                        },
                        onSelectParent: selectCollection,
                        onShowSubcollections: showSubcollectionSelector,
                        onPlusTapped: {
                            // Drop the keyboard first so the sheet (or the
                            // full-screen flow) never presents underneath it.
                            // Synchronous resign, same pattern as the entry
                            // ellipsis — no delay needed.
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder),
                                to: nil, from: nil, for: nil
                            )
                            // From All the only relevant action is creating a
                            // collection — go straight to the full-screen flow.
                            if case .all = collectionsSheetContext {
                                withAnimation(Style.Animation.fullScreen(reduceMotion: reduceEditorMotion)) {
                                    isNewCollectionVisible = true
                                }
                            } else {
                                showCollectionsSheet(collectionsSheetContext)
                            }
                        }
                    )

                    // Feed — one warm ScopeFeedView per visited scope, kept
                    // alive in a ZStack so each scope preserves its own scroll
                    // position, pages, and FAB state. Switching scopes just
                    // toggles which surface is visible.
                    ZStack {
                        let activeScope = FeedScope(filter: feedViewModel.activeCollectionFilter)
                        // A feed row's height IS a text measurement, so it may
                        // only ever be measured against real geometry. On its
                        // first pass this GeometryReader reports width 0 and
                        // the feed falls back to an ideal width (~170pt): every
                        // body wraps wrong, every row comes out ~100pt too
                        // tall, and the whole feed re-lays a frame later — the
                        // newest entry visibly settling into place. Skipping
                        // that one pass costs nothing (it is never presented)
                        // and makes the first rendered geometry the final one.
                        if geometry.size.width > 0 {
                        ForEach(scopeCoordinator.visitedScopes) { scope in
                            ScopeFeedView(
                                store: scopeCoordinator.store(for: scope),
                                scopeName: scopeDisplayName(for: scope),
                                suppressEmpty: composing || isComposerEditorOpen || partialSheets.isPresented ||
                                    onboarding != nil || sharedLink != nil || isSettingsOpen || isSearchActive || !activityPath.isEmpty ||
                                    multiplayerTarget != nil || isReminderDeepLinkActive,
                                feedViewModel: feedViewModel,
                                containerHeight: geometry.size.height,
                                bottomClearance: feedEndClearance(in: scope, bottomSafeArea: geometry.safeAreaInsets.bottom),
                                visibilityBottomInset: geometry.safeAreaInsets.bottom + composerHeight,
                                tracksExpandedVisibility: scope == activeScope && isFeedOnScreen,
                                settlingEntryId: settlingEntryId,
                                expandedEntries: feedExpansions[scope]?.expandedIDs ?? [],
                                onExpand: { feedExpansions[scope, default: FeedExpansionState()].expand($0) },
                                onExpandedVisibility: { id, visibility in
                                    guard let current = feedExpansions[scope] else { return }
                                    var updated = current
                                    updated.updateVisibility(of: id, to: visibility)
                                    if updated != current { feedExpansions[scope] = updated }
                                },
                                onMoreTapped: { entry in
                                    activeEntryMenuEntry = entry
                                },
                                onResurfaceTapped: { entry in
                                    recentActivityStore.record(
                                        rootId: entry.id,
                                        contextEntryId: entry.id,
                                        kind: .resurfaced
                                    )
                                    let write = feedViewModel.resurfaceEntry(entry: entry)
                                    Task {
                                        // Optimistic: the count is already
                                        // patched everywhere before the RPC
                                        // resolves; only reconcile ordering
                                        // once the server confirms.
                                        if await write.value, feedViewModel.resurfaces == nil {
                                            // The move-to-live-edge lands as an
                                            // arrival in every warm scope it
                                            // belongs to (unseen while away).
                                            scopeCoordinator.revalidateScopes(containing: entry)
                                        }
                                    }
                                },
                                onPendingWarningTapped: { entry in
                                    pendingWarningId = entry.id
                                },
                                onReminderTapped: { entry in
                                    openReminderSheet(for: entry, start: .editCurrent)
                                },
                                collectionDestination: { id in
                                    guard let collection = collectionsViewModel.collections.first(where: { $0.id == id })
                                    else { return nil }
                                    return { selectCollection(collection) }
                                },
                                reminderStore: reminderStore
                            )
                            .opacity(scope == activeScope ? 1 : 0)
                            .allowsHitTesting(scope == activeScope)
                            .accessibilityHidden(scope != activeScope || isSettingsOpen)
                        }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .background(Style.Color.background)
                    .foregroundColor(Style.Color.primaryText)
                    .task(id: authViewModel.currentUserId) {
                        composerFiles.configure(owner: authViewModel.currentUserId)
                        composerSelection.configureAttachments(owner: authViewModel.currentUserId)
                    }
                    .task {
                        reactionStore.onError = { [weak noticeCenter] in noticeCenter?.show($0) }
                        feedViewModel.threadReactions = reactionStore
                        composerPhotos.onNotice = { [weak noticeCenter] in noticeCenter?.show($0) }
                        composerFiles.onNotice = { [weak noticeCenter] in noticeCenter?.show($0) }
                        // Search infrastructure: per-user stores plus the
                        // corpus mirror's data sources.
                        if let userId = authViewModel.currentUserId {
                            reminderStore.configure(userId: userId)
                            searchCorpusStore.configure(userId: userId)
                            recentActivityStore.configure(userId: userId)
                            recentSearchesStore.configure(userId: userId)
                            profileStore.configure(
                                userId: userId,
                                email: authViewModel.currentUserEmail
                            )
                        }
                        // Notification copy for records that arrive without a
                        // local body cache (synced from another device).
                        reminderStore.entryProvider = { [weak scopeCoordinator, weak searchCorpusStore] id in
                            scopeCoordinator?.entry(id: id) ?? searchCorpusStore?.entry(id: id)
                        }
                        searchCorpusStore.pendingProvider = { [weak feedViewModel] in
                            feedViewModel?.pendingDisplayEntries ?? []
                        }
                        searchCorpusStore.collectionNamesProvider = { [weak collectionsViewModel] in
                            guard let vm = collectionsViewModel else { return [:] }
                            return Dictionary(
                                vm.collections.map { ($0.id, $0.name) },
                                uniquingKeysWith: { first, _ in first }
                            )
                        }
                        searchCorpusStore.collectionParentsProvider = { [weak collectionsViewModel] in
                            guard let model = collectionsViewModel else { return [:] }
                            return Dictionary(uniqueKeysWithValues: model.collections.compactMap { collection in
                                collection.parentId.map { (collection.id, $0) }
                            })
                        }
                        searchCorpusStore.viewerNameProvider = { [weak profileStore] in profileStore?.displayName }
                        feedViewModel.onConnectivityChanged = { [weak searchCorpusStore] connected in
                            guard let corpus = searchCorpusStore else { return }
                            corpus.connectivityChanged(isOnline: connected)
                            if connected, corpus.isInUse {
                                Task { await corpus.refreshIfNeeded() }
                            }
                        }
                        // Pending and freshly promoted entries render their
                        // collection breadcrumb (and match aggregate filters)
                        // from the local collections model.
                        feedViewModel.collectionInfoResolver = { [weak collectionsViewModel] id in
                            guard let vm = collectionsViewModel,
                                  let collection = vm.collections.first(where: { $0.id == id })
                            else { return nil }
                            let parent = collection.parentId.flatMap { pid in
                                vm.collections.first { $0.id == pid }
                            }
                            return CollectionDisplayInfo(
                                name: collection.name,
                                parentId: collection.parentId,
                                parentName: parent?.name
                            )
                        }
                        // Cross-scope hooks: promoted outbox rows and in-place
                        // patches reconcile into every warm scope by ID — and
                        // mirror into the search corpus, so Search reflects
                        // current truth essentially immediately. The warm
                        // stores ARE the local truth; optimistic mutations
                        // resolve their base state from them.
                        feedViewModel.entryResolver = { [weak scopeCoordinator] id in
                            scopeCoordinator?.entry(id: id)
                        }
                        // Purely local thread lookup, called from detail
                        // screens' init so thread geometry is correct in the
                        // first frame: warm scopes for the root, the on-device
                        // corpus mirror for its comments. No I/O.
                        feedViewModel.localThreadResolver = { [weak scopeCoordinator, weak searchCorpusStore] rootId in
                            FeedViewModel.LocalThread(
                                root: scopeCoordinator?.entry(id: rootId)
                                    ?? searchCorpusStore?.entry(id: rootId),
                                comments: searchCorpusStore?.threadComments(rootId: rootId) ?? []
                            )
                        }
                        feedViewModel.onEntryPromoted = { [weak scopeCoordinator, weak searchCorpusStore] promoted in
                            scopeCoordinator?.fanOutPromoted(promoted)
                            searchCorpusStore?.updateMembership(entryId: promoted.id, collectionId: promoted.collection_id)
                            searchCorpusStore?.upsert(promoted)
                        }
                        feedViewModel.sharedChecklist?.showNotice = { [weak noticeCenter] in noticeCenter?.show($0) }
                        feedViewModel.resurfaces?.showNotice = { [weak noticeCenter] in noticeCenter?.show($0) }
                        feedViewModel.resurfaces?.onCommit = { [weak scopeCoordinator] id in
                            guard let scopeCoordinator else { return }
                            if let entry = scopeCoordinator.entry(id: id) {
                                scopeCoordinator.revalidateScopes(containing: entry)
                            } else {
                                scopeCoordinator.revalidateAllWarm()
                            }
                        }
                        feedViewModel.onEntryChanged = { [weak scopeCoordinator, weak searchCorpusStore] fresh in
                            scopeCoordinator?.reconcile(fresh)
                            searchCorpusStore?.upsert(fresh)
                        }
                        scopeCoordinator.membershipIsPending = { [weak feedViewModel] id in
                            feedViewModel?.pendingMembershipWrites[id] != nil
                        }
                        feedViewModel.onMembershipChanged = { [weak searchCorpusStore] id, collectionId in
                            searchCorpusStore?.updateMembership(entryId: id, collectionId: collectionId)
                        }
                        wireColdEntryHooks()
                        feedViewModel.onReplyConfirmed = { [weak recentActivityStore, weak searchCorpusStore, weak scopeCoordinator] reply, alreadyStored in
                            guard let rootId = reply.root_id, let parentId = reply.parent_id else { return }
                            recentActivityStore?.record(rootId: rootId, contextEntryId: parentId, kind: .commented)
                            searchCorpusStore?.upsert(reply)
                            searchCorpusStore?.markStale()
                            if reply.share_context_id != nil {
                                scopeCoordinator?.store(for: .all).confirmSharedReply(reply)
                            }
                            if alreadyStored { scopeCoordinator?.revalidateAllWarm() }
                        }
                        feedViewModel.onAttachmentEditSuccess = { [weak recentActivityStore] row in
                            recentActivityStore?.record(rootId: row.root_id ?? row.id, contextEntryId: row.id, kind: .edited)
                        }
                        feedViewModel.onAttachmentEditFailure = { [weak noticeCenter] in noticeCenter?.show($0) }
                        feedViewModel.onCommentContentChanged = { [weak searchCorpusStore] in
                            // Comments aren't in warm stores; the corpus
                            // refetches on Search's next look.
                            searchCorpusStore?.markStale()
                        }
                        // The corpus is a cached READ surface: it drops the
                        // row (and, through its own cascade walk, every
                        // descendant) the instant the delete is issued, so
                        // Search can never offer a tappable copy of something
                        // already gone from the feed and the thread.
                        feedViewModel.onEntryDeleteRequested = { [weak searchCorpusStore, weak feedViewModel] id in
                            feedViewModel?.discardThreadSnapshot(id)
                            searchCorpusStore?.removeEntry(id: id)
                        }
                        // Deletes confirmed from any screen (detail included)
                        // drop and tombstone the row in every warm scope.
                        // For the feed's own optimistic path this is a no-op
                        // second removal.
                        feedViewModel.onEntryDeleted = { [weak scopeCoordinator, weak reminderStore, weak searchCorpusStore,
                                                          weak activityStore, weak reactionStore,
                                                          weak recentActivityStore, expansions = $feedExpansions] id in
                            searchCorpusStore?.finishDeletion(id: id)
                            activityStore?.evict(root: id)
                            reactionStore?.evict(root: id)
                            recentActivityStore?.remove(rootID: id)
                            scopeCoordinator?.noteDeletedEverywhere(id: id)
                            // No orphan delivery, no dead deep link: the
                            // reminder dies with the entry. Deliberately on
                            // the confirmed path — a reminder for an entry
                            // that survived a failed delete is still correct.
                            reminderStore?.handleEntryDeleted(id: id)
                            for scope in Array(expansions.wrappedValue.keys) {
                                expansions.wrappedValue[scope]?.remove(id)
                            }
                        }
                        // The server refused: the corpus dropped rows that
                        // still exist. Refetch authoritative truth rather than
                        // leaving Search quietly short a thought.
                        feedViewModel.onEntryDeleteFailed = { [weak searchCorpusStore] id in
                            searchCorpusStore?.finishDeletion(id: id)
                            Task { await searchCorpusStore?.refreshIfNeeded() }
                        }
                        if let userId = authViewModel.currentUserId {
                            feedViewModel.configure(userId: userId)
                        }
                        // Restore only a persisted draft destination. Missing destinations
                        // stay explicit until the author chooses where to save.
                        if !restoredTarget, feedViewModel.activeCollectionFilter == nil,
                           let saved = UserDefaults.standard.string(forKey: draftTargetKey),
                           let id = UUID(uuidString: String(saved.dropFirst())) {
                            feedViewModel.activeCollectionFilter = saved.first == "p" ? .all(parentId: id) : .single(id: id)
                        }
                        restoredTarget = true
                        scopeCoordinator.activate(FeedScope(filter: feedViewModel.activeCollectionFilter))
                        await collectionsViewModel.loadCollections()
                        // All is stable: warm the newest page of visible parents.
                        scopeCoordinator.prefetch(
                            collectionsViewModel.parentCollections.map { .parent($0.id) }
                        )
                    }
                }
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(!isSettingsOpen && !isComposerEditorOpen)
                .accessibilityElement(children: (isSettingsOpen || isComposerEditorOpen) ? .ignore : .contain)
                .accessibilityHidden(isSettingsOpen || isComposerEditorOpen)
                // Extend the feed viewport under the composer to the display
                // edge. Keyboard avoidance belongs to the composer alone.
                .ignoresSafeArea(.all, edges: .bottom)
                // Left-edge swipe opens settings (same push as the gear tap),
                // via a window-level UIScreenEdgePanGestureRecognizer so feed
                // scrolling stays fully native — see EdgeSwipeRecognizer.
                .background(
                    EdgeSwipeRecognizer(
                        canBegin: {
                            !isSettingsOpen
                                && !partialSheets.isPresented
                                && !isNewCollectionVisible
                                && !isNewSubVisible
                                && !isRenameVisible
                                && deleteCandidate == nil
                                && !isFullScreenEditVisible
                                && !isComposerEditorOpen
                                && !isAddToCollectionVisible
                                // On pushed screens the left edge means "back".
                                && (PopGestureDelegate.shared.navigationController?.viewControllers.count ?? 1) <= 1
                        },
                        onSwipe: {
                            openSettings()
                        }
                    )
                )
                // The composer and its optional overlay float over the feed.
                FeedDraftEditor(draft: composerDraft) { text in
                    ComposerView(
                        text: text,
                        maxHeight: geometry.size.height * Style.Layout.composerMaxHeightFraction,
                        placeholder: composerPlaceholder,
                        stagesPastedLinks: true,
                        showsControls: !isSettingsOpen,
                        confinesMaterialToCapsule: true,
                        photoDraft: composerPhotos,
                        attachedLink: $composerLink,
                        requestFocus: $composerFocusRequest,
                        onSent: { sendDraft($0) },
                        draftActivity: { focused, work in
                            composing = focused || work
                            hasFeedDraft = work
                            if restoredTarget { rememberDestination() }
                        },
                        fileStager: composerFiles,
                        selection: composerSelection,
                        onOpenRichText: { openComposer(focused: $0) }
                    )
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    var transaction = Transaction()
                    transaction.scrollContentOffsetAdjustmentBehavior = .disabled
                    withTransaction(transaction) { composerHeight = height }
                }
                .overlay(alignment: .top) {
                    collapseEntryPill
                        .alignmentGuide(.top) { $0[.bottom] + collapsePillGap }
                }
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(!isSettingsOpen)
                .hiddenBehindFullScreen(fullScreenEditEntry != nil || isComposerEditorOpen, accessibilityCovered: isSettingsOpen)

                // Settings layer: lives conceptually on the left side of the
                // app. An always-mounted panel (stable node identity) that
                // slides over the frozen feed — the feed's scroll state is
                // never touched. Finger-tracked leftward drag dismisses it
                // interactively; commit uses threshold or projected velocity.
                SettingsView(
                    onClose: { closeSettings() },
                    isOpen: isSettingsOpen,
                    isDetailPresented: $isSettingsDetailOpen,
                    authViewModel: authViewModel,
                    profileStore: profileStore
                )
                // Cancel a pressed menu row once the drawer starts following the finger.
                .disabled(!isSettingsOpen || settingsDragOffset < 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Flatten before shadowing so the shadow traces the panel's
                // silhouette (its trailing edge during the slide), not every
                // subview inside it.
                .compositingGroup()
                .shadow(color: .black.opacity(isSettingsOpen ? 0.18 : 0), radius: 24, x: 8, y: 0)
                .offset(x: (isSettingsOpen ? 0 : -geometry.size.width) + settingsDragOffset)
                .accessibilityHidden(!isSettingsOpen)
                .accessibilityAddTraits(isSettingsOpen ? .isModal : [])
                .allowsHitTesting(isSettingsOpen)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 15)
                        .onChanged { value in
                            // Swipe-to-feed belongs to the Menu root alone:
                            // with a detail pushed, a horizontal swipe is the
                            // detail's back gesture and must never reach the
                            // panel (state-gated, not hit-tested, so slow and
                            // fast swipes arbitrate identically).
                            guard isSettingsOpen, !isSettingsDetailOpen else { return }
                            let drag = value.translation
                            guard settingsDragOffset < 0 || -drag.width > abs(drag.height) else { return }
                            settingsDragOffset = min(0, drag.width)
                        }
                        .onEnded { value in
                            guard isSettingsOpen, !isSettingsDetailOpen else { return }
                            let projected = value.predictedEndTranslation.width
                            let drag = value.translation
                            if -drag.width > abs(drag.height), drag.width < -80 || projected < -200 {
                                closeSettings()
                            } else {
                                withAnimation(Self.settingsTransition) {
                                    settingsDragOffset = 0
                                }
                            }
                        }
                )
            }
            .task(id: settlingEntryId) {
                guard let id = settlingEntryId else { return }
                do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
                if settlingEntryId == id { settlingEntryId = nil }
            }
            .composerOptionsHost()
            .overlay {
                if isComposerEditorOpen {
                    FeedDraftEditor(draft: composerDraft) { text in
                        FullScreenEntryEditor(text: text, photos: composerPhotos, files: composerFiles,
                            retained: .constant([]), stagedLink: $composerLink, selection: composerSelection,
                            title: "New entry", actionLabel: "Send entry",
                            onClose: closeComposer, onSubmit: { sendDraft($0) }) { EmptyView() }
                    }
                    .transition(FullScreenPresentation.transition(reduceMotion: reduceEditorMotion))
                }
            }
            .entryActionsHost(
                menuEntry: $activeEntryMenuEntry,
                editEntry: $fullScreenEditEntry,
                isEditVisible: $isFullScreenEditVisible,
                addToCollectionEntry: $addToCollectionEntry,
                isAddToCollectionVisible: $isAddToCollectionVisible,
                feedViewModel: feedViewModel,
                openReminderSheet: { openReminderSheet(for: $0) }
            )
            // Collections sheet behind the nav bar's pinned +: creation is
            // relative to the current parent scope, management applies to the
            // deepest selected location.
            // Full-screen New Collection creation, entered directly from +
            // while All is selected — same presentation as full-screen entry
            // editing, a deliberate creation surface rather than a sheet.
            .overlay {
                if isNewCollectionVisible {
                    NewCollectionFullScreenView(
                        collectionsViewModel: collectionsViewModel,
                        onDismiss: {
                            withAnimation(Style.Animation.fullScreen(reduceMotion: reduceEditorMotion)) {
                                isNewCollectionVisible = false
                            }
                        },
                        onSuccess: { created in
                            // A new collection is a real place: navigate
                            // straight into its (empty) view.
                            scopeCoordinator.activate(.parent(created.id))
                            feedViewModel.activeCollectionFilter = .all(parentId: created.id)
                        }
                    )
                    .transition(FullScreenPresentation.transition(reduceMotion: reduceEditorMotion))
                }
            }
            // Full-screen New Sub-collection launched from the contextual sheet.
            .overlay {
                if isNewSubVisible, let parent = newSubParent {
                    NewCollectionFullScreenView(
                        collectionsViewModel: collectionsViewModel,
                        onDismiss: {
                            FullScreenPresentation.dismiss(id: parent.id, isVisible: $isNewSubVisible,
                                                           item: $newSubParent, reduceMotion: reduceEditorMotion)
                        },
                        title: "New sub-collection",
                        parentId: parent.id,
                        existingSiblingNames: collectionsViewModel.subCollections(for: parent.id).map { $0.name },
                        onSuccess: { created in
                            scopeCoordinator.activate(.sub(created.id))
                            feedViewModel.activeCollectionFilter = .single(id: created.id)
                        }
                    )
                    .transition(FullScreenPresentation.transition(reduceMotion: reduceEditorMotion))
                }
            }
            // Full-screen Rename launched from the contextual sheet, with the
            // existing name prefilled.
            .overlay {
                renameEditor
            }
            // A reminder that came due while the user was elsewhere in Kebab:
            // its own quiet banner, never the system one over the app.
            .overlay(alignment: .top) {
                if let delivery = reminderStore.foregroundDelivery {
                    ReminderInAppBannerView(
                        title: delivery.title,
                        body_: delivery.body,
                        onTap: {
                            reminderStore.foregroundDelivery = nil
                            reminderStore.handleReminderTap(entryId: delivery.entryId, occurrence: delivery.occurrence)
                        },
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.2)) {
                                reminderStore.foregroundDelivery = nil
                            }
                        }
                    )
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.25), value: reminderStore.foregroundDelivery)
            .task(id: scenePhase == .active ? reminderStore.foregroundSchedule : []) {
                guard scenePhase == .active else { return }
                await reminderStore.deliverWhileForegrounded(reminderStore.foregroundSchedule)
            }
            // Notification tap lands in the entry's normal detail screen —
            // no special reminder screen exists.
            .onReceive(ActivityPushDelivery.shared.$tappedActivity.removeDuplicates()) { tap in
                if let tap { Task { await openActivityPush(tap) } }
            }
            .onChange(of: reminderStore.deepLinkEntryId, initial: true) { _, id in
                if let id { handleReminderDeepLink(id) }
            }
            .onAppear {
                isFeedOnScreen = true
                if !recordedScene {
                    recordedScene = true
                    LatencyDiagnostics.mark(.sceneInitialized, since: LatencyDiagnostics.launchStart)
                }
            }
            .onDisappear { isFeedOnScreen = false }
            .navigationDestination(isPresented: $isReminderDeepLinkActive) {
                if let entry = reminderDeepLinkEntry {
                    EntryDetailView(entry: entry, feedViewModel: feedViewModel)
                        .environment(\.activityOwnsReminderAcknowledgement, true)
                }
            }
            .navigationDestination(isPresented: $isSearchActive) {
                if let workspace = searchWorkspace {
                    SearchView(workspace: workspace, feedViewModel: feedViewModel) { id in
                        guard let collection = collectionsViewModel.collections.first(where: { $0.id == id }) else { return }
                        selectCollection(collection)
                        isSearchActive = false
                    }
                }
            }
            .navigationDestination(for: ActivityRoute.self, destination: activityDestination)
            .onChange(of: activityPath.isEmpty) { _, closed in
                if closed { activityTarget = nil }
            }
            .navigationDestination(isPresented: Binding(
                get: { multiplayerTarget != nil }, set: {
                    if !$0 { multiplayerTarget = nil; notificationReplyID = nil }
                }
            )) {
                if let entry = multiplayerTarget {
                    multiplayerDetail(entry)
                        .environment(\.focusedActivityReplyID, notificationReplyID == entry.id ? entry.id : nil)
                }
            }
            .task(id: scenePhase) {
                guard feedViewModel.multiplayer != nil, scenePhase == .active else { return }
                reactionStore.refreshVisible()
                await reminderStore.refresh()
                await replayInvitationAccessChanges()
                await activityStore.sync()
                await activityStore.refreshReplyReceipts()
                await refreshActivityBell()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                    reactionStore.reconcile()
                    await reminderStore.retryPendingActivityWrites()
                    await activityStore.sync()
                    await activityStore.refreshReplyReceipts()
                    await refreshActivityBell()
                    if activityPath.last == .center { multiplayerActivityRefreshRevision &+= 1 }
                    await replayInvitationAccessChanges()
                    await scopeCoordinator.store(for: .all).revalidateNewest(followingChange: false)
                }
            }
            .onChange(of: reminderStore.acknowledgementRevision) { _, _ in
                Task { await refreshActivityBell() }
                if activityPath.contains(.center) { multiplayerActivityRefreshRevision &+= 1 }
            }
            // Child destinations and sheets suspend Search. Popping Search
            // itself discards the query, filters and viewport for this push.
            .onChange(of: isSearchActive) { _, active in
                if !active {
                    searchCorpusStore.isInUse = false
                    searchWorkspace = nil
                }
            }
            .onChange(of: feedViewModel.activeCollectionFilter?.targetCollectionId) { _, _ in
                if restoredTarget { rememberDestination() }
            }
            .onChange(of: collectionsViewModel.collections) { _, _ in searchCorpusStore.rebuildIndex() }
            // Comment quick action: straight into the new entry's thread with
            // the comment composer focused — jot → think with zero extra taps.
            .onChange(of: composerLink) { _, newValue in
                UserDefaults.standard.set(newValue?.absoluteString, forKey: linkDraftKey)
            }
            // Returning to the foreground is a natural moment to drain the outbox.
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .background {
                    activityStore.clearPreviewAuthorization()
                    searchCorpusStore.sceneChanged(isBackgrounded: true)
                }
                guard phase == .active else { return }
                searchCorpusStore.sceneChanged(isBackgrounded: false)
                if isSearchActive { Task { await searchCorpusStore.refreshIfNeeded() } }
                guard didActivateScene else {
                    // Initial stores already started their own hydration.
                    didActivateScene = true
                    return
                }
                feedViewModel.kickFlush()
                Task { await reminderStore.refresh() }
                Task { await profileStore.refresh() }
                scopeCoordinator.revalidateAllWarm()
            }
            .onChange(of: profileStore.entryProfile) { old, new in
                if old != nil, new != nil { scopeCoordinator.revalidateAllWarm() }
            }
            .task(id: profileStore.displayName) {
                await reminderStore.refreshNotificationCopy(displayName: profileStore.displayName)
            }
            .entryPendingWarningAlert(id: $pendingWarningId, feedViewModel: feedViewModel)
            // Destructive confirmation describes what happens to the entries —
            // structure is disposable, entries never are.
            .alert(
                "Delete \u{201C}\(deleteCandidate?.name ?? "")\u{201D}?",
                isPresented: Binding(
                    get: { deleteCandidate != nil },
                    set: { if !$0 { deleteCandidate = nil } }
                )
            ) {
                Button("Delete", role: .destructive) {
                    if let candidate = deleteCandidate {
                        performDelete(candidate)
                    }
                    deleteCandidate = nil
                }
                Button("Cancel", role: .cancel) {
                    deleteCandidate = nil
                }
            } message: {
                if let candidate = deleteCandidate {
                    Text(deleteMessage(for: candidate))
                }
            }
        }
        }
        // Keep the subscription alive while the navigation stack pushes
        // entries, focused comments, and Activity over the feed.
        .task(id: scenePhase == .active ? authViewModel.currentUserId : nil) {
            guard scenePhase == .active,
                  MultiplayerFeatureFlag.usesRealtimeInvalidation,
                  feedViewModel.multiplayer != nil,
                  let userID = authViewModel.currentUserId else { return }
            await MultiplayerRealtimeInvalidator(supabase: supabase).run(userID: userID, onConnectionChange: {
                reactionStore.updateConnection($0)
            }) { signal in
                guard authViewModel.currentUserId == userID else { return }
                if case let .reaction(id) = signal {
                    reactionStore.receiveSignal(for: id)
                    multiplayerActivityRefreshRevision &+= 1
                    Task { await refreshActivityBell() }
                    return
                }
                if case let .checklist(id) = signal {
                    Task { await feedViewModel.sharedChecklist?.receiveSignal(for: id) }
                    return
                }
                if case let .accessChanged(rootID) = signal {
                    sharedPeopleRevision &+= 1
                    scopeCoordinator.noteAccessReconciliation(id: rootID)
                    reconciledRevocations.remove(rootID)
                    _ = searchCorpusStore.invalidateSharedThread(rootID)
                    Task {
                        await reconcileInvitationAccess(rootID)
                        if !reconciledRevocations.contains(rootID) { reactionStore.allowAgain(root: rootID) }
                        if isSearchActive { await searchCorpusStore.refreshIfNeeded() }
                    }
                    return
                }
                if case .roster = signal {
                    sharedPeopleRevision &+= 1
                    if isSearchActive { searchCorpusStore.invalidateRosters() }
                    return
                }
                if case .reminderReceipt = signal {
                    multiplayerActivityRefreshRevision &+= 1
                    Task { await refreshActivityBell() }
                    return
                }
                if case .replyReceipt = signal {
                    multiplayerActivityRefreshRevision &+= 1
                    Task {
                        async let receipts: Void = activityStore.refreshReplyReceipts()
                        async let bell: Void = refreshActivityBell()
                        _ = await (receipts, bell)
                    }
                    return
                }
                guard case let .general(subjectID) = signal else { return }
                if subjectID == nil { sharedPeopleRevision &+= 1 }
                searchCorpusStore.markStale()
                multiplayerActivityRefreshRevision &+= 1
                Task {
                    async let bell: Void = refreshActivityBell()
                    async let receipts: Void = activityStore.refreshReplyReceipts()
                    if let subjectID {
                        await feedViewModel.refreshSharedEntry(subjectID, inPlace: true, fromRealtime: true)
                    }
                    _ = await (bell, receipts)
                    if isSearchActive { await searchCorpusStore.refreshIfNeeded() }
                }
                scopeCoordinator.revalidateAllWarm()
            }
        }
        .environment(\.showEntryShare) { entry in
            guard !partialSheets.isPresented else { return }
            guard let owner = authViewModel.currentUserId, owner == entry.user_id, entry.parent_id == nil else { return }
            let id = UUID()
            let session = LocalStore.writeGeneration
            partialSheets.present(id: id) { sheet in
                MultiplayerShareView(entry: entry, feedViewModel: feedViewModel,
                    profile: profileStore, isCurrent: {
                        session == LocalStore.writeGeneration && partialSheets.isDisplaying(id) &&
                        authViewModel.currentUserId == owner && !reconciledRevocations.contains(entry.id) &&
                        !feedViewModel.isEntryDeleted(entry.id)
                    }, onDismiss: { sheet.dismiss() }) { export in
                    sheet.dismiss {
                        guard authViewModel.currentUserId == export.viewerID,
                              !reconciledRevocations.contains(export.entryID),
                              !feedViewModel.isEntryDeleted(export.entryID) else { return }
                        markdownExport = export
                    }
                }
            }
        }
        .partialSheetHost(partialSheets, notices: noticeCenter)
        .sheet(item: $markdownExport) { EntryMarkdownShareSheet(export: $0) }
        .onChange(of: authViewModel.currentUserId) { _, _ in markdownExport = nil }
        .onReceive(feedViewModel.sharedAccessRevoked) { rootID in
            if markdownExport?.entryID == rootID { markdownExport = nil }
        }
        .onChange(of: onboarding, initial: true) { _, invitation in
            if let invitation { showInvitation(invitation); onboarding = nil }
        }
        .task(id: authViewModel.currentUserId) { restoreInvitation() }
        .task(id: scenePhase == .active && !partialSheets.isPresented ? sharedLink : nil) {
            guard scenePhase == .active, let sharedLink, !partialSheets.isPresented else { return }
            showReference(sharedLink)
            self.sharedLink = nil
        }
        .environment(\.ownEntryProfile, profileStore.entryProfile)
        .environment(\.profileAvatars, avatarRegistry)
        .task(id: scenePhase == .active ? reminderStore.nextFeedOccurrence : nil) {
            guard scenePhase == .active, let occurrence = reminderStore.nextFeedOccurrence else { return }
            await reminderStore.waitForFeedOccurrence(occurrence)
        }
        .onChange(of: reminderStore.feedOccurrences, initial: true) { _, dates in
            let all = scopeCoordinator.store(for: .all)
            if all.applyReminderOccurrences(dates), scenePhase == .active {
                Task { await all.revalidateNewest(followingChange: true) }
            }
        }
        .onChange(of: reminderStore.clockTick) { _, _ in
            guard scenePhase == .active else { return }
            if activityPath.last == .center { multiplayerActivityRefreshRevision &+= 1 }
            Task { await refreshActivityBell() }
        }
        .onChange(of: feedViewModel.pendingReplies, initial: true) { _, pending in
            scopeCoordinator.store(for: .all).updatePendingSharedReplies(pending)
        }
        .environment(\.entryReactions, reactionStore)
        .environment(\.activityCenterStore, activityStore)
        .environment(\.acknowledgeVisibleReply, acknowledgeVisibleReply)
        .environment(\.discardReplyActivity, discardReplyActivity)
        .onReceive(feedViewModel.sharedEntryChanged) { entry in
            if entry.isTombstone {
                discardReplyActivity(entry.id)
                if entry.parent_id == nil && entry.share_context_id == nil {
                    reminderStore.handleEntryDeleted(id: entry.id)
                    reactionStore.evict(root: entry.id)
                    activityStore.evict(root: entry.id)
                    recentActivityStore.remove(rootID: entry.id)
                }
            }
        }
        .environment(\.sharedPeopleRevision, sharedPeopleRevision)
        // Shared collections model for every screen in this stack (including
        // pushed destinations and overlays) — the Add-to-collection picker
        // renders instantly from it instead of refetching on every open.
        .environmentObject(collectionsViewModel)
        // Search infrastructure shared with pushed detail screens: they
        // record resume signals (opens, comments, edits, resurfaces) and mark
        // the corpus stale after thread mutations.
        .environmentObject(recentActivityStore)
        .environmentObject(searchCorpusStore)
        // Warm scope stores + transient notices, shared with pushed detail
        // screens so deletes there use the same optimistic remove/restore
        // path (and can surface failures) after the screen has dismissed.
        .environmentObject(scopeCoordinator)
        .environmentObject(noticeCenter)
        .environmentObject(reminderStore)
    }
}

private enum ActivityRoute: Hashable {
    case center
    case entry(UUID)
}

#Preview {
    MainAppView(
        supabase: SupabaseClient(
            supabaseURL: URL(string: "https://example.supabase.co")!,
            supabaseKey: "key"
        ),
        authViewModel: AuthViewModel(supabase: SupabaseClient(
            supabaseURL: URL(string: "https://example.supabase.co")!,
            supabaseKey: "key"
        ))
    )
}
