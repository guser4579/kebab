import Foundation
import Combine
import LinkPresentation
import Supabase
import UIKit
import Network

/// Collection fields needed to render an entry's breadcrumb locally —
/// resolved from the collections model instead of a server round-trip.
struct CollectionDisplayInfo {
    let name: String
    let parentId: UUID?
    let parentName: String?
}

@MainActor
final class FeedViewModel: ObservableObject {

    @Published var errorMessage: String?
    /// Entries composed on-device that haven't reached the server yet.
    @Published var pendingEntries: [PendingEntry] = []
    /// Single-select collection scope. Also drives composer targeting: while
    /// active, new entries are added to `targetCollectionId`.
    @Published var activeCollectionFilter: CollectionFilter?
    /// Resolves a collection id to display info (name + parent). Set by the
    /// owner from the collections model so pending and freshly promoted
    /// entries render breadcrumbs and match aggregate filters without a
    /// server round-trip.
    var collectionInfoResolver: ((UUID) -> CollectionDisplayInfo?)?
    /// Fired when an outbox entry is promoted to a server row, so the paged
    /// All store can adopt it without a reload.
    var onMembershipChanged: ((UUID, UUID?) -> Void)?
    var onEntryPromoted: ((Entry) -> Void)?
    /// Fired with the freshly patched entry after any optimistic mutation
    /// (checklist, fire, resurface, edit, enrichment, hidden toggle, comment
    /// count, membership) — the owner reconciles it into every warm scope
    /// store and the search corpus. This replaced the retired whole-corpus
    /// mirror's lookup-based fan-out.
    var onEntryChanged: ((Entry) -> Void)?
    /// Fired when content changed for something no warm store holds (a
    /// comment, or a root beyond the loaded pages) — the owner marks the
    /// search corpus stale so its next look refetches.
    var onCommentContentChanged: (() -> Void)?
    /// Fired the instant a delete is issued, BEFORE the network round trip,
    /// whichever screen initiated it. Cached read surfaces (the search corpus)
    /// drop the row and its descendants here rather than on confirmation: a
    /// thing the user has deleted must never stay tappable somewhere else
    /// while the request is in flight. Paired with `onEntryDeleteFailed`.
    var onEntryDeleteRequested: ((UUID) -> Void)?
    /// Fired when a delete is confirmed by the server, whichever screen
    /// initiated it, so every warm scope store drops (and tombstones) the row.
    var onEntryDeleted: ((UUID) -> Void)?
    /// A genuine backend rejection after the optimistic drop above: cached
    /// surfaces reconcile back to authoritative truth rather than staying
    /// silently short a row.
    var onEntryDeleteFailed: ((UUID) -> Void)?
    /// Resolves the freshest warm copy of an entry (scope stores + arrival
    /// buffers). Optimistic patches are computed against this truth; a miss
    /// means nothing on any warm surface renders the entry.
    var entryResolver: ((UUID) -> Entry?)?
    /// The on-device corpus copy of a row no warm store holds: a comment, or a
    /// root beyond the loaded pages (most of what an Explore lens lists).
    var coldEntryResolver: ((UUID) -> Entry?)?
    /// Fired with a freshly patched cold row. Mirrors it locally and nothing
    /// else — `onEntryChanged` would make every matching feed adopt it as a
    /// new arrival at its live edge.
    var onColdEntryChanged: ((Entry) -> Void)?
    /// Resolves a thread from purely local state (warm scopes + the on-device
    /// corpus mirror). Detail screens call this from `init`, so the correct
    /// thread geometry exists in the FIRST rendered frame instead of arriving
    /// with the network. Never performs I/O.
    var localThreadResolver: ((UUID) -> LocalThread)?

    /// Everything a detail screen needs to lay out a thread before it appears.
    struct LocalThread {
        let root: Entry?
        let comments: [Entry]
        var data: ThreadData? = nil
        static let empty = LocalThread(root: nil, comments: [])
    }

