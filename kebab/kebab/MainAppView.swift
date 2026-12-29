import SwiftUI
import Supabase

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
    let onStartTyping: () -> Void
    @ViewBuilder let editor: (Binding<String>) -> Editor

    var body: some View {
        editor($draft.text)
            .onChange(of: draft.text.isEmpty) { _, empty in
                if !empty { onStartTyping() }
            }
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
    @State private var composerDraft: FeedTextDraft
    private let linkDraftKey: String
    private var composerPhotos: ComposerPhotoDraft { authViewModel.draftPhotos }
    @StateObject private var composerFiles = ComposerFileStager()
    /// Link staged in the feed composer as a compact chip (pasted URL).
    @State private var composerLink: URL?
    @State private var activeEntryMenuEntry: Entry?
    @State private var isEntryActionSheetVisible = false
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
    @State private var isActivityActive = false
    @State private var multiplayerActivityRefreshRevision = 0
    @State private var multiplayerTarget: Entry?
    @State private var activityTarget: Entry?
    @State private var hasUnreadActivity = false
    @Binding private var sharedLink: SharedEntryLink?
    @Binding private var onboarding: PendingInvitation?
    @State private var sharingSheet: EntrySharingSheet?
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
    @StateObject private var recentSearchesStore = RecentSearchesStore()
    @State private var avatarRegistry = ProfileAvatarRegistry()
    @StateObject private var profileStore: ProfileStore
    @State private var addToCollectionEntry: Entry?
    @State private var isAddToCollectionVisible: Bool = false
    /// True when the Add-to-collection surface should appear in place (quick
    /// action, keyboard may be mid-dismissal behind it) instead of sliding up.
    @State private var addToCollectionAppearsInPlace = false
    // Collections sheet behind the pinned + in the nav bar. Same two-phase
    // pattern as activeEntryMenuEntry / isEntryActionSheetVisible: `presented`
    // mounts the overlay, `visible` animates it.
    @State private var isCollectionsSheetPresented = false
    @State private var isCollectionsSheetVisible = false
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
        dismissPostCapture()
        composerSelection.returnsToKeyboard = focused
        withAnimation(reduceEditorMotion ? nil : .easeOut(duration: 0.25)) { isComposerEditorOpen = true }
    }

    private func closeComposer() {
        if composerSelection.returnsToKeyboard { composerFocusRequest = true }
        else { dismissEditorKeyboard() }
        withAnimation(reduceEditorMotion ? nil : .easeOut(duration: 0.25)) { isComposerEditorOpen = false }
    }
    // Post-capture state: the just-captured entry gets a transient action
    // strip (Comment / Add to collection / Edit) and a brief settling
    // emphasis. Action-dismissed first, timer-dismissed second (~10s).
    @State private var postCaptureEntryId: UUID?
    /// Shorter-lived (~650ms) surface emphasis on the new row — a receipt.
    @State private var settlingEntryId: UUID?
    /// Invalidates stale timers when a newer capture supersedes the strip.
    @State private var postCaptureGeneration = 0
    // Comment quick action: programmatic push into the entry's detail view
    // with the comment composer pre-focused.
    @State private var commentTargetEntry: Entry?
    @State private var isCommentTargetActive = false
    /// Lightweight transient messages (e.g. "Failed to delete") — a floating
    /// capsule above the composer, never a modal. Shared through the
    /// environment so pushed screens can surface failures after dismissing.
    @StateObject private var noticeCenter = TransientNoticeCenter()
    /// Durable reminder records + their local delivery. Owned here and
    /// shared through the environment so detail screens read the same truth.
    @StateObject private var reminderStore: ReminderStore
    /// Entry whose reminder sheet is open (two-phase, same as the entry
    /// action sheet: `entry` mounts the overlay, `visible` animates it).
    @State private var reminderSheetRequest: EntryReminderRequest?
    @State private var isReminderSheetVisible = false
    /// Reminder notification tap: the entry to push, resolved locally when
    /// possible and fetched only as a last resort.
    @State private var reminderDeepLinkEntry: Entry?
    @State private var isReminderDeepLinkActive = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let authViewModel: AuthViewModel

    init(supabase: SupabaseClient, authViewModel: AuthViewModel, multiplayerEnabled: Bool = false,
         onboarding: Binding<PendingInvitation?> = .constant(nil),
         sharedLink: Binding<SharedEntryLink?> = .constant(nil)) {
        self.supabase = supabase
        _onboarding = onboarding
        _sharedLink = sharedLink
        let owner = authViewModel.currentUserId?.uuidString ?? "signed-out"
        let textDraftKey = Self.feedDraftKey + "." + owner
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
            supabase: supabase, entryWrites: entryWrites, multiplayerEnabled: multiplayerEnabled))
        _searchCorpusStore = StateObject(wrappedValue: SearchCorpusStore(
            supabase: supabase, entryWrites: entryWrites, multiplayerEnabled: multiplayerEnabled))
        _profileStore = StateObject(wrappedValue: ProfileStore(supabase: supabase))
        _reminderStore = StateObject(wrappedValue: ReminderStore(
            repository: ReminderRepository(supabase: supabase)
        ))
        self.authViewModel = authViewModel
    }

    /// Settings panel open/close: a no-bounce spring matched to the feel of a
    /// native navigation transition.
    private static let settingsTransition: Animation = .spring(response: 0.36, dampingFraction: 1.0)

    private func openSettings() {
        dismissPostCapture()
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
        guard let filter = feedViewModel.activeCollectionFilter,
              let target = collectionsViewModel.collections.first(where: {
                  $0.id == filter.targetCollectionId
              })
        else { return "Make an entry" }
        return target.name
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
        return collectionsViewModel.collections.first { $0.id == id }?.name
    }

    private func dismissCollectionsSheet() {
        withAnimation(.easeOut(duration: 0.25)) {
            isCollectionsSheetVisible = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            isCollectionsSheetPresented = false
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
        // The quick actions belong to the creation event, not to the new
        // row's viewport position: they appear above the composer whether
        // or not the entry itself is on screen.
        beginPostCapture(for: queuedId)
        return true
    }

    // MARK: - Post-capture state

    private func beginPostCapture(for entryId: UUID) {
        postCaptureGeneration += 1
        let generation = postCaptureGeneration

        withAnimation(.easeOut(duration: 0.25)) {
            postCaptureEntryId = entryId
        }
        // Settling is a ~650ms receipt; the row fades back on clear. It never
        // replays: promotion keeps the same id and this state is set only here.
        settlingEntryId = entryId
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            if settlingEntryId == entryId {
                settlingEntryId = nil
            }
        }
        // Timer dismissal is the fallback, never the primary rule.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            if postCaptureGeneration == generation {
                dismissPostCapture()
            }
        }
    }

    /// Any meaningful user action dismisses the post-capture state at once.
    private func dismissPostCapture() {
        guard postCaptureEntryId != nil else { return }
        postCaptureGeneration += 1
        settlingEntryId = nil
        withAnimation(.easeOut(duration: 0.25)) {
            postCaptureEntryId = nil
        }
    }

    /// The just-captured entry once promoted. Quick actions need the server
    /// row (comments, filing, editing all live there); online promotion is
    /// sub-second, offline the strip stays inert until sync — matching the
    /// pending row's disabled actions. Promoted rows live in the warm scope
    /// stores (rendered lists or arrival buffers), never in a corpus mirror.
    private func promotedPostCaptureEntry() -> Entry? {
        guard let id = postCaptureEntryId else { return nil }
        guard let entry = scopeCoordinator.entry(id: id), !entry.isPending else { return nil }
        return entry
    }

    private func openCommentQuickAction() {
        guard let entry = promotedPostCaptureEntry() else { return }
        dismissPostCapture()
        commentTargetEntry = entry
        isCommentTargetActive = true
    }

    private func openAddToCollectionQuickAction() {
        guard let entry = promotedPostCaptureEntry() else { return }
        dismissPostCapture()
        // Discrete sequence, no choreography: resign the keyboard, then put
        // the opaque full-screen surface up in its final position immediately.
        // The keyboard finishes its exit invisibly BEHIND the surface, and the
        // feed (keyboard-independent) never moves — one visible plane change.
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
        addToCollectionEntry = entry
        addToCollectionAppearsInPlace = true
        withAnimation(.easeOut(duration: 0.15)) {
            isAddToCollectionVisible = true
        }
    }

    private func openEditQuickAction() {
        guard let entry = promotedPostCaptureEntry() else { return }
        dismissPostCapture()
        fullScreenEditEntry = entry
        withAnimation(.easeOut(duration: 0.25)) {
            isFullScreenEditVisible = true
        }
    }

    private func openRemindQuickAction() {
        guard let entry = promotedPostCaptureEntry() else { return }
        dismissPostCapture()
        openReminderSheet(for: entry)
    }

    // MARK: - Reminders

    private func openReminderSheet(for entry: Entry, start: ReminderSheetStart = .choices) {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
        reminderSheetRequest = EntryReminderRequest(entry: entry, start: start)
        withAnimation(.easeOut(duration: 0.25)) {
            isReminderSheetVisible = true
        }
    }

    /// Rows no warm store holds (roots beyond the loaded pages) live only in
    /// the corpus: patched there, and never offered to a feed as an arrival.
    private func wireColdEntryHooks() {
        feedViewModel.coldEntryResolver = { [weak searchCorpusStore] id in
            searchCorpusStore?.entry(id: id)
        }
        feedViewModel.onColdEntryChanged = { [weak searchCorpusStore] fresh in
            searchCorpusStore?.patch(fresh)
        }
    }

    /// Notification tap → the entry's normal detail screen. Resolved from
    /// warm scopes or the on-device corpus first (instant, offline-safe);
    /// only a genuine miss goes to the server.
    private func handleReminderDeepLink(_ entryId: UUID) {
        reminderStore.deepLinkEntryId = nil
        dismissPostCapture()
        if let local = scopeCoordinator.entry(id: entryId) ?? searchCorpusStore.entry(id: entryId),
           !local.isPending {
            presentReminderDeepLink(local)
            return
        }
        Task {
            if let fetched = await feedViewModel.fetchEntry(id: entryId) {
                presentReminderDeepLink(fetched)
            } else {
                // Deleted, or unreachable while offline: never leave a
                // notification tap pointing at a broken screen.
                showTransientNotice("That entry isn\u{2019}t here anymore")
            }
        }
    }

    private func presentReminderDeepLink(_ entry: Entry) {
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
        if let value = try? await feedViewModel.multiplayer?.hasUnread(), !Task.isCancelled {
            hasUnreadActivity = value
        }
    }

    private func showInvitation(_ invitation: PendingInvitation) {
        guard let user = authViewModel.currentUserId else { return }
        var request = invitation
        if let saved = InvitationVault.pending, let proof = request.proof, saved.proof == proof,
           saved.acceptingUser == nil || saved.acceptingUser == user {
            request = saved
        }
        request.deferred = false
        if request.proof != nil { InvitationVault.save(request) }
        if case let .invitation(current) = sharingSheet, current.id == request.id { return }
        showSharingSheet(.invitation(request))
    }

    private func restoreInvitation() {
        guard let user = authViewModel.currentUserId, onboarding == nil, sharingSheet == nil,
              let saved = InvitationVault.pending, !saved.deferred,
              saved.acceptingUser == nil || saved.acceptingUser == user else { return }
        showInvitation(saved)
    }

    private func showSharingSheet(_ sheet: EntrySharingSheet?) {
        let replacing = sharingSheet != nil && sheet != nil
        withAnimation(reduceMotion || replacing ? nil : .easeOut(duration: 0.25)) {
            sharingSheet = sheet
        }
    }

    private func dismissSharingSheet(_ id: UUID) {
        guard sharingSheet?.id == id else { return }
        if case .invitation = sharingSheet, var saved = InvitationVault.pending, saved.id == id {
            saved.deferred = true
            InvitationVault.save(saved)
        }
        showSharingSheet(nil)
    }

    private func arriveAtInvitation(_ id: UUID, invitationID: UUID) async -> Bool {
        guard sharingSheet?.id == invitationID, let user = authViewModel.currentUserId,
              let entry = await feedViewModel.fetchEntry(id: id), !Task.isCancelled,
              sharingSheet?.id == invitationID, authViewModel.currentUserId == user else { return false }
        // The invitation and its retry state live in the same overlay. Removing
        // that overlay without a dismissal animation clears it before the push.
        withAnimation(nil) { sharingSheet = nil }
        if isActivityActive { activityTarget = entry }
        else { multiplayerTarget = entry }
        scopeCoordinator.revalidateAllWarm()
        multiplayerActivityRefreshRevision &+= 1
        Task { await refreshActivityBell() }
        return true
    }

    private func openActivityEntry(_ id: UUID) async {
        guard let entry = await feedViewModel.fetchEntry(id: id), !Task.isCancelled else {
            showTransientNotice("That entry is unavailable")
            return
        }
        guard isActivityActive else { return }
        activityTarget = entry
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
    private var sharingOverlay: some View {
        if let sheet = sharingSheet {
            EntryPartialSheetOverlay(presented: true, visible: true,
                                     dismiss: { dismissSharingSheet(sheet.id) }) {
                switch sheet {
                case .share(let entry):
                    MultiplayerShareView(entry: entry, feedViewModel: feedViewModel,
                                         onDismiss: { dismissSharingSheet(sheet.id) })
                case .invitation(let invitation):
                    if let repository = feedViewModel.multiplayer, let user = authViewModel.currentUserId {
                        EntryInvitationView(
                            invitation: invitation, userID: user, repository: repository,
                            authorizeArrival: { await arriveAtInvitation($0, invitationID: invitation.id) },
                            onDismiss: { dismissSharingSheet(sheet.id) }
                        )
                    }
                case .reference(let requestID, let link):
                    if let repository = feedViewModel.multiplayer {
                        SharedEntryLinkView(link: link, repository: repository, open: openMultiplayerEntry,
                                            onDismiss: { dismissSharingSheet(requestID) })
                    }
                }
            }
            .id(sheet.id)
        }
    }

    private func reconcileInvitationAccess(_ rootID: UUID) async {
        guard !reconciledRevocations.contains(rootID), let user = authViewModel.currentUserId else { return }
        do {
            guard try await feedViewModel.authorizedEntry(id: rootID) == nil,
                  !Task.isCancelled, authViewModel.currentUserId == user else { return }
            reconciledRevocations.insert(rootID)
            let removed = searchCorpusStore.invalidateSharedThread(rootID)
            feedViewModel.evictDownloadedAttachments(from: removed)
            scopeCoordinator.removeEverywhere(id: rootID)
            feedViewModel.invalidateSharedThread(rootID)
            if multiplayerTarget?.id == rootID || multiplayerTarget?.root_id == rootID {
                multiplayerTarget = nil
            }
            if activityTarget?.id == rootID || activityTarget?.root_id == rootID {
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

    /// Transient strip in the reclaimed area above the composer, targeting
    /// the entry that was just created. Flat capsules, feed language.
    private var postCaptureStrip: some View {
        // Scrolls rather than compressing labels if the three don't fit at a
        // given width; they fit comfortably at common device widths.
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Style.Spacing.x2) {
                postCaptureAction(
                    "Comment",
                    iconName: "message-circle",
                    action: openCommentQuickAction
                )
                postCaptureAction(
                    "Add to collection",
                    iconName: "folder",
                    action: openAddToCollectionQuickAction
                )
                postCaptureAction(
                    "Edit",
                    iconName: "pencil-edit-02",
                    action: openEditQuickAction
                )
                // Last in the row on purpose: the primary three keep their
                // positions, and this one is reachable by scrolling.
                postCaptureAction(
                    "Remind me",
                    iconName: "clock-01",
                    action: openRemindQuickAction
                )
            }
            .padding(.horizontal, Style.Spacing.x4)
            .frame(maxWidth: .infinity)
        }
        // Horizontal ScrollViews claim all offered height; pin to content.
        .fixedSize(horizontal: false, vertical: true)
    }


    private func postCaptureAction(
        _ title: String,
        iconName: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: 6) {
                Icon(iconName, glyphSize: Style.Icon.glyphSmall)
                    .foregroundColor(Style.Color.primaryText)

                Text(title)
                    .font(Style.Typography.meta())
                    .foregroundColor(Style.Color.primaryText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, Style.Spacing.x3)
            .frame(height: 36)
            .background(
                Capsule()
                    .fill(Style.Color.composerBackground)
                    .overlay(Capsule().stroke(Style.Color.separator, lineWidth: 1))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Optimistic entry deletion: the entry leaves every warm scope the
    /// instant the user confirms — no collapse, no fade, the row is simply
    /// gone — while the backend delete runs invisibly (with its own transport
    /// retries). Only a genuine failure restores the entry and surfaces a
    /// transient notice.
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
        NavigationStack {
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
                            dismissPostCapture()
                            if searchWorkspace == nil {
                                searchWorkspace = SearchWorkspace(
                                    corpus: searchCorpusStore,
                                    recentSearches: recentSearchesStore,
                                    recentActivity: recentActivityStore
                                )
                            }
                            isSearchActive = true
                        },
                        onActivityTapped: feedViewModel.multiplayer == nil ? nil : { isActivityActive = true },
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
                            dismissPostCapture()
                            scopeCoordinator.activate(.all)
                            feedViewModel.activeCollectionFilter = nil
                        },
                        onSelectParent: { parent in
                            dismissPostCapture()
                            scopeCoordinator.activate(.parent(parent.id))
                            // A parent becoming active makes its subs likely
                            // next stops: warm their newest pages.
                            scopeCoordinator.prefetch(
                                collectionsViewModel.subCollections(for: parent.id).map { .sub($0.id) }
                            )
                            // Tabs don't toggle: re-tapping the selected parent
                            // stays put (already its aggregate view).
                            feedViewModel.activeCollectionFilter = .all(parentId: parent.id)
                        },
                        onSelectSub: { sub in
                            dismissPostCapture()
                            // Chips are optional refinements that toggle:
                            // re-tapping the active one returns to the parent
                            // aggregate (no explicit "All" control).
                            if feedViewModel.activeCollectionFilter == .single(id: sub.id),
                               let parentId = sub.parentId {
                                scopeCoordinator.activate(.parent(parentId))
                                feedViewModel.activeCollectionFilter = .all(parentId: parentId)
                            } else {
                                scopeCoordinator.activate(.sub(sub.id))
                                feedViewModel.activeCollectionFilter = .single(id: sub.id)
                            }
                        },
                        onPlusTapped: {
                            // Drop the keyboard first so the sheet (or the
                            // full-screen flow) never presents underneath it.
                            // Synchronous resign, same pattern as the entry
                            // ellipsis — no delay needed.
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder),
                                to: nil, from: nil, for: nil
                            )
                            dismissPostCapture()
                            // From All the only relevant action is creating a
                            // collection — go straight to the full-screen flow.
                            if case .all = collectionsSheetContext {
                                withAnimation(.easeOut(duration: 0.25)) {
                                    isNewCollectionVisible = true
                                }
                            } else {
                                isCollectionsSheetPresented = true
                                withAnimation(.easeOut(duration: 0.25)) {
                                    isCollectionsSheetVisible = true
                                }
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
                                feedViewModel: feedViewModel,
                                containerHeight: geometry.size.height,
                                settlingEntryId: settlingEntryId,
                                onUserScroll: { dismissPostCapture() },
                                onEntryOpened: { dismissPostCapture() },
                                onMoreTapped: { entry in
                                    dismissPostCapture()
                                    activeEntryMenuEntry = entry
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        isEntryActionSheetVisible = true
                                    }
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
                                    dismissPostCapture()
                                    openReminderSheet(for: entry, start: .editCurrent)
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
                    // Constant reserve for the floating composer. This is the
                    // feed's ONLY bottom inset: it never changes with composer
                    // state, the quick-action strip, or the keyboard, so the
                    // feed's scroll geometry is a stable physical surface.
                    .safeAreaPadding(.bottom, Style.Layout.feedBottomReserve)
                    .task(id: authViewModel.currentUserId) {
                        composerFiles.configure(owner: authViewModel.currentUserId)
                        composerSelection.configureAttachments(owner: authViewModel.currentUserId)
                    }
                    .task {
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
                        feedViewModel.onEntryDeleteRequested = { [weak searchCorpusStore] id in
                            searchCorpusStore?.removeEntry(id: id)
                        }
                        // Deletes confirmed from any screen (detail included)
                        // drop and tombstone the row in every warm scope.
                        // For the feed's own optimistic path this is a no-op
                        // second removal.
                        feedViewModel.onEntryDeleted = { [weak scopeCoordinator, weak reminderStore, weak searchCorpusStore] id in
                            searchCorpusStore?.finishDeletion(id: id)
                            scopeCoordinator?.noteDeletedEverywhere(id: id)
                            // No orphan delivery, no dead deep link: the
                            // reminder dies with the entry. Deliberately on
                            // the confirmed path — a reminder for an entry
                            // that survived a failed delete is still correct.
                            reminderStore?.handleEntryDeleted(id: id)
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
                        // SWR: cached page already rendered; revalidate quietly.
                        scopeCoordinator.activate(.all)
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
                // The feed layer is keyboard-independent, always: the keyboard
                // is an input surface that covers the feed, never one that
                // resizes it. The composer floats in its own keyboard-avoiding
                // layer below; full-screen surfaces handle their own keyboards.
                .ignoresSafeArea(.keyboard)
                // Left-edge swipe opens settings (same push as the gear tap),
                // via a window-level UIScreenEdgePanGestureRecognizer so feed
                // scrolling stays fully native — see EdgeSwipeRecognizer.
                .background(
                    EdgeSwipeRecognizer(
                        canBegin: {
                            !isSettingsOpen
                                && activeEntryMenuEntry == nil
                                && !isCollectionsSheetPresented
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
                // Composer layer: a keyboard-avoiding ZStack sibling, NOT a
                // safeAreaInset. The strip and every composer state change
                // (focus, growth, clearing on send) float over the feed
                // without touching its scroll insets; only this layer rides
                // the keyboard.
                VStack(spacing: 0) {
                    // The area above the composer hosts the transient
                    // post-capture actions — overlaid, never layout.
                    if postCaptureEntryId != nil {
                        postCaptureStrip
                            .padding(.bottom, Style.Spacing.x2)
                            .transition(.opacity)
                    }

                    FeedDraftEditor(draft: composerDraft, onStartTyping: dismissPostCapture) { text in
                        ComposerView(
                            text: text,
                            maxHeight: geometry.size.height * Style.Layout.composerMaxHeightFraction,
                            placeholder: composerPlaceholder,
                            stagesPastedLinks: true,
                            showsControls: !isSettingsOpen,
                            photoDraft: composerPhotos,
                            attachedLink: $composerLink,
                            requestFocus: $composerFocusRequest,
                            onSent: { content in
                                sendDraft(content)
                            },
                            onFocus: {
                                dismissPostCapture()
                            },
                            fileStager: composerFiles,
                            selection: composerSelection,
                            onOpenRichText: { openComposer(focused: $0) }
                        )
                    }
                }
                // No opaque fill: the chips and glass composer float over
                // the feed, which scrolls visibly behind them. A soft
                // fade keeps the very bottom edge legible.
                .background(
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(color: Style.Color.background.opacity(0), location: 0),
                            .init(color: Style.Color.background.opacity(0.85), location: 1.0)
                        ]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(.container, edges: .bottom)
                )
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
            .composerOptionsHost()
            .overlay {
                if isComposerEditorOpen {
                    FeedDraftEditor(draft: composerDraft, onStartTyping: {}) { text in
                        FullScreenEntryEditor(text: text, photos: composerPhotos, files: composerFiles,
                            retained: .constant([]), stagedLink: $composerLink, selection: composerSelection,
                            title: "New entry", actionLabel: "Send entry",
                            onClose: closeComposer, onSubmit: { sendDraft($0) }) { EmptyView() }
                    }
                    .transition(reduceEditorMotion ? .identity : .move(edge: .bottom))
                }
            }
            .entryActionsHost(
                menuEntry: $activeEntryMenuEntry,
                isMenuVisible: $isEntryActionSheetVisible,
                editEntry: $fullScreenEditEntry,
                isEditVisible: $isFullScreenEditVisible,
                addToCollectionEntry: $addToCollectionEntry,
                isAddToCollectionVisible: $isAddToCollectionVisible,
                addToCollectionAppearsInPlace: $addToCollectionAppearsInPlace,
                feedViewModel: feedViewModel,
                openReminderSheet: { openReminderSheet(for: $0) }
            )
            // Collections sheet behind the nav bar's pinned +: creation is
            // relative to the current parent scope, management applies to the
            // deepest selected location.
            .overlay(alignment: .bottom) {
                if isCollectionsSheetPresented {
                    ZStack(alignment: .bottom) {
                        Color.black.opacity(0.4)
                            .ignoresSafeArea()
                            .transaction { $0.animation = nil }
                            .onTapGesture { dismissCollectionsSheet() }

                        if isCollectionsSheetVisible {
                            let context = collectionsSheetContext
                            CollectionsSheetView(
                                context: context,
                                onNewSubCollection: {
                                    // The sheet only launches actions —
                                    // naming happens on the shared
                                    // full-screen surface.
                                    guard let parent = context.parent else { return }
                                    dismissCollectionsSheet()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        newSubParent = parent
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isNewSubVisible = true
                                        }
                                    }
                                },
                                onRename: {
                                    guard let managed = context.managed else { return }
                                    dismissCollectionsSheet()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        renameTarget = managed
                                        withAnimation(.easeOut(duration: 0.25)) {
                                            isRenameVisible = true
                                        }
                                    }
                                },
                                onRequestDelete: {
                                    guard let managed = context.managed else { return }
                                    dismissCollectionsSheet()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        deleteCandidate = managed
                                    }
                                },
                                onDismiss: { dismissCollectionsSheet() }
                            )
                            .transition(.move(edge: .bottom))
                        }
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
            }
            // Full-screen New Collection creation, entered directly from +
            // while All is selected — same presentation as full-screen entry
            // editing, a deliberate creation surface rather than a sheet.
            .overlay {
                if isNewCollectionVisible {
                    NewCollectionFullScreenView(
                        collectionsViewModel: collectionsViewModel,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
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
                    .transition(.move(edge: .bottom))
                }
            }
            // Full-screen New Sub-collection launched from the contextual sheet.
            .overlay {
                if isNewSubVisible, let parent = newSubParent {
                    NewCollectionFullScreenView(
                        collectionsViewModel: collectionsViewModel,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
                                isNewSubVisible = false
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                newSubParent = nil
                            }
                        },
                        title: "New sub-collection",
                        parentId: parent.id,
                        existingSiblingNames: collectionsViewModel.subCollections(for: parent.id).map { $0.name },
                        onSuccess: { created in
                            scopeCoordinator.activate(.sub(created.id))
                            feedViewModel.activeCollectionFilter = .single(id: created.id)
                        }
                    )
                    .transition(.move(edge: .bottom))
                }
            }
            // Lightweight transient notice (delete failures): a floating
            // capsule above the composer that fades in and out on its own.
            .overlay(alignment: .bottom) {
                if let notice = noticeCenter.message {
                    Text(notice)
                        .font(Style.Typography.meta())
                        .foregroundColor(Style.Color.primaryText)
                        .padding(.horizontal, Style.Spacing.x4)
                        .frame(height: 36)
                        .background(
                            Capsule()
                                .fill(Style.Color.composerBackground)
                                .overlay(Capsule().stroke(Style.Color.separator, lineWidth: 1))
                        )
                        .padding(.bottom, 96)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            // Full-screen Rename launched from the contextual sheet, with the
            // existing name prefilled.
            .overlay {
                if isRenameVisible, let target = renameTarget {
                    NewCollectionFullScreenView(
                        collectionsViewModel: collectionsViewModel,
                        onDismiss: {
                            withAnimation(.easeOut(duration: 0.25)) {
                                isRenameVisible = false
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                renameTarget = nil
                            }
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
                    .transition(.move(edge: .bottom))
                }
            }
            .entryReminderHost(request: $reminderSheetRequest, isVisible: $isReminderSheetVisible)
            // A reminder that came due while the user was elsewhere in Kebab:
            // its own quiet banner, never the system one over the app.
            .overlay(alignment: .top) {
                if let delivery = reminderStore.foregroundDelivery {
                    ReminderInAppBannerView(
                        body_: delivery.body,
                        onTap: {
                            reminderStore.foregroundDelivery = nil
                            handleReminderDeepLink(delivery.entryId)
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
            // Notification tap lands in the entry's normal detail screen —
            // no special reminder screen exists.
            .onChange(of: reminderStore.deepLinkEntryId) { _, id in
                if let id { handleReminderDeepLink(id) }
            }
            .navigationDestination(isPresented: $isReminderDeepLinkActive) {
                if let entry = reminderDeepLinkEntry {
                    EntryDetailView(entry: entry, feedViewModel: feedViewModel)
                }
            }
            .navigationDestination(isPresented: $isSearchActive) {
                if let workspace = searchWorkspace {
                    SearchView(workspace: workspace, feedViewModel: feedViewModel)
                }
            }
            .navigationDestination(isPresented: $isActivityActive) {
                if let repository = feedViewModel.multiplayer {
                    MultiplayerActivityView(
                        repository: repository,
                        refreshRevision: multiplayerActivityRefreshRevision,
                        open: openActivityEntry,
                        onRead: refreshActivityBell,
                        openInvitation: showInvitation
                    )
                    .navigationDestination(isPresented: Binding(
                        get: { activityTarget != nil },
                        set: { if !$0 { activityTarget = nil } }
                    )) {
                        if let entry = activityTarget { multiplayerDetail(entry) }
                    }
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { multiplayerTarget != nil }, set: { if !$0 { multiplayerTarget = nil } }
            )) {
                if let entry = multiplayerTarget {
                    multiplayerDetail(entry)
                }
            }
            .task(id: scenePhase) {
                guard feedViewModel.multiplayer != nil, scenePhase == .active else { return }
                await replayInvitationAccessChanges()
                await refreshActivityBell()
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                    await refreshActivityBell()
                    if isActivityActive { multiplayerActivityRefreshRevision &+= 1 }
                    await replayInvitationAccessChanges()
                    await scopeCoordinator.store(for: .all).revalidateNewest()
                }
            }
            // Fully backing out of Search ends the session; the next open
            // starts at Recent Activity. (Entering results keeps Search
            // suspended — this fires only when Search itself pops.)
            .onChange(of: isSearchActive) { _, active in
                if !active {
                    searchWorkspace = nil
                }
            }
            // Comment quick action: straight into the new entry's thread with
            // the comment composer focused — jot → think with zero extra taps.
            .navigationDestination(isPresented: $isCommentTargetActive) {
                if let entry = commentTargetEntry {
                    EntryDetailView(
                        entry: entry,
                        feedViewModel: feedViewModel,
                        autoFocusComposer: true
                    )
                }
            }
            .onChange(of: composerLink) { _, newValue in
                UserDefaults.standard.set(newValue?.absoluteString, forKey: linkDraftKey)
            }
            // Returning to the foreground is a natural moment to drain the outbox.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    feedViewModel.kickFlush()
                    // Reminder truth is re-derived on every return: permission
                    // state, server records, and scheduling all reconcile.
                    Task { await reminderStore.refresh() }
                    Task { await profileStore.refresh() }
                    // Foreground revalidation: silent; every warm scope keeps
                    // its position and applies its own arrival rule.
                    scopeCoordinator.revalidateAllWarm()
                }
            }
            .onChange(of: profileStore.entryProfile) { old, new in
                if old != nil, new != nil { scopeCoordinator.revalidateAllWarm() }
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
            await MultiplayerRealtimeInvalidator(supabase: supabase).run(userID: userID) { signal in
                guard authViewModel.currentUserId == userID else { return }
                if case let .checklist(id) = signal {
                    Task { await feedViewModel.sharedChecklist?.receiveSignal(for: id) }
                    return
                }
                if case let .accessChanged(rootID) = signal {
                    reconciledRevocations.remove(rootID)
                    Task { await reconcileInvitationAccess(rootID) }
                    return
                }
                guard case let .general(subjectID) = signal else { return }
                multiplayerActivityRefreshRevision &+= 1
                Task {
                    if let subjectID {
                        await feedViewModel.refreshSharedEntry(subjectID, inPlace: true, fromRealtime: true)
                    }
                    await refreshActivityBell()
                }
                scopeCoordinator.revalidateAllWarm()
            }
        }
        .environment(\.showEntryShare) { entry in
            guard sharingSheet == nil else { return }
            showSharingSheet(.share(entry))
        }
        .accessibilityHidden(sharingSheet != nil)
        .overlay(alignment: .bottom) { sharingOverlay }
        .onChange(of: onboarding, initial: true) { _, invitation in
            if let invitation { showInvitation(invitation); onboarding = nil }
        }
        .task(id: authViewModel.currentUserId) { restoreInvitation() }
        .task(id: scenePhase == .active && sharingSheet == nil ? sharedLink : nil) {
            guard scenePhase == .active, let sharedLink, sharingSheet == nil else { return }
            showSharingSheet(.reference(UUID(), sharedLink))
            self.sharedLink = nil
        }
        .environment(\.ownEntryProfile, profileStore.entryProfile)
        .environment(\.profileAvatars, avatarRegistry)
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

private enum EntrySharingSheet: Identifiable {
    case share(Entry)
    case invitation(PendingInvitation)
    case reference(UUID, SharedEntryLink)

    var id: UUID {
        switch self {
        case .share(let entry): entry.id
        case .invitation(let invitation): invitation.id
        case .reference(let id, _): id
        }
    }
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