    /// True when two thread snapshots carry the same rows, ignoring fetch
    /// order. Lets a refresh that changed nothing skip rebuilding presentation
    /// state, so a normal open → refresh never reconstructs the screen.
    static func isSameThread(_ a: [Entry], _ b: [Entry]) -> Bool {
        guard a.count == b.count else { return false }
        return a.sorted { $0.id.uuidString < $1.id.uuidString }
            == b.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    // Complete thread snapshots are separate from the search projection,
    // which may contain only the portion of a thread in its current index.
    private struct StoredThread: Codable {
        let comments: [Entry]
        let completedAt: Date
    }

    private let threadGeneration = LocalStore.writeGeneration
    private var loadedThreads: [UUID: LocalThread] = [:]
    private var loadedThreadOrder: [UUID] = []
    private var storedPersonalThreads: [UUID: StoredThread]?
    private var threadReads: [UUID: ThreadRead] = [:]
    var threadReactions: EntryReactionStore?

    func localThread(rootId: UUID) -> LocalThread {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id,
              threadGeneration == LocalStore.writeGeneration else { return .empty }
        let seed = localThreadResolver?(rootId) ?? .empty
        if let completed = loadedThreads[rootId] {
            return LocalThread(root: seed.root, comments: completed.comments, data: completed.data)
        }
        if let root = seed.root, root.user_id == owner, root.share_context_id == nil, !root.isTombstone,
           let stored = personalThreads(for: owner)[rootId] {
            return LocalThread(root: root, comments: stored.comments, data: ThreadData(entries: stored.comments))
        }
        return seed
    }

    private func threadKey(_ owner: UUID) -> String { "personal-thread-snapshots-140-\(owner)" }

    private func personalThreads(for owner: UUID) -> [UUID: StoredThread] {
        if let storedPersonalThreads { return storedPersonalThreads }
        let stored = LocalStore.load([UUID: StoredThread].self, from: threadKey(owner)) ?? [:]
        storedPersonalThreads = stored
        return stored
    }

    private func savePersonalThreads(_ threads: [UUID: StoredThread], owner: UUID) {
        storedPersonalThreads = threads
        LocalStore.save(threads, as: threadKey(owner), generation: threadGeneration,
                        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func discardThreadSnapshot(_ id: UUID) {
        loadedThreads.removeValue(forKey: id)
        loadedThreadOrder.removeAll { $0 == id }
        threadReads.removeValue(forKey: id)?.task.cancel()
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id else { return }
        var personal = personalThreads(for: owner)
        if personal.removeValue(forKey: id) != nil { savePersonalThreads(personal, owner: owner) }
    }

    private func retainThread(_ comments: [Entry], root: UUID, owner: UUID) {
        if loadedThreads[root]?.comments != comments {
            loadedThreads[root] = LocalThread(root: nil, comments: comments, data: ThreadData(entries: comments))
        }
        loadedThreadOrder.removeAll { $0 == root }
        loadedThreadOrder.append(root)
        if loadedThreadOrder.count > 24 { loadedThreads.removeValue(forKey: loadedThreadOrder.removeFirst()) }

        guard comments.count <= 48, let entry = localThreadResolver?(root).root,
              entry.user_id == owner, entry.share_context_id == nil, !entry.isTombstone,
              comments.allSatisfy({ $0.user_id == owner && $0.share_context_id == nil }) else { return }
        var personal = personalThreads(for: owner)
        guard personal[root]?.comments != comments else { return }
        personal[root] = StoredThread(comments: comments, completedAt: .now)
        if personal.count > 12 {
            let newest = personal.sorted { $0.value.completedAt > $1.value.completedAt }.prefix(12)
            personal = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }
        savePersonalThreads(personal, owner: owner)
    }

    /// The signed-in user, for display-entry construction. Set at launch.
    private(set) var currentUserId: UUID?

    @Published private(set) var pendingReplies: [Entry] = []
    @Published private var discussionWrites: [PendingEntry] = []
    private var sendingEdits: Set<UUID> = []
    var onAttachmentEditFailure: ((String) -> Void)?
    var onAttachmentEditSuccess: ((Entry) -> Void)?
    let attachmentEditConfirmed = PassthroughSubject<Entry, Never>()
    @Published private(set) var sendingReplyIDs: Set<UUID> = []
    let replyConfirmed = PassthroughSubject<Entry, Never>()
    let sharedEntryChanged = PassthroughSubject<Entry, Never>()
    let sharedAccessRevoked = PassthroughSubject<UUID, Never>()

    func invalidateSharedThread(_ rootID: UUID) {
        discardThreadSnapshot(rootID)
        threadStates[rootID, default: ThreadState()].revision += 1
        sharedAccessRevoked.send(rootID)
    }

    func evictDownloadedAttachments(from entries: [Entry]) {
        let storage = AttachmentStorage(supabase: supabase)
        for entry in entries { storage.evictDownloadedAttachments(for: entry) }
    }
    private var sharedRevisions: [UUID: Int] = [:]
    let multiplayer: MultiplayerRepository?
    let sharedChecklist: SharedChecklistStore?
    let resurfaces: ResurfaceStore?
    private var checklistPatches: AnyCancellable?
    let checklistChanged = PassthroughSubject<(UUID, SharedChecklistState), Never>()
    var onReplyConfirmed: ((Entry, Bool) -> Void)?

    func configure(userId: UUID) {
        guard currentUserId != userId else { return }
        if currentUserId != nil {
            entryWrites.reset()
            resetOutboxRetry()
        }
        let firstSession = currentUserId == nil
        currentUserId = userId
        sharedRevisions.removeAll()
        sharedChecklist?.configure(userID: userId)
        resurfaces?.configure(owner: userId)
        scheduleDeferredEnrichments(for: userId)
        let restored = outbox.loadAll()
        outbox.sweepOrphanedFiles(keeping: restored)
        pendingEntries = restored.filter { $0.authorUserId == userId && $0.discussion == nil }
        discussionWrites = restored.filter { $0.authorUserId == userId && $0.discussion != nil }
        sendingReplyIDs.removeAll()
        sendingEdits.removeAll()
        pendingReplies = outbox.loadReplies(owner: userId) + discussionWrites.compactMap(pendingAttachmentReply)
        if firstSession { startConnectivityMonitor() }
        kickFlush()
    }

    /// Fans a patch out to wherever the row actually lives. For patches that
    /// don't reorder anything (fire, checklist): a cold row stays cold.
    func publishInPlacePatch(_ entry: Entry) {
        if entryResolver?(entry.id) != nil {
            onEntryChanged?(entry)
        } else {
            onColdEntryChanged?(entry)
        }
    }

    /// Outbox entries mapped to display form, newest first — consumed by the
    /// paged All feed, which renders pending entries at the live edge.
    var pendingDisplayEntries: [Entry] {
        pendingEntries.reversed().map { displayEntry(for: $0) }
    }

    /// Maps an outbox item to a display-only Entry, with file:// image
    /// attachments so offline photos render at full parity.
    private func displayEntry(for pending: PendingEntry) -> Entry {
        var imageAttachments = pending.imageFilenames.map { filename in
            EntryAttachment(
                type: "image",
                url: outbox.imageURL(for: filename).absoluteString,
                title: nil,
                favicon_url: nil,
                image_url: nil
            )
        }
        // Files render from their outbox copies: no path yet, so a card opens
        // the local bytes and shows the local thumbnail.
        for file in pending.files ?? [] {
            imageAttachments.append(EntryAttachment(
                type: "file",
                url: outbox.fileURL(for: file.localFilename).absoluteString,
                title: nil,
                favicon_url: nil,
                image_url: nil,
                file: FileMetadata(
                    path: "",
                    name: file.name,
                    mime: file.mime,
                    size: file.size,
                    kind: file.kind.rawValue,
                    thumb_url: file.thumbnailFilename.map { outbox.fileURL(for: $0).absoluteString },
                    duration: file.duration,
                    page_count: file.pageCount
                )
            ))
        }
        // Staged link renders as a link card from the first frame, matching
        // the promoted form.
        if let stagedURL = pending.linkURL {
            imageAttachments.append(EntryAttachment(
                type: "link",
                url: stagedURL,
                title: nil,
                favicon_url: nil,
                image_url: nil
            ))
        }
        let info = pending.collectionId.flatMap { collectionInfoResolver?($0) }
        return Entry(
            id: pending.id,
            user_id: currentUserId ?? pending.id,
            parent_id: nil,
            root_id: nil,
            depth: 0,
            content: pending.content,
            created_at: pending.createdAt,
            pinned_at: nil,
            isContentHidden: false,
            comment_count: nil,
            resurface_count: 0,
            fire_count: 0,
            attachments: imageAttachments.isEmpty ? nil : orderedAttachments(imageAttachments, for: pending),
            collection_id: pending.collectionId,
            collection_name: info?.name,
            collection_parent_id: info?.parentId,
            collection_parent_name: info?.parentName,
            isPending: true,
            pendingFailed: pending.failed
        )
    }

    private let repository: EntryRepository
    private let collectionRepository: CollectionRepository
    private let attachmentStorage: AttachmentStorage
    private let xPosts: XPostRepository
    private let supabase: SupabaseClient
    private let outbox = OutboxStore()
    private let pathMonitor = NWPathMonitor()
    var onConnectivityChanged: ((Bool) -> Void)?
    private var isFlushing = false
    private var outboxRetry: Task<Void, Never>?
    private var sharedReplyRetry: Task<Void, Never>?
    private var retryDelay: Double = 1
    private var enrichmentDrains: Set<UUID> = []
    private var enrichmentWake: Task<Void, Never>?

    let entryWrites: EntryMutationQueue

    init(supabase: SupabaseClient, entryWrites: EntryMutationQueue? = nil, multiplayerEnabled: Bool = false) {
        self.entryWrites = entryWrites ?? EntryMutationQueue()
        self.repository = EntryRepository(supabase: supabase, multiplayerEnabled: multiplayerEnabled)
        let multiplayer = multiplayerEnabled ? MultiplayerRepository(supabase: supabase) : nil
        self.multiplayer = multiplayer
        self.sharedChecklist = multiplayer.map { SharedChecklistStore(repository: $0, outbox: OutboxStore()) }
        self.resurfaces = multiplayer.map { ResurfaceStore(repository: $0, outbox: OutboxStore()) }
        self.collectionRepository = CollectionRepository(supabase: supabase)
        self.attachmentStorage = AttachmentStorage(supabase: supabase)
        self.xPosts = XPostRepository(supabase: supabase)
        self.supabase = supabase
        checklistPatches = sharedChecklist?.changes.sink { [weak self] id, state in
            guard let self else { return }
            if let entry = self.entryResolver?(id) {
                let updated = state.merging(into: entry)
                if updated != entry { self.publishInPlacePatch(updated) }
            }
            self.checklistChanged.send((id, state))
        }
    }

    private func startConnectivityMonitor() {
        // Flush the outbox whenever connectivity (re)appears — including the
        // initial callback at launch, which drains anything left over from a
        // previous session.
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.onConnectivityChanged?(connected)
                guard connected else { return }
                self?.drainReplies()
                self?.drainAttachmentEdits()
                self?.sharedChecklist?.drain()
                self?.resurfaces?.drain()
                await self?.flushOutbox()
                // Same signal, same reason: work that was owed to a saved
                // entry and couldn't complete while the network was gone.
                await self?.drainXEnrichments()
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "kebab.connectivity"))
    }

    // MARK: - Send (queue-then-flush)

    /// Stages the entry in the on-disk outbox and kicks a sync. The send
    /// always succeeds locally — the entry appears in the feed immediately
    /// with a pending mark, and delivery happens whenever connectivity
    /// allows. Returns the entry's stable client-generated id (the same id
    /// it keeps after promotion, so post-capture actions can target it), or
    /// nil only if the outbox itself can't write (disk full), in which case
    /// the caller restores the draft.
    @discardableResult
    func queueEntry(
        content: String,
        images: [PendingImage] = [],
        files: [PendingFile] = [],
        linkURL: URL? = nil,
        collectionId: UUID? = nil,
        photoDraft: PendingEntry? = nil,
        attachmentOrder: [UUID]? = nil
    ) -> UUID? {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id else { return nil }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || photoDraft != nil || !images.isEmpty || !files.isEmpty || linkURL != nil else { return nil }

        do {
            let pending = try outbox.enqueue(
                content: content,
                images: images,
                files: files,
                linkURL: linkURL?.absoluteString,
                collectionId: collectionId,
                authorUserId: owner,
                photoDraft: photoDraft,
                attachmentOrder: attachmentOrder
            )
            pendingEntries.append(pending)
            kickFlush()
            return pending.id
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func kickFlush() {
        drainReplies()
        drainAttachmentEdits()
        sharedChecklist?.drain()
        resurfaces?.drain()
        Task { await flushOutbox() }
    }

    private func drainReplies() {
        let failed = Set(discussionWrites.filter(\.failed).map(\.id))
        for reply in pendingReplies where !failed.contains(reply.id) {
            deliverReply(reply, initialSend: false)
        }
    }

    private func scheduleSharedReplyRetry() {
        guard sharedReplyRetry == nil else { return }
        sharedReplyRetry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.sharedReplyRetry = nil
            self?.drainReplies()
            self?.drainAttachmentEdits()
        }
    }

    /// Read the next item from the live queue after each awaitable upload.
    /// A single delayed wake owns retries while the connection is available.
    /// When offline, the path monitor wakes the drain on reconnect.
    ///
    /// Reconciliation is promote-in-place: on successful persistence the
    /// pending entry becomes a regular entry in the same state update, so the
    /// rendered row keeps its identity and position — the user never sees the
    /// local entry disappear and the database entry reappear.
    func flushOutbox() async {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id,
              !isFlushing, outboxRetry == nil else { return }
        isFlushing = true
        defer {
            isFlushing = false
            if currentUserId != owner { kickFlush() }
        }

        while currentUserId == owner, supabase.auth.currentSession?.user.id == owner,
              pathMonitor.currentPath.status == .satisfied,
              var pending = pendingEntries.first(where: { !$0.failed }) {
            do {
                let session = try await supabase.auth.session
                guard session.user.id == owner, pending.authorUserId == owner else { return }
                let attachments: [EntryAttachment]
                if let saved = pending.savedAttachments {
                    attachments = saved
                } else {
                    attachments = try await saveRoot(pending, owner: session.user.id)
                }
                guard supabase.auth.currentSession?.user.id == session.user.id,
                      pendingEntries.contains(where: { $0.id == pending.id }) else { continue }

                if let target = pending.collectionId {
                    if pending.savedAttachments == nil {
                        pending.savedAttachments = attachments
                        pending.authorUserId = session.user.id
                        pending.attempts = 0
                        try outbox.persist(pending)
                        pendingEntries = pendingEntries.map { $0.id == pending.id ? pending : $0 }
                    }
                    do {
                        try await collectionRepository.addEntryToCollection(entryId: pending.id, collectionId: target)
                    } catch where Self.isDuplicateKey(error) {
                        // An earlier filing may have succeeded before its reply was lost.
                        guard try await collectionRepository.getCollectionIdForEntry(entryId: pending.id) == target else { throw error }
                    }
                }
                guard supabase.auth.currentSession?.user.id == session.user.id else { return }
                try finishRoot(pending, owner: session.user.id, attachments: attachments, filedCollectionId: pending.collectionId)
            } catch {
                guard let owner = supabase.auth.currentSession?.user.id,
                      pending.authorUserId == nil || pending.authorUserId == owner,
                      !Task.isCancelled, !(error is CancellationError),
                      (error as? URLError)?.code != .cancelled else { return }
                // A discard can finish while the request is in flight.
                guard pendingEntries.contains(where: { $0.id == pending.id }) else { continue }
                if pending.savedAttachments != nil && error is CocoaError {
                    // A local checkpoint or cleanup failed. Keep its durable intent.
                    errorMessage = error.localizedDescription
                    scheduleOutboxRetry(owner: owner)
                    return
                }
                if !Self.isTransientOutboxError(error) {
                    var updated = pending
                    updated.attempts += 1
                    updated.failed = updated.savedAttachments != nil || error is OutboxPhotoError || updated.attempts >= 3
                    do { try outbox.persist(updated) } catch { errorMessage = error.localizedDescription }
                    pendingEntries = pendingEntries.map { $0.id == updated.id ? updated : $0 }
                    if updated.failed {
                        retryDelay = 1
                        continue
                    }
                }
                scheduleOutboxRetry(owner: owner)
                return
            }
        }
    }

    private static func rootContent(_ pending: PendingEntry) -> (String, EntryAttachment?) {
        // An explicitly staged link (composer chip) takes precedence
        // and leaves the text untouched; otherwise fall back to
        // detecting a typed URL in the text, as before.
        let cleanedContent: String
        let link: EntryAttachment?
        if let stagedURL = pending.linkURL {
            cleanedContent = pending.content
            link = EntryAttachment(
                type: "link",
                url: stagedURL,
                title: nil,
                favicon_url: nil,
                image_url: nil
            )
        } else {
            (cleanedContent, link) = Self.extractFirstLink(from: pending.content)
        }
        return (cleanedContent, link)
    }

    private func orderedAttachments(_ attachments: [EntryAttachment], for pending: PendingEntry) -> [EntryAttachment] {
        guard let order = pending.attachmentOrder, !order.isEmpty else { return attachments }
        let photoIDs = pending.imageFilenames.map { UUID(uuidString: String($0.dropLast(4))) }
        let ids = photoIDs + (pending.files ?? []).map { Optional($0.id) }
        let byID = Dictionary(uniqueKeysWithValues: zip(ids, attachments).compactMap { id, attachment in
            id.map { ($0, attachment) }
        })
        let assigned = Set(order)
        let ordered = order.compactMap { byID[$0] }
        let unassigned = attachments.enumerated().filter { index, _ in
            index >= ids.count || ids[index].map { !assigned.contains($0) } != false
        }.map(\.element)
        return ordered + unassigned
    }

    private func uploadAttachments(_ pending: PendingEntry, owner: UUID) async throws -> [EntryAttachment] {
        var attachments: [EntryAttachment] = []
        let imagePayloads = try outbox.loadImageDatas(for: pending)
        if !imagePayloads.isEmpty {
            // Staged bytes ARE the upload payload — no second
            // decode/encode generation at flush time.
            let uploaded = try await attachmentStorage.uploadImageData(
                imagePayloads, entryId: pending.id, userId: owner, privateMedia: pending.discussion != nil
            )
            // Seed the shared image cache so the promoted row renders
            // the uploaded object keys straight from memory.
            // Decode happens off-main; the swap waits for it.
            for (payload, attachment) in zip(imagePayloads, uploaded) {
                if let object = attachmentStorage.imageObject(attachment.url) {
                    let decoded = await Task.detached(priority: .userInitiated) {
                        ImageDecode.downsampled(payload)
                    }.value
                    if let decoded, attachmentStorage.imageObject(attachment.url) == object {
                        ImageCache.insert(decoded, for: object.cacheURL)
                    }
                }
            }
            attachments += uploaded
        }
        // Paths derive from each file's id, so a retry after any later
        // failure lands on the same objects.
        var fileAttachments: [EntryAttachment] = []
        for file in pending.files ?? [] {
            let fileURL = outbox.fileURL(for: file.localFilename)
            guard FileManager.default.fileExists(atPath: fileURL.path) else {
                // Not a connectivity problem, so it counts against the
                // entry rather than stalling the whole outbox.
                throw CocoaError(.fileNoSuchFile)
            }
            fileAttachments.append(try await attachmentStorage.uploadFile(
                file,
                fileURL: fileURL,
                thumbnailURL: file.thumbnailFilename.map { outbox.fileURL(for: $0) },
                userId: owner, privateMedia: pending.discussion != nil
            ))
        }
        attachments += fileAttachments
        return orderedAttachments(attachments, for: pending)
    }

    private func saveRoot(_ pending: PendingEntry, owner: UUID) async throws -> [EntryAttachment] {
        let (content, link) = Self.rootContent(pending)
        var attachments = try await uploadAttachments(pending, owner: owner)
        if let link {
            attachments.append(link)
        }

        do {
            try await repository.insertEntry(
                id: pending.id,
                owner: owner,
                content: content,
                attachments: attachments.isEmpty ? nil : attachments
            )
        } catch where Self.isDuplicateKey(error) {
            // A previous attempt landed before we could confirm it —
            // the client-generated id makes this safely idempotent.
        }

        return attachments
    }

    private func finishRoot(_ pending: PendingEntry, owner: UUID, attachments: [EntryAttachment], filedCollectionId: UUID?) throws {
        try outbox.removeRecord(pending)
        let (content, link) = Self.rootContent(pending)
        // Source enrichment is background work owned by creation, never
        // by rendering. It starts after the row is already persisted
        // and never blocks promotion below.
        if let link {
            let allAttachments = attachments
            let entryId = pending.id
            let authorId = owner
            if let xRef = SourceClassifier.xPostRef(from: link.url) {
                // A recognized rich source resolves natively instead of
                // being scraped as a generic page.
                Task {
                    await self.enrichXPost(
                        entryId: entryId,
                        ref: xRef,
                        attachment: link,
                        existingAttachments: allAttachments,
                        userId: authorId
                    )
                }
            } else if link.title == nil {
                Task {
                    guard self.supabase.auth.currentSession?.user.id == owner else { return }
                    await self.enrichLinkMetadata(
                        entryId: entryId,
                        attachment: link,
                        existingAttachments: allAttachments
                    )
                }
            }
        }

        // Promote atomically: hand the persisted form to the warm
        // scopes and drop the pending form in the same run-loop tick.
        // Same id ⇒ SwiftUI keeps the row's identity ⇒ no blink, no
        // scroll shift.
        let info = filedCollectionId.flatMap { collectionInfoResolver?($0) }
        let promoted = Entry(
            id: pending.id,
            user_id: owner,
            parent_id: nil,
            root_id: nil,
            depth: 0,
            content: content,
            created_at: pending.createdAt,
            pinned_at: nil,
            isContentHidden: false,
            comment_count: nil,
            resurface_count: 0,
            fire_count: 0,
            attachments: attachments.isEmpty ? nil : attachments,
            collection_id: filedCollectionId,
            collection_name: info?.name,
            collection_parent_id: info?.parentId,
            collection_parent_name: info?.parentName
        )
        adoptUploadedFiles(of: pending, attachments: promoted.fileAttachments)
        outbox.removePayloads(pending)
        pendingEntries.removeAll { $0.id == pending.id }
        retryDelay = 1
        onEntryPromoted?(promoted)
    }

    private static func isTransientOutboxError(_ error: Error) -> Bool {
        if let network = error as? URLError {
            switch network.code {
            case .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
                 .networkConnectionLost, .notConnectedToInternet, .dataNotAllowed:
                return true
            default:
                return false
            }
        }
        if let http = error as? HTTPError {
            return EntryRepository.isRetryableStatus(http.response.statusCode)
        }
        if let storage = error as? StorageError, let status = Int(storage.statusCode ?? "") {
            return EntryRepository.isRetryableStatus(status)
        }
        let fileUpload = error as NSError
        return fileUpload.domain == "AttachmentStorage" && EntryRepository.isRetryableStatus(fileUpload.code)
    }

    private func resetOutboxRetry() {
        outboxRetry?.cancel()
        outboxRetry = nil
        retryDelay = 1
    }

    private func scheduleOutboxRetry(owner: UUID) {
        guard pathMonitor.currentPath.status == .satisfied else { return }
        let delay = retryDelay * Double.random(in: 0.8...1)
        retryDelay = min(30, retryDelay * 2)
        outboxRetry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.outboxRetry = nil
            guard self.supabase.auth.currentSession?.user.id == owner else { return }
            await self.flushOutbox()
        }
    }

    /// The author already has these bytes, so a promoted card opens instantly and
    /// offline: originals move into the file cache, and thumbnails seed the image
    /// cache under their stable object keys.
    private func adoptUploadedFiles(of pending: PendingEntry, attachments: [EntryAttachment]) {
        for file in pending.files ?? [] {
            guard let owner = pending.authorUserId else { continue }
            let path = AttachmentStorage.filePath(fileId: file.id, name: file.name, userId: owner)
            guard let metadata = attachments.first(where: { $0.file?.path == path })?.file else { continue }
            try? FileCache.shared.adopt(
                outbox.fileURL(for: file.localFilename),
                path: metadata.path,
                name: file.name
            )
            if let thumbnail = file.thumbnailFilename,
               let object = metadata.thumb_url.flatMap(attachmentStorage.imageObject),
               let image = UIImage(contentsOfFile: outbox.fileURL(for: thumbnail).path) {
                ImageCache.insert(image, for: object.cacheURL)
            }
        }
    }

    /// Clears the failure state and tries again (user tapped "Try again").
    func retryPending(id: UUID) {
        guard var pending = pendingEntries.first(where: { $0.id == id }) else { return }
        pending.attempts = 0
        pending.failed = false
        do {
            try outbox.persist(pending)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        pendingEntries = pendingEntries.map { $0.id == id ? pending : $0 }
        resetOutboxRetry()
        kickFlush()
    }

    func keepPendingInAll(id: UUID) {
        guard let pending = pendingEntries.first(where: { $0.id == id && $0.failed }),
              let saved = pending.savedAttachments, let owner = pending.authorUserId,
              owner == supabase.auth.currentSession?.user.id else { return }
        do {
            try finishRoot(pending, owner: owner, attachments: saved, filedCollectionId: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Removes a queued entry entirely (user tapped "Discard").
    func discardPending(id: UUID) {
        guard let pending = pendingEntries.first(where: { $0.id == id }), pending.savedAttachments == nil else { return }
        outbox.remove(pending)
        pendingEntries.removeAll { $0.id == id }
    }

    private static func isDuplicateKey(_ error: Error) -> Bool {
        (error as? PostgrestError)?.code == "23505"
    }

    static func extractFirstLink(from text: String) -> (content: String, attachment: EntryAttachment?) {
        let linkText = Markup.plainText(text)
        let range = NSRange(linkText.startIndex..., in: linkText)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue),
              let url = detector.matches(in: linkText, range: range).compactMap({ $0.url?.webDestination }).first
        else { return (text, nil) }

        let attachment = EntryAttachment(
            type: "link",
            url: url.absoluteString,
            title: nil,
            favicon_url: nil,
            image_url: nil
        )

        return (text, attachment)
    }

    private func enrichLinkMetadata(
        entryId: UUID,
        attachment: EntryAttachment,
        existingAttachments: [EntryAttachment]
    ) async {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id,
              let url = URL(string: attachment.url)?.automaticPreviewURL else { return }

        // Run title fetch and og:image extraction concurrently.
        // Title is required to proceed. Image is strictly best-effort and never blocks title persistence.
        async let fetchedTitle = fetchPageTitle(url: url)
        async let fetchedImageURL = fetchOGImageURL(url: url)

        let (title, imageURL) = await (fetchedTitle, fetchedImageURL)

        guard let title, owner == supabase.auth.currentSession?.user.id else { return }

        let enriched = EntryAttachment(
            type: attachment.type,
            url: attachment.url,
            title: title,
            favicon_url: attachment.favicon_url,
            image_url: imageURL
        )

        await persistEnrichedAttachment(
            entryId: entryId,
            enriched: enriched,
            existingAttachments: existingAttachments
        )
    }

    /// Writes an enriched link attachment back and patches the rendered row in
    /// place. Never reloads: the entry keeps its id, its position and its
    /// scroll offset — the card simply becomes richer where it already sits.
    ///
    /// Replaces only the link element, matched by url, so image attachments on
    /// the same entry survive enrichment.
    @discardableResult
    private func persistEnrichedAttachment(
        entryId: UUID,
        enriched: EntryAttachment,
        existingAttachments: [EntryAttachment]
    ) async -> Bool {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id else { return false }
        let updated = existingAttachments.map { existing in
            (existing.attachmentType == .link && existing.url == enriched.url) ? enriched : existing
        }

        do {
            try await repository.updateAttachments(entryId: entryId, attachments: updated)
            guard supabase.auth.currentSession?.user.id == owner else { return false }
            // Patch only this entry across warm scopes — never a reload.
            if let current = entryResolver?(entryId) {
                onEntryChanged?(current.withAttachments(updated))
            } else {
                // Nothing warm renders it (an older entry the retry drain
                // caught up with). Cached read surfaces just need to know
                // their copy is behind.
                onCommentContentChanged?()
            }
            return true
        } catch {
            // Silently ignore — entry keeps its current compact presentation.
            return false
        }
    }

    // MARK: - X post enrichment

    /// Resolves a saved X post through the Edge Function and folds the result
    /// into the entry's existing link attachment.
    ///
    /// The outcome determines what survives relaunch:
    ///   - resolved     → persisted once and rendered as a native card. Nothing
    ///                    ever looks the post up again.
    ///   - unavailable  → the verdict itself is persisted, which is what stops
    ///                    Kebab from re-asking X about a deleted or protected
    ///                    post on every launch. The entry keeps its generic
    ///                    link card.
    ///   - deferred     → keep the generic link and the next eligible time.
    ///   - retryable    → nothing is written; the source stays unresolved and
    ///                    `XEnrichmentQueue` allows a small, bounded number of
    ///                    later attempts.
    private func enrichXPost(
        entryId: UUID,
        ref: SourceClassifier.XPostRef,
        attachment: EntryAttachment,
        existingAttachments: [EntryAttachment],
        userId: UUID
    ) async {
        guard currentUserId == userId, supabase.auth.currentSession?.user.id == userId else { return }
        let outcome = await xPosts.resolve(postID: ref.postID)
        guard supabase.auth.currentSession?.user.id == userId else { return }
        switch outcome {
        case let .resolved(post):
            let enriched = attachment.enrichedWithXPost(post)
            if await persistEnrichedAttachment(
                entryId: entryId,
                enriched: enriched,
                existingAttachments: existingAttachments
            ) {
                XEnrichmentQueue.remove(entryId: entryId, userId: userId)
            } else {
                // The lookup succeeded but the write didn't — worth one more
                // pass rather than throwing away a paid X read.
                XEnrichmentQueue.recordAttempt(
                    entryId: entryId,
                    postID: ref.postID,
                    sourceURL: attachment.url,
                    userId: userId
                )
            }

        case let .unavailable(reason):
            await persistEnrichedAttachment(
                entryId: entryId,
                enriched: attachment.markedSourceUnavailable(reason: reason),
                existingAttachments: existingAttachments
            )
            XEnrichmentQueue.remove(entryId: entryId, userId: userId)

        case let .deferred(until):
            XEnrichmentQueue.deferLookup(entryId: entryId, postID: ref.postID, sourceURL: attachment.url, userId: userId, until: until)
            if !enrichmentDrains.contains(userId) { scheduleDeferredEnrichments(for: userId) }

        case .retryable:
            XEnrichmentQueue.recordAttempt(
                entryId: entryId,
                postID: ref.postID,
                sourceURL: attachment.url,
                userId: userId
            )
        }
    }

    /// Wake for the earliest persisted deadline, including an overdue one on launch.
    private func scheduleDeferredEnrichments(for userId: UUID) {
        enrichmentWake?.cancel()
        enrichmentWake = nil
        guard let next = XEnrichmentQueue.load(userId: userId).compactMap(\.retryAt).min() else { return }
        enrichmentWake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self, self.currentUserId == userId else { return }
            self.enrichmentWake = nil
            await self.drainXEnrichments(deferredOnly: true)
        }
    }

    /// Retries the small set of X lookups that failed transiently, on the same
    /// connectivity signal that drains the outbox.
    ///
    /// Almost always a no-op: the queue is empty unless a save happened while
    /// the lookup couldn't succeed, and every item is dropped after
    /// `XEnrichmentQueue.maxAttempts`. Resolved sources are never in here, so
    /// this can't become a refresh loop.
    func drainXEnrichments(deferredOnly: Bool = false) async {
        guard let userId = currentUserId, userId == supabase.auth.currentSession?.user.id else { return }
        let queued = XEnrichmentQueue.load(userId: userId)
        guard !queued.isEmpty, enrichmentDrains.insert(userId).inserted else { return }

        defer {
            enrichmentDrains.remove(userId)
            if currentUserId == userId { scheduleDeferredEnrichments(for: userId) }
        }

        for item in queued {
            if let retryAt = item.retryAt {
                if retryAt > Date() { continue }
            } else if deferredOnly {
                continue
            }
            guard supabase.auth.currentSession?.user.id == userId else { return }
            // The entry must exist locally or server-side before its
            // attachments can be patched. A miss (deleted meanwhile) drops the
            // item without spending an X read.
            var entry = entryResolver?(item.id)
            if entry == nil {
                do {
                    entry = try await repository.fetchEntry(id: item.id)
                } catch {
                    // An offline read is inconclusive. Preserve the saved retry.
                    if item.retryAt != nil, supabase.auth.currentSession?.user.id == userId {
                        XEnrichmentQueue.deferLookup(entryId: item.id, postID: item.postID, sourceURL: item.sourceURL,
                            userId: userId, until: Date().addingTimeInterval(60))
                    }
                    continue
                }
                guard supabase.auth.currentSession?.user.id == userId else { return }
            }
            guard let entry,
                  let attachments = entry.attachments,
                  let link = attachments.first(where: {
                      $0.attachmentType == .link && $0.url == item.sourceURL
                  })
            else {
                XEnrichmentQueue.remove(entryId: item.id, userId: userId)
                continue
            }

            // Another pass (or another device) already settled this source.
            guard !link.isSourceSettled else {
                XEnrichmentQueue.remove(entryId: item.id, userId: userId)
                continue
            }

            await enrichXPost(
                entryId: item.id,
                ref: SourceClassifier.XPostRef(postID: item.postID, username: nil),
                attachment: link,
                existingAttachments: attachments,
                userId: userId
            )
        }
    }

    // MARK: - Metadata fetch helpers

    private func fetchPageTitle(url: URL) async -> String? {
        do {
            let provider = LPMetadataProvider()
            provider.timeout = 10
            let metadata = try await provider.startFetchingMetadata(for: url)
            let title = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (title?.isEmpty == false) ? title : nil
        } catch {
            return nil
        }
    }

    /// Fetches page HTML and extracts the og:image or twitter:image URL.
    /// Returns nil on any network failure, parse failure, or timeout — never throws.
    private func fetchOGImageURL(url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode) else { return nil }
            var data = Data()
            for try await byte in bytes {
                if data.count >= 512 * 1024 { break }
                data.append(byte)
            }
            let html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1)
                ?? ""
            return extractOGImageURL(from: html, pageURL: url)
        } catch {
            return nil
        }
    }

    /// Scans HTML for the first <meta> tag that contains og:image (preferred) or
    /// twitter:image (fallback) and returns the resolved content attribute value.
    private func extractOGImageURL(from html: String, pageURL: URL) -> String? {
        var ogRaw: String? = nil
        var twitterRaw: String? = nil
        var searchStart = html.startIndex

        while let metaOpen = html.range(of: "<meta", options: .caseInsensitive, range: searchStart..<html.endIndex) {
            guard let tagClose = html.range(of: ">", range: metaOpen.upperBound..<html.endIndex) else {
                searchStart = metaOpen.upperBound
                continue
            }
            let tag = String(html[metaOpen.lowerBound..<tagClose.upperBound])

            if ogRaw == nil, tag.range(of: "og:image", options: .caseInsensitive) != nil {
                ogRaw = extractMetaContentValue(from: tag)
            } else if twitterRaw == nil, tag.range(of: "twitter:image", options: .caseInsensitive) != nil {
                twitterRaw = extractMetaContentValue(from: tag)
            }

            if ogRaw != nil && twitterRaw != nil { break }
            searchStart = tagClose.upperBound
        }

        guard let raw = ogRaw ?? twitterRaw else { return nil }
        return resolvedImageURL(raw, relativeTo: pageURL)
    }

    /// Extracts the value of the content="..." or content='...' attribute from a meta tag string.
    private func extractMetaContentValue(from tag: String) -> String? {
        for quote in ["\"", "'"] {
            let prefix = "content=\(quote)"
            let pattern = "\(prefix)([^\(quote)]*)\(quote)"
            if let range = tag.range(of: pattern, options: .regularExpression) {
                let value = String(String(tag[range]).dropFirst(prefix.count).dropLast(1))
                if !value.isEmpty { return value }
            }
        }
        return nil
    }

    /// Resolves a raw og:image string against the source page URL.
    /// Handles absolute URLs, protocol-relative URLs, root-relative paths, and relative paths.
    /// Returns nil for data URIs and unresolvable inputs.
    private func resolvedImageURL(_ raw: String, relativeTo pageURL: URL) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard !trimmed.lowercased().hasPrefix("data:") else { return nil }

        // Protocol-relative: //cdn.example.com/img.jpg
        if trimmed.hasPrefix("//") {
            let scheme = pageURL.scheme ?? "https"
            return resolvedImageURL("\(scheme):\(trimmed)", relativeTo: pageURL)
        }

        // Already absolute with a scheme
        if let url = URL(string: trimmed), url.scheme != nil {
            return url.webDestination?.absoluteString
        }

        // Relative path — resolve against the page URL
        return URL(string: trimmed, relativeTo: pageURL)?.absoluteURL.webDestination?.absoluteString
    }

    /// Deletes on the backend, designed to succeed overwhelmingly often:
    /// transport failures get brief in-place retries before the caller's
    /// failure path (restore + transient notice) ever runs. No feed reload —
    /// warm scope stores are told through `onEntryDeleted`.
    ///
    /// Descendants are NOT deleted here one by one. `entries.parent_id` is
    /// `ON DELETE CASCADE`, so this single statement removes the whole
    /// subtree atomically at any depth; the client's local subtree walks are
    /// there to render the surviving geometry immediately, never to carry the
    /// integrity guarantee.
    @discardableResult
    func deleteEntry(id: UUID) async -> Bool {
        errorMessage = nil
        // Local truth changes before the round trip, not after it.
        onEntryDeleteRequested?(id)
        // Storage bytes are NOT covered by the parent_id cascade, and the rows
        // that name them vanish the instant the DELETE lands — so read the
        // doomed subtree's stored attachments first. Read-only and optional: if
        // this fails, the delete still proceeds and we simply skip cleanup.
        let doomedAttachments = (try? await repository.storedAttachmentsInSubtree(of: id)) ?? []
        for attempt in 0..<3 {
            do {
                try await repository.deleteEntry(id: id)
                onEntryDeleted?(id)
                // The database has confirmed the content is gone — only now may
                // the bytes go. Detached and best-effort: the visible deletion
                // never waits on the bucket, and a Storage failure can never
                // resurrect content the database has already dropped.
                if !doomedAttachments.isEmpty {
                    Task { await self.attachmentStorage.removeObjects(for: doomedAttachments) }
                }
                return true
            } catch let error as URLError {
                // Offline / transport: retry quietly, then give up.
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    continue
                }
                errorMessage = error.localizedDescription
            } catch {
                // Server rejection: retrying won't change the answer.
                errorMessage = error.localizedDescription
                onEntryDeleteFailed?(id)
                return false
            }
        }
        onEntryDeleteFailed?(id)
        return false
    }

    private func enqueue(_ change: EntryMutationQueue.Change, entry: Entry) -> Task<Bool, Never> {
        let owner = supabase.auth.currentSession?.user.id
        let base = resolvedEntry(entry)
        return entryWrites.enqueue(change, for: base) {
            guard let owner, self.supabase.auth.currentSession?.user.id == owner else { return false }
            do {
                switch change {
                case let .content(text):
                    try await self.repository.updateEntryContent(id: base.id, content: text)
                    if base.parent_id != nil, self.supabase.auth.currentSession?.user.id == owner {
                        self.onCommentContentChanged?()
                    }
                case .fire: try await self.repository.fireEntry(id: base.id)
                case .resurface: try await self.repository.resurfaceEntry(id: base.id)
                }
                return true
            } catch {
                if self.supabase.auth.currentSession?.user.id == owner { self.errorMessage = error.localizedDescription }
                return false
            }
        } publish: { update in
            guard self.supabase.auth.currentSession?.user.id == owner else { return }
            let row = update.applying(to: self.resolvedEntry(base))
            if case .resurface = change {
                self.onEntryChanged?(row)
            } else {
                self.publishInPlacePatch(row)
            }
        }
    }

    private func resolvedEntry(_ fallback: Entry) -> Entry {
        entryResolver?(fallback.id) ?? coldEntryResolver?(fallback.id) ?? fallback
    }

    func updateEntryContent(entry: Entry, content: String) -> Task<Bool, Never> {
        guard entry.share_context_id != nil else { return enqueue(.content(content), entry: entry) }
        return Task {
            guard let multiplayer, entry.user_id == currentUserId else { return false }
            errorMessage = nil
            let mutationID = UUID()
            do {
                _ = try await retrySharedMutation { try await multiplayer.edit(entry, content: content, mutationID: mutationID) }
                await refreshSharedEntry(entry.id)
                return true
            } catch {
                let code = (error as? PostgrestError)?.code
                errorMessage = code == "PT409" || code == "40001"
                    ? "This entry changed. Your draft is still here. Reopen the latest entry before editing again."
                    : "Couldn’t save the shared edit. Your draft is still here."
                await refreshSharedEntry(entry.id)
                return false
            }
        }
    }

    func refreshSharedEntry(_ id: UUID, inPlace: Bool = false, fromRealtime: Bool = false) async {
        guard let owner = currentUserId, let row = await fetchEntry(id: id),
              row.share_context_id != nil, owner == supabase.auth.currentSession?.user.id else { return }
        if fromRealtime, row.parent_id != nil {
            let root = row.root_id ?? row.id
            let revision = readableThreadRevision(rootId: root)
            guard revision != nil else { return }
            await threadReactions?.prepare([row])
            guard !Task.isCancelled, owner == supabase.auth.currentSession?.user.id,
                  threadGeneration == LocalStore.writeGeneration,
                  revision == readableThreadRevision(rootId: root) else { return }
        }
        publishSharedEntry(row, inPlace: inPlace, fromRealtime: fromRealtime)
    }

    private func publishSharedEntry(_ fetched: Entry, inPlace: Bool = true, fromRealtime: Bool = false) {
        let current = resolvedEntry(fetched)
        guard fetched.revision >= (sharedRevisions[fetched.id] ?? 0), fetched.revision >= current.revision else { return }
        var row = current.mergingContentRead(fetched)
        if let snapshot = sharedChecklist?.snapshot(for: row) { row = snapshot.merging(into: row) }
        if fromRealtime, sharedRevisions[row.id] != row.revision, let rootID = row.root_id, row.parent_id != nil {
            // A fetch that started before the authorized reply patch can no
            // longer replace it with an older snapshot.
            threadStates[rootID, default: ThreadState()].revision += 1
            if let complete = loadedThreads[rootID], let owner = currentUserId {
                retainThread(FocusedThread.mergingReply(row, into: complete.comments, rootID: rootID),
                             root: rootID, owner: owner)
            }
        }
        sharedRevisions[row.id] = row.revision
        if row.parent_id == nil {
            if inPlace { publishInPlacePatch(row) }
            else { onEntryChanged?(row) }
        }
        sharedEntryChanged.send(row)
    }

    func deleteRoot(_ entry: Entry) async -> RootDeletionDisposition? {
        guard entry.parent_id == nil, let owner = currentUserId, owner == entry.user_id,
              !entry.isTombstone else { return nil }
        if entry.share_context_id != nil {
            return await deleteSharedEntry(entry) ? .tombstone : nil
        }

        let mutationID = UUID()
        let current = (try? await repository.fetchEntry(id: entry.id)) ?? entry
        guard currentUserId == owner else { return nil }
        do {
            let disposition = try await retrySharedMutation {
                try await repository.deletePrivateRoot(id: entry.id, mutationID: mutationID)
            }
            guard currentUserId == owner else { return nil }
            switch disposition {
            case .removed:
                noteEntriesDeleted([entry.id])
                onEntryDeleteRequested?(entry.id)
                onEntryDeleted?(entry.id)
            case .tombstone:
                if let row = try? await repository.fetchEntry(id: entry.id), row.isTombstone,
                   currentUserId == owner {
                    let tombstone = row.withCollection(id: entry.collection_id, name: entry.collection_name,
                                                       parentId: entry.collection_parent_id,
                                                       parentName: entry.collection_parent_name)
                    publishSharedEntry(tombstone)
                } else {
                    let tombstone = current.privateRootTombstone().withCollection(
                        id: entry.collection_id, name: entry.collection_name,
                        parentId: entry.collection_parent_id, parentName: entry.collection_parent_name
                    )
                    if currentUserId == owner { publishSharedEntry(tombstone) }
                }
            }
            let media = (current.attachments ?? []).filter { [.image, .file].contains($0.attachmentType) }
            if !media.isEmpty { Task { await self.attachmentStorage.removeObjects(for: media) } }
            return disposition
        } catch {
            return nil
        }
    }

    func deleteSharedEntry(_ entry: Entry) async -> Bool {
        guard let multiplayer, entry.user_id == currentUserId, entry.share_context_id != nil else { return false }
        let mutationID = UUID()
        do {
            _ = try await retrySharedMutation { try await multiplayer.delete(entry, mutationID: mutationID) }
            await refreshSharedEntry(entry.id)
            await attachmentStorage.removeObjects(for: entry.attachments ?? [])
            return true
        } catch {
            await refreshSharedEntry(entry.id)
            return false
        }
    }

    private func retrySharedMutation<T>(_ send: () async throws -> T) async throws -> T {
        do { return try await send() }
        catch where (error as NSError).domain == NSURLErrorDomain { return try await send() }
    }

    @discardableResult
    func toggleChecklistItem(entry: Entry, lineIndex: Int) -> Task<Bool, Never> {
        if entry.share_context_id != nil {
            sharedChecklist?.toggle(entry, lineIndex: lineIndex)
            return Task { true }
        }
        guard entry.user_id == currentUserId, !entry.isTombstone, !entry.isContentHidden else { return Task { false } }
        let base = resolvedEntry(entry)
        let current = entryWrites.pendingContent(for: base) ?? base.content
        let content = Checklist.toggling(current, lineIndex: lineIndex)
        guard content != current else { return Task { true } }
        return updateEntryContent(entry: base, content: content)
    }

    /// Toggles `is_content_hidden` with an immediate optimistic patch that
    /// fans out to every warm scope store; persists behind and rolls back on
    /// a genuine backend failure. No feed reload. Comments live in detail
    /// thread state — their hosts patch locally and use the returned Bool to
    /// keep or roll back that state.
    @discardableResult
    func toggleEntryHidden(id: UUID, currentValue: Bool) async -> Bool {
        let warm = entryResolver?(id)
        let cold = warm == nil ? coldEntryResolver?(id) : nil
        if let warm {
            onEntryChanged?(warm.withIsContentHidden(!currentValue))
        } else if let cold {
            onColdEntryChanged?(cold.withIsContentHidden(!currentValue))
        }
        do {
            try await supabase
                .from("entries")
                .update(["is_content_hidden": !currentValue])
                .eq("id", value: id)
                .execute()
            if warm == nil {
                onCommentContentChanged?()
            }
            return true
        } catch {
            if let warm {
                onEntryChanged?(warm.withIsContentHidden(currentValue))
            } else if let cold {
                onColdEntryChanged?(cold.withIsContentHidden(currentValue))
            }
            return false
        }
    }

    func resurfaceEntry(entry: Entry) -> Task<Bool, Never> {
        guard entry.parent_id == nil, !entry.isPending, !entry.isTombstone,
              entry.pinned_at == nil || entry.share_context_id != nil else { return Task { false } }
        if let resurfaces {
            let queued = resurfaces.enqueue(entry)
            // The durable worker reconciles ordering after server acceptance.
            return Task { queued }
        }
        return enqueue(.resurface, entry: entry)
    }

    @discardableResult
    func fireEntry(entry: Entry) -> Task<Bool, Never> {
        guard entry.parent_id == nil else { return Task { false } }
        return enqueue(.fire, entry: entry)
    }

    /// Fetches one entry from the server. Used only by the reminder deep
    /// link, when the target isn't in any warm scope or the corpus mirror.
    func fetchEntry(id: UUID) async -> Entry? {
        try? await repository.fetchEntry(id: id)
    }

    func authorizedEntry(id: UUID) async throws -> Entry? {
        try await repository.fetchEntry(id: id)
    }

    func prepareSearchThread(root: Entry, focus: Entry) async -> LocalThread {
        let cached = localThread(rootId: root.id)
        var comments = cached.comments
        if focus.parent_id != nil {
            comments.removeAll { $0.id == focus.id }
            comments.append(focus)
        }
        await threadReactions?.prepare([root] + comments)
        return LocalThread(root: root, comments: comments, data: ThreadData(entries: comments))
    }

    func markdownExport(entryID: UUID) async throws -> EntryMarkdownExport? {
        guard let viewer = currentUserId, viewer == supabase.auth.currentSession?.user.id,
              let root = try await repository.fetchEntry(id: entryID),
              root.user_id == viewer, root.parent_id == nil, !root.isTombstone, !root.isContentHidden else { return nil }

        async let replies = repository.fetchComments(rootId: entryID)
        async let participantList = root.share_context_id == nil ? nil : multiplayer?.participants(for: entryID)
        let collectionID = try await collectionRepository.getCollectionIdForEntry(entryId: entryID)
        let collections = collectionID == nil ? [] : try await collectionRepository.getMyCollections()
        let collection = collections.first { $0.id == collectionID }
        let parent = collections.first { $0.id == collection?.parentId }
        let context = collection.map { CollectionDisplayInfo(name: $0.name, parentId: parent?.id, parentName: parent?.name) }
        let (comments, people) = try await (replies, participantList)
        let confirmed = try await repository.fetchEntry(id: entryID)
        guard !Task.isCancelled, currentUserId == viewer, supabase.auth.currentSession?.user.id == viewer,
              let confirmed, confirmed.id == entryID, confirmed.user_id == viewer, confirmed.parent_id == nil,
              !confirmed.isContentHidden, !confirmed.isTombstone, !isEntryDeleted(entryID),
              confirmed.share_context_id == root.share_context_id else { return nil }

        return EntryMarkdownExport.make(root: confirmed, replies: comments, viewer: viewer,
                                        collection: context, participants: people)
    }

    func queueReply(content: String, parentId: UUID, rootId: UUID, depth: Int, shareContextID: UUID? = nil) -> Bool {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let id = UUID()
        let reply = Entry(
            id: id, user_id: owner, parent_id: parentId, root_id: rootId, depth: depth,
            content: content, created_at: Date(), pinned_at: nil, isContentHidden: false,
            comment_count: nil, resurface_count: 0, fire_count: 0, attachments: nil,
            collection_id: nil, collection_name: nil, collection_parent_id: nil, collection_parent_name: nil,
            share_context_id: shareContextID, last_mutation_id: shareContextID == nil ? nil : id
        )
        do { try outbox.saveReply(reply) } catch { return false }
        pendingReplies.append(reply)
        deliverReply(reply, initialSend: true)
        return true
    }

    func queueAttachmentReply(content: String, parent: Entry, photos: ComposerPhotoDraft,
                              files: ComposerFileStager, order: [UUID]) -> Bool {
        guard !parent.isTombstone else { return false }
        guard let queued = queueDiscussionWrite(.init(kind: .reply, entry: parent),
                                                content: content, photos: photos, files: files, order: order),
              let reply = pendingAttachmentReply(queued) else { return false }
        pendingReplies.append(reply)
        deliverReply(reply, initialSend: true)
        return true
    }

    func queueAttachmentEdit(entry: Entry, content: String, retained: [EntryAttachment],
                             photos: ComposerPhotoDraft, files: ComposerFileStager, order: [UUID]) -> Bool {
        guard entry.user_id == currentUserId, !entry.isTombstone, pendingEditorUpdate(entry.id) == nil
        else { return false }
        guard queueDiscussionWrite(.init(kind: .edit, entry: entry, retained: retained),
                                   content: content, photos: photos, files: files, order: order) != nil else { return false }
        drainAttachmentEdits()
        return true
    }

    func pendingEditorUpdate(_ entryID: UUID) -> PendingEntry? {
        discussionWrites.first { $0.discussion?.kind == .edit && $0.discussion?.entry.id == entryID }
    }

    func stagedEditorAttachments(_ pending: PendingEntry) -> [EntryAttachment] {
        (pending.discussion?.retained ?? []) + (displayEntry(for: pending).attachments ?? [])
    }

    /// Preserve the exact payload across an uncertain delivery. A confirmed
    /// revision conflict can be retried against the version the author reviewed.
    func retryEditorUpdate(_ pending: PendingEntry, reviewed entry: Entry) -> Bool {
        guard var update = pendingEditorUpdate(entry.id), update.id == pending.id, update.failed,
              update.authorUserId == currentUserId, let write = update.discussion else { return false }
        if update.attempts == 409 {
            guard entry.revision > write.entry.revision, entry.attachments == write.entry.attachments else {
                onAttachmentEditFailure?("The posted attachments changed. Discard the saved edit and start from the latest entry.")
                return false
            }
            update.discussion?.entry = entry
        }
        update.failed = false
        update.attempts = 0
        guard (try? outbox.persist(update)) != nil else { return false }
        discussionWrites = discussionWrites.map { $0.id == update.id ? update : $0 }
        drainAttachmentEdits()
        return true
    }

    func discardEditorUpdate(_ pending: PendingEntry) {
        guard let id = pending.discussion?.entry.id, pendingEditorUpdate(id)?.id == pending.id,
              pending.failed, pending.authorUserId == currentUserId else { return }
        outbox.remove(pending)
        discussionWrites.removeAll { $0.id == pending.id }
    }

    private func queueDiscussionWrite(_ write: PendingDiscussionWrite, content: String, photos: ComposerPhotoDraft,
                                      files: ComposerFileStager, order: [UUID]) -> PendingEntry? {
        guard let owner = currentUserId, owner == supabase.auth.currentSession?.user.id, owner == photos.owner,
              !photos.blocksSend, !files.isStaging else { return nil }
        do {
            let pending = try outbox.enqueue(content: content, images: [], files: files.readyFiles, linkURL: nil,
                collectionId: nil, authorUserId: owner, photoDraft: photos.readyRecord,
                photoScope: photos.scope, discussion: write, attachmentOrder: order)
            discussionWrites.append(pending)
            photos.didEnqueue()
            files.didEnqueue()
            return pending
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    private func pendingAttachmentReply(_ pending: PendingEntry) -> Entry? {
        guard let write = pending.discussion, write.kind == .reply, let owner = pending.authorUserId else { return nil }
        let parent = write.entry
        return Entry(id: pending.id, user_id: owner, parent_id: parent.id, root_id: parent.root_id ?? parent.id,
                     depth: parent.depth + 1, content: pending.content, created_at: pending.createdAt, pinned_at: nil,
                     isContentHidden: false, comment_count: nil, resurface_count: 0, fire_count: 0,
                     attachments: displayEntry(for: pending).attachments, collection_id: nil, collection_name: nil,
                     collection_parent_id: nil, collection_parent_name: nil, share_context_id: parent.share_context_id,
                     last_mutation_id: pending.id)
    }

    private func completeDiscussionWrite(_ pending: PendingEntry, attachments: [EntryAttachment]) throws {
        try outbox.removeRecord(pending)
        adoptUploadedFiles(of: pending, attachments: attachments)
        discussionWrites.removeAll { $0.id == pending.id }
        outbox.removePayloads(pending)
    }

    private func handleDiscussionFailure(_ pending: PendingEntry, error: Error) {
        guard currentUserId == pending.authorUserId, supabase.auth.currentSession?.user.id == pending.authorUserId,
              !(error is CancellationError), (error as? URLError)?.code != .cancelled else { return }
        if Self.isTransientOutboxError(error) || (error as? URLError)?.code == .resourceUnavailable {
            scheduleSharedReplyRetry()
            return
        }
        var failed = pending
        failed.failed = true
        if let postgrest = error as? PostgrestError, ["PT409", "40001"].contains(postgrest.code ?? "") {
            failed.attempts = 409
        }
        do {
            try outbox.persist(failed)
            discussionWrites = discussionWrites.map { $0.id == failed.id ? failed : $0 }
        } catch {
            scheduleSharedReplyRetry()
        }
        if pending.discussion?.kind == .edit {
            onAttachmentEditFailure?("Couldn’t sync the edit. Your changes are saved on this device.")
        }
    }

    private func drainAttachmentEdits() {
        for pending in discussionWrites where pending.discussion?.kind == .edit && !pending.failed {
            guard let write = pending.discussion, let owner = pending.authorUserId,
                  owner == currentUserId, owner == supabase.auth.currentSession?.user.id,
                  sendingEdits.insert(pending.id).inserted else { continue }
            let target = write.entry
            persistThreadChange(rootId: target.root_id) { [self] in
                defer { sendingEdits.remove(pending.id) }
                do {
                    let uploaded = try await uploadAttachments(pending, owner: owner)
                    let attachments = write.retained + uploaded
                    _ = try await repository.saveEditorUpdate(target, content: pending.content, attachments: attachments,
                                                              mutationID: pending.id)
                    guard currentUserId == owner, supabase.auth.currentSession?.user.id == owner else { return }
                    guard let fetched = try await repository.fetchEntry(id: target.id) else {
                        throw URLError(.resourceUnavailable)
                    }
                    guard currentUserId == owner, supabase.auth.currentSession?.user.id == owner else { return }
                    let updated = resolvedEntry(target).mergingContentRead(fetched)
                    try completeDiscussionWrite(pending, attachments: attachments)
                    if updated.share_context_id != nil { publishSharedEntry(updated) }
                    else {
                        publishInPlacePatch(updated)
                        attachmentEditConfirmed.send(updated)
                    }
                    if updated.parent_id != nil { onCommentContentChanged?() }
                    onAttachmentEditSuccess?(updated)
                    let removed = (target.attachments ?? []).filter { old in
                        !attachments.contains(where: { $0.url == old.url })
                    }
                    await attachmentStorage.removeObjects(for: removed)
                } catch {
                    handleDiscussionFailure(pending, error: error)
                }
            }
        }
    }

    func retryReply(_ reply: Entry) {
        if var pending = discussionWrites.first(where: { $0.id == reply.id && $0.failed }) {
            pending.failed = false
            pending.attempts = 0
            guard (try? outbox.persist(pending)) != nil else { return }
            discussionWrites = discussionWrites.map { $0.id == pending.id ? pending : $0 }
        }
        deliverReply(reply, initialSend: false)
    }

    private func deliverReply(_ reply: Entry, initialSend: Bool) {
        guard currentUserId == reply.user_id, supabase.auth.currentSession?.user.id == reply.user_id,
              let parentId = reply.parent_id, let rootId = reply.root_id,
              pendingReplies.contains(where: { $0.id == reply.id }),
              sendingReplyIDs.insert(reply.id).inserted else { return }
        if initialSend { applyCommentCountDelta(rootId: rootId, delta: 1) }

        persistThreadChange(rootId: rootId) { [self] in
            defer { sendingReplyIDs.remove(reply.id) }
            do {
                let session = try await supabase.auth.session
                guard session.user.id == reply.user_id else { return }
                let confirmed: Entry
                let alreadyStored: Bool
                let write = discussionWrites.first { $0.id == reply.id }
                let attachments: [EntryAttachment]?
                if let write { attachments = try await uploadAttachments(write, owner: reply.user_id) }
                else { attachments = nil }
                if let contextID = reply.share_context_id {
                    guard let multiplayer else { return }
                    let savedID = try await retrySharedMutation {
                        try await multiplayer.append(reply, contextID: contextID, parentID: parentId, attachments: attachments)
                    }
                    guard savedID == reply.id else { throw CocoaError(.fileReadCorruptFile) }
                    // An authorized canonical read also prevents a receipt
                    // replay after revocation from putting content back in view.
                    guard let row = try await repository.fetchEntry(id: reply.id),
                          row.user_id == reply.user_id, row.share_context_id == contextID else {
                        throw URLError(.userAuthenticationRequired)
                    }
                    confirmed = row
                    alreadyStored = true
                } else {
                    do {
                        try await repository.insertComment(id: reply.id, userId: reply.user_id,
                                                           parentId: parentId, rootId: rootId,
                                                           depth: reply.depth, content: reply.content, attachments: attachments)
                        if write != nil {
                            guard let stored = try await repository.fetchEntry(id: reply.id) else { throw URLError(.resourceUnavailable) }
                            confirmed = stored
                        } else {
                            confirmed = reply
                        }
                        alreadyStored = false
                    } catch where Self.isDuplicateKey(error) {
                        // Verify a lost acknowledgement against the original payload.
                        guard let row = try await repository.fetchEntry(id: reply.id),
                              row.id == reply.id, row.user_id == reply.user_id, row.root_id == rootId,
                              row.parent_id == parentId, row.depth == reply.depth, row.content == reply.content,
                              attachments == nil || row.attachments == attachments
                        else { throw error }
                        confirmed = row
                        alreadyStored = true
                    }
                }
                guard currentUserId == reply.user_id, supabase.auth.currentSession?.user.id == reply.user_id else { return }
                if let write {
                    try completeDiscussionWrite(write, attachments: confirmed.attachments ?? [])
                } else {
                    try outbox.removeConfirmedReply(reply)
                }
                onReplyConfirmed?(confirmed, alreadyStored)
                pendingReplies.removeAll { $0.id == reply.id }
                if !initialSend && !alreadyStored {
                    applyCommentCountDelta(rootId: rootId, delta: 1)
                }
                replyConfirmed.send(confirmed)
            } catch {
                if initialSend, currentUserId == reply.user_id, supabase.auth.currentSession?.user.id == reply.user_id {
                    applyCommentCountDelta(rootId: rootId, delta: -1)
                }
                if let write = discussionWrites.first(where: { $0.id == reply.id }) {
                    handleDiscussionFailure(write, error: error)
                } else if Self.isTransientOutboxError(error) {
                    scheduleSharedReplyRetry()
                }
                // The submitted text stays on disk until a matching receipt.
            }
        }
    }

    /// Local-first comment counting: the root's counter changes in the same
    /// beat as the optimistic thread mutation, fanned into every warm feed
    /// scope (and the search corpus) — no refetch, no reload, no temporary
    /// disagreement between surfaces. Server revalidation later merges the
    /// identical authoritative value, so there is no double increment and no
    /// flicker.
    func applyCommentCountDelta(rootId: UUID, delta: Int) {
        if let current = entryResolver?(rootId) {
            onEntryChanged?(current.withCommentCount(max(0, (current.comment_count ?? 0) + delta)))
        }
    }

    // MARK: - Collection membership (local-first move)

    /// Patches an entry's collection membership and fans it out to every
    /// warm scope store and the search corpus. Breadcrumb fields resolve
    /// from the local collections model.
    private(set) var pendingMembershipWrites: [UUID: Int] = [:]

    private func applyCollectionMembership(entryId: UUID, collectionId: UUID?) {
        onMembershipChanged?(entryId, collectionId)
        guard let current = entryResolver?(entryId) else { return }
        let info = collectionId.flatMap { collectionInfoResolver?($0) }
        onEntryChanged?(current.withCollection(
            id: collectionId,
            name: info?.name,
            parentId: info?.parentId,
            parentName: info?.parentName
        ))
    }

    /// Local-first collection move: membership changes everywhere immediately
    /// (the entry leaves/joins warm scopes in the same beat), persistence
    /// runs behind. On a genuine failure the pre-move membership is restored.
    /// The server move is remove-then-add — not atomic; a failure between the
    /// two can leave the entry unfiled server-side until the next
    /// revalidation reconciles it (flagged for backend hardening).
    func moveEntry(id: UUID, from oldCollectionId: UUID?, to newCollectionId: UUID?) async -> Bool {
        pendingMembershipWrites[id, default: 0] += 1
        defer {
            if pendingMembershipWrites[id] == 1 { pendingMembershipWrites[id] = nil }
            else { pendingMembershipWrites[id, default: 1] -= 1 }
        }
        let previousCollectionId = entryResolver?(id)?.collection_id ?? oldCollectionId
        applyCollectionMembership(entryId: id, collectionId: newCollectionId)
        do {
            do {
                // Preferred path: one atomic, ownership-checked server move.
                try await collectionRepository.moveEntryToCollection(entryId: id, collectionId: newCollectionId)
            } catch where Self.isMissingFunction(error) {
                // The atomic RPC isn't deployed yet (older backend). Fall back
                // to the legacy remove-then-add so the move still works; the
                // atomic path takes over automatically once the migration
                // (20260818_atomic_move_entry.sql) is applied.
                if let oldCollectionId {
                    try await collectionRepository.removeEntryFromCollection(entryId: id, collectionId: oldCollectionId)
                }
                if let newCollectionId {
                    try await collectionRepository.addEntryToCollection(entryId: id, collectionId: newCollectionId)
                }
            }
            return true
        } catch {
            applyCollectionMembership(entryId: id, collectionId: previousCollectionId)
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// True when PostgREST reports the RPC signature doesn't exist (schema
    /// cache miss, code PGRST202) — i.e. the atomic move function hasn't been
    /// deployed. Any other error is a real failure and must not fall back.
    private static func isMissingFunction(_ error: Error) -> Bool {
        (error as? PostgrestError)?.code == "PGRST202"
    }

    // MARK: - Deleted-entry tombstones

    /// Ids confirmed (or optimistically assumed) deleted this session,
    /// including cascade descendants. A comment screen re-appearing from the
    /// nav stack checks its anchor against this set: deleting an ancestor
    /// cascades away every screen anchored below it, and those screens must
    /// pop instead of rendering ghosts. Retracted if the server rejects the
    /// delete.
    private var tombstonedEntryIds: Set<UUID> = []

    func noteEntriesDeleted(_ ids: Set<UUID>) {
        tombstonedEntryIds.formUnion(ids)
    }

    func retractEntriesDeleted(_ ids: Set<UUID>) {
        tombstonedEntryIds.subtract(ids)
    }

    func isEntryDeleted(_ id: UUID) -> Bool {
        tombstonedEntryIds.contains(id)
    }

    // MARK: - Thread staleness

    private struct ThreadState {
        var pendingWrites = 0
        var revision = 0
    }

    @Published private var threadStates: [UUID: ThreadState] = [:]

    /// A nil revision suspends this thread's refresh until every local write settles.
    func readableThreadRevision(rootId: UUID) -> Int? {
        let state = threadStates[rootId] ?? ThreadState()
        return state.pendingWrites == 0 ? state.revision : nil
    }

    func persistThreadChange(rootId: UUID?, _ write: @escaping @MainActor () async -> Void) {
        if let rootId {
            discardThreadSnapshot(rootId)
            threadStates[rootId, default: ThreadState()].pendingWrites += 1
        }
        Task {
            await write()
            if let rootId {
                var state = threadStates[rootId, default: ThreadState()]
                state.pendingWrites -= 1
                state.revision += 1
                threadStates[rootId] = state
            }
        }
    }

    private struct ThreadRead {
        let id = UUID()
        let revision: Int
        let task: Task<[Entry]?, Never>
    }

    func refreshThread(rootId: UUID, since loadedRevision: Int?, apply: ([Entry], Int) -> Void) async {
        guard let revision = readableThreadRevision(rootId: rootId), revision != loadedRevision,
              let owner = supabase.auth.currentSession?.user.id, owner == currentUserId else { return }
        let started = LatencyDiagnostics.clock.now
        let read: ThreadRead
        if let existing = threadReads[rootId], existing.revision == revision {
            read = existing
        } else {
            threadReads[rootId]?.task.cancel()
            let task = Task { [weak self] () -> [Entry]? in
                guard let self, let entries = try? await repository.fetchComments(rootId: rootId),
                      !Task.isCancelled, owner == supabase.auth.currentSession?.user.id,
                      threadGeneration == LocalStore.writeGeneration,
                      revision == readableThreadRevision(rootId: rootId) else { return nil }
                await threadReactions?.prepare(entries)
                guard !Task.isCancelled, owner == supabase.auth.currentSession?.user.id,
                      threadGeneration == LocalStore.writeGeneration,
                      revision == readableThreadRevision(rootId: rootId) else { return nil }
                let comments = entries.map(checklistEntry)
                retainThread(comments, root: rootId, owner: owner)
                return comments
            }
            read = ThreadRead(revision: revision, task: task)
            threadReads[rootId] = read
        }
        let entries = await read.task.value
        if threadReads[rootId]?.id == read.id { threadReads[rootId] = nil }
        guard let entries, !Task.isCancelled, owner == supabase.auth.currentSession?.user.id,
              threadGeneration == LocalStore.writeGeneration,
              revision == readableThreadRevision(rootId: rootId) else { return }
        LatencyDiagnostics.mark(.coherentThreadApplied, since: started, count: entries.count)
        apply(entries, revision)
    }

    func checklistEntry(_ entry: Entry) -> Entry {
        sharedChecklist?.snapshot(for: entry)?.merging(into: entry) ?? entry
    }
}

// MARK: - Thread data derivation

struct ThreadData {
    private let childrenMap: [UUID: [Entry]]
    private let entryById: [UUID: Entry]
    let totalCount: Int

    init(entries: [Entry]) {
        totalCount = entries.count
        var map: [UUID: [Entry]] = [:]
        for entry in entries {
            guard let parentId = entry.parent_id else { continue }
            map[parentId, default: []].append(entry)
        }
        for key in map.keys {
            map[key]?.sort {
                if $0.created_at != $1.created_at { return $0.created_at < $1.created_at }
                return $0.id.uuidString < $1.id.uuidString
            }
        }
        childrenMap = map
        entryById = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func entry(id: UUID) -> Entry? {
        entryById[id]
    }

    func directChildren(of id: UUID) -> [Entry] {
        childrenMap[id] ?? []
    }

    func subtreeCount(for id: UUID) -> Int {
        var seen: Set<UUID> = [id]
        var pending = (childrenMap[id] ?? []).map(\.id)
        while let child = pending.popLast() {
            guard seen.insert(child).inserted else { continue }
            pending.append(contentsOf: (childrenMap[child] ?? []).map(\.id))
        }
        return seen.count - 1
    }

    /// The comment chain above the given comment, ordered root-ward first
    /// (nearest the root Entry → immediate parent). The root Entry itself is
    /// not part of thread data and is resolved separately by callers.
    ///
    /// `parent_id` is the structural truth — persisted `depth` is never
    /// consulted. The walk is O(depth) over the prebuilt id map, and defends
    /// against malformed local state: a missing parent truncates the chain
    /// (the valid portion still renders), and a visited set makes a corrupt
    /// cycle terminate instead of looping.
    func ancestors(of id: UUID) -> [Entry] {
        guard let entry = entryById[id] else { return [] }
        return ancestors(of: entry)
    }

    func ancestors(of entry: Entry) -> [Entry] {
        var chain: [Entry] = []
        var visited: Set<UUID> = [entry.id]
        var parentId = entry.parent_id
        while let currentId = parentId,
              !visited.contains(currentId),
              let parent = entryById[currentId] {
            chain.append(parent)
            visited.insert(currentId)
            parentId = parent.parent_id
        }
        return chain.reversed()
    }
}
