import Combine
import Foundation
import Observation
import OSLog
import Supabase

/// Canonical address for a reply. Server-authorized receipt IDs remain the
/// only values sent when acknowledging activity.
nonisolated struct ActivityReplyTarget: Hashable, Sendable {
    let rootID: UUID
    let entryID: UUID

    init(rootID: UUID, entryID: UUID) {
        self.rootID = rootID
        self.entryID = entryID
    }

    init?(visible entry: Entry) {
        guard !entry.isTombstone, !entry.isContentHidden, !entry.isPending else { return nil }
        self.init(rootID: entry.root_id ?? entry.id, entryID: entry.id)
    }

    init?(reply: Entry) {
        guard let rootID = reply.root_id, reply.share_context_id != nil,
              !reply.isTombstone, !reply.isContentHidden else { return nil }
        self.init(rootID: rootID, entryID: reply.id)
    }
}

nonisolated struct ActivityReplyReceipt: Decodable, Equatable, Sendable {
    let root_id: UUID
    let notification_id: UUID
    let entry_id: UUID
}

nonisolated struct ActivityChange: Codable, Equatable, Identifiable, Sendable {
    enum Action: String, Codable, Sendable {
        case read, dismiss, restore, snooze, unsnooze

        var suppressesUnreadReply: Bool {
            switch self {
            case .read, .dismiss, .snooze: true
            case .restore, .unsnooze: false
            }
        }
    }

    let id: UUID
    let notificationIDs: [UUID]
    let action: Action
    let date: Date
    let snoozedUntil: Date?

    func applying(to row: MultiplayerActivity) -> MultiplayerActivity {
        var updated = row
        switch action {
        case .read: updated.read_at = row.read_at ?? date
        case .dismiss: updated.dismissed_at = row.dismissed_at ?? date
        case .restore: updated.dismissed_at = nil
        case .snooze: updated.snoozed_until = snoozedUntil
        case .unsnooze: updated.snoozed_until = nil
        }
        return updated
    }

    static func tomorrow(from date: Date, calendar: Calendar = .current) -> Date? {
        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))
        else { return nil }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: nextDay)
    }
}

nonisolated struct ActivityGroup: Identifiable, Equatable {
    struct ID: Hashable {
        let source: UUID
        let family: String
    }

    enum Scope: Hashable {
        case inbox, snoozed, dismissed

        func contains(_ row: MultiplayerActivity, at date: Date) -> Bool {
            switch self {
            case .inbox: row.dismissed_at == nil && (row.snoozed_until ?? .distantPast) <= date
            case .snoozed: row.dismissed_at == nil && (row.snoozed_until ?? .distantPast) > date
            case .dismissed: row.dismissed_at != nil
            }
        }
    }

    let id: ID
    let rows: [MultiplayerActivity]
    var unread: Bool { rows.contains { $0.read_at == nil } }
    var latest: MultiplayerActivity { rows[0] }

    static func groups(_ rows: [MultiplayerActivity], scope: Scope, at date: Date,
                       pendingRequests: Set<UUID> = []) -> [ActivityGroup] {
        let eligible = rows.filter { row in
            scope.contains(row, at: date) && (row.kind != "access_requested" ||
                row.request_id.map { !pendingRequests.contains($0) } != false)
        }
        let grouped = Dictionary(grouping: eligible) { row in
            if row.kind == "reaction_added", let target = row.entry_id {
                return ID(source: target, family: "reactions")
            }
            return switch (row.root_id, row.kind) {
            case (let root?, MultiplayerActivity.replyAddedKind): ID(source: root, family: "replies")
            case (let root?, "entry_shared"): ID(source: root, family: "sharing")
            case (let root?, "member_joined"), (let root?, "invite_accepted"): ID(source: root, family: "joins")
            default: ID(source: row.id, family: row.kind)
            }
        }
        return grouped.map { id, rows in ActivityGroup(id: id, rows: rows.sorted(by: newestFirst)) }
            .sorted {
                if scope == .inbox, $0.unread != $1.unread { return $0.unread }
                return newestFirst($0.latest, $1.latest)
            }
    }

    static func newestFirst(_ left: MultiplayerActivity, _ right: MultiplayerActivity) -> Bool {
        if left.created_at != right.created_at { return left.created_at > right.created_at }
        return left.id.uuidString > right.id.uuidString
    }
}

@MainActor @Observable
final class ActivityCenterStore: ObservableObject {
    enum LoadState: Equatable {
        case initialLoading, loaded, confirmedEmpty, refreshing, failed
    }

    private static let pageTimeout: Duration = .seconds(12)
    private static let log = Logger(subsystem: "com.sean.kebab", category: "Activity Center")

    private struct Snapshot: Codable {
        let rows: [MultiplayerActivity]
        let pending: [ActivityChange]
        let hasMore: Bool
        var reminderPolicyVerified: Bool?
        var openedReminders: [ReminderOccurrence]?
    }

    private let repository: MultiplayerRepository?
    private let viewer: UUID?
    private let generation: UUID
    private let currentViewer: () -> UUID?
    private let fetchPage: (UUID?) async throws -> [MultiplayerActivity]
    private let fetchPreviewEntries: (([UUID]) async throws -> [Entry])?
    @ObservationIgnored let objectWillChange = ObservableObjectPublisher()
    private var serverRows: [MultiplayerActivity] = [] {
        willSet { objectWillChange.send() }
    }
    private var replyReceipts: [UUID: [ActivityReplyReceipt]] = [:]
    private var subjectReceipts: [UUID: [ActivityReplyReceipt]] = [:]
    private(set) var pending: [ActivityChange] = []
    private(set) var state: LoadState = .initialLoading {
        willSet { if state != newValue { objectWillChange.send() } }
    }
    private(set) var hasMore = false
    private(set) var hasAppliedPage = false
    private var hasSnapshot = false
    private var previews: [ActivityReplyPreview.Target: ActivityReplyPreview.Presentation] = [:]
    private var previewAuthorization = UUID()
    private(set) var expandedGroups: Set<ActivityGroup.ID> = []
    var viewportAnchor: ActivityGroup.ID?
    private var pendingAccessRequests: [MultiplayerAccessRequest] = []
    private var pendingLinkRequests: [SharedEntryLinkRequest] = []
    private(set) var decisionsFailed = false
    private var decisionRevision = 0
    @ObservationIgnored private var decisionRefresh: Task<Void, Never>?
    private var openedReminders: [ReminderOccurrence] = []
    private var mutationRevision = 0
    private var receivedRefreshSignal = false
    private var receivedRetry = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    private(set) var actionError: String?
    private(set) var lastDismissal: [UUID] = []
    private var syncing = false
    private var requestID = UUID()
    private var replyRequestID = UUID()

    init(repository: MultiplayerRepository?, viewer: UUID?,
         currentViewer: (() -> UUID?)? = nil,
         fetchPage: ((UUID?) async throws -> [MultiplayerActivity])? = nil,
         fetchPreviewEntries: (([UUID]) async throws -> [Entry])? = nil) {
        self.repository = repository
        self.viewer = viewer
        self.currentViewer = currentViewer ?? { repository?.supabase.auth.currentSession?.user.id }
        self.fetchPage = fetchPage ?? { cursor in
            guard let repository else { throw CancellationError() }
            return try await repository.activityPage(before: cursor)
        }
        if let fetchPreviewEntries {
            self.fetchPreviewEntries = fetchPreviewEntries
        } else if let repository {
            let entries = EntryRepository(supabase: repository.supabase, multiplayerEnabled: true)
            self.fetchPreviewEntries = entries.fetchEntries
        } else {
            self.fetchPreviewEntries = nil
        }
        generation = LocalStore.writeGeneration
        if let viewer, let snapshot = LocalStore.load(Snapshot.self, from: Self.cacheKey(viewer)) {
            serverRows = snapshot.reminderPolicyVerified == true ? snapshot.rows :
                snapshot.rows.filter { $0.kind != "reminder_due" }
            pending = snapshot.pending
            openedReminders = snapshot.openedReminders ?? []
            hasMore = snapshot.hasMore || serverRows.count < snapshot.rows.count
            hasSnapshot = true
        }
    }

    private static func cacheKey(_ viewer: UUID) -> String { "activity-center-v125-\(viewer)" }

    var canLoadEarlier: Bool { hasMore && !serverRows.isEmpty }

    var rows: [MultiplayerActivity] {
        if repository != nil && currentViewer() != viewer { return [] }
        if let active = currentViewer(), active != viewer { return [] }
        return serverRows.map { row in
            pending.reduce(row) { value, change in
                change.notificationIDs.contains(row.id) ? change.applying(to: value) : value
            }
        }
    }

    func presentation(for row: MultiplayerActivity) -> ActivityReplyPreview.Presentation? {
        guard currentViewer() == viewer, generation == LocalStore.writeGeneration,
              let target = ActivityReplyPreview.Target(row) else { return nil }
        return previews[target]
    }

    func clearPreviewAuthorization() {
        previewAuthorization = UUID()
        guard !previews.isEmpty else { return }
        objectWillChange.send()
        previews = [:]
    }

    func toggleExpanded(_ group: ActivityGroup.ID) {
        objectWillChange.send()
        if !expandedGroups.insert(group).inserted { expandedGroups.remove(group) }
    }

    var accessRequests: [MultiplayerAccessRequest] {
        currentViewer() == viewer && generation == LocalStore.writeGeneration ? pendingAccessRequests : []
    }

    var linkRequests: [SharedEntryLinkRequest] {
        currentViewer() == viewer && generation == LocalStore.writeGeneration ? pendingLinkRequests : []
    }

    func resolveDecision(id: UUID) {
        objectWillChange.send()
        decisionRevision += 1
        pendingAccessRequests.removeAll { $0.id == id }
        pendingLinkRequests.removeAll { $0.id == id }
    }

    func refreshDecisions() async {
        if let decisionRefresh { await decisionRefresh.value; return }
        guard let repository, let viewer, currentViewer() == viewer,
              generation == LocalStore.writeGeneration else { return }
        let authorization = previewAuthorization
        let revision = decisionRevision
        let task = Task { [weak self] in
            async let incoming = try? repository.incomingAccessRequests()
            async let links = try? repository.incomingLinkRequests()
            let (requests, linkRequests) = await (incoming, links)
            guard let self, currentViewer() == viewer, self.generation == LocalStore.writeGeneration,
                  previewAuthorization == authorization, decisionRevision == revision else { return }
            objectWillChange.send()
            decisionsFailed = requests == nil || linkRequests == nil
            if let requests { pendingAccessRequests = requests }
            if let linkRequests { pendingLinkRequests = linkRequests }
        }
        decisionRefresh = task
        await task.value
        decisionRefresh = nil
    }

    private func loadPreviews(for targets: Set<ActivityReplyPreview.Target>)
        async -> [ActivityReplyPreview.Target: ActivityReplyPreview.Presentation]? {
        guard !targets.isEmpty, let fetchPreviewEntries else { return [:] }
        do {
            let ids = targets.reduce(into: Set<UUID>()) { ids, target in
                ids.insert(target.entryID)
                ids.insert(target.rootID)
            }
            let subjects = try await readWithDeadline { try await fetchPreviewEntries(Array(ids)) }
            let known = Set(subjects.map(\.id))
            let parents = Set(subjects.compactMap(\.parent_id)).subtracting(known)
            // A missing parent must not discard an authorized exact preview.
            let context = parents.isEmpty ? [] : (try? await readWithDeadline {
                try await fetchPreviewEntries(Array(parents))
            }) ?? []
            let presentations = ActivityReplyPreview.presentations(for: targets, from: subjects + context)
            return Dictionary(uniqueKeysWithValues: targets.compactMap { target in
                presentations[target.notificationID].map { (target, $0) }
            })
        } catch {
            return nil
        }
    }

    private var suppressedReplyIDs: Set<UUID> {
        Set(pending.lazy.filter { $0.action.suppressesUnreadReply }.flatMap(\.notificationIDs))
    }

    var unreadReplyCounts: [UUID: Int] {
        guard currentViewer() == viewer else { return [:] }
        let suppressed = suppressedReplyIDs
        return replyReceipts.compactMapValues { receipts in
            let count = receipts.count { !suppressed.contains($0.notification_id) }
            return count > 0 ? count : nil
        }
    }

    func unreadReplyIDs(for target: ActivityReplyTarget) -> Set<UUID> {
        guard currentViewer() == viewer, let receipts = replyReceipts[target.rootID] else { return [] }
        let suppressed = suppressedReplyIDs
        return Set(receipts.lazy.filter {
            $0.entry_id == target.entryID && !suppressed.contains($0.notification_id)
        }.map(\.notification_id))
    }

    func unreadVisibleIDs(for target: ActivityReplyTarget) -> Set<UUID> {
        guard currentViewer() == viewer else { return [] }
        let suppressed = suppressedReplyIDs
        let other = subjectReceipts[target.rootID, default: []].lazy.filter {
            $0.entry_id == target.entryID && !suppressed.contains($0.notification_id)
        }.map(\.notification_id)
        return unreadReplyIDs(for: target).union(other)
    }

    func refreshReplyReceipts() async {
        let request = UUID()
        replyRequestID = request
        let revision = mutationRevision
        guard let repository, let viewer, currentViewer() == viewer else { return }
        async let replies = try? repository.activityReplyReceipts()
        async let subjects = try? repository.activitySubjectReceipts()
        let (loaded, other) = await (replies, subjects)
        guard !Task.isCancelled, replyRequestID == request,
              currentViewer() == viewer, revision == mutationRevision else { return }
        if let loaded { replyReceipts = Dictionary(grouping: loaded, by: \.root_id) }
        if let other { subjectReceipts = Dictionary(grouping: other, by: \.root_id) }
    }

    func evict(root: UUID) {
        discardActivity(for: root, repliesOnly: false, includeUnidentified: true)
    }

    func discardReplyActivity(for id: UUID) {
        discardActivity(for: id, repliesOnly: true, includeUnidentified: false)
    }

    private func discardActivity(for id: UUID, repliesOnly: Bool, includeUnidentified: Bool) {
        let receipts = replyReceipts.values.flatMap { $0 }
        let withdrawn = Set(receipts.filter { $0.root_id == id || $0.entry_id == id }.map(\.notification_id))
        let withdrawnSubjects = Set(subjectReceipts.values.flatMap { $0 }
            .filter { $0.root_id == id || $0.entry_id == id }.map(\.notification_id))
        let revoked = Set(serverRows.filter {
            (!repliesOnly || $0.isReplyActivity) &&
                ($0.root_id == id || $0.entry_id == id || (includeUnidentified && $0.root_id == nil))
        }.map(\.id)).union(withdrawn).union(withdrawnSubjects)

        requestID = UUID()
        replyRequestID = UUID()
        if refreshTask != nil { Self.log.notice("Refresh invalidated by access change") }
        refreshTask?.cancel()
        refreshTask = nil
        receivedRefreshSignal = false
        receivedRetry = false
        previews = previews.filter { !revoked.contains($0.key.notificationID) }
        previewAuthorization = UUID()
        pendingAccessRequests.removeAll { $0.target_entry_id == id }
        pendingLinkRequests.removeAll { $0.entry_id == id }
        serverRows.removeAll { revoked.contains($0.id) }
        // Batches are atomic. A batch containing a withdrawn receipt must
        // not be replayed against the old membership.
        pending.removeAll { $0.notificationIDs.contains(where: revoked.contains) }
        lastDismissal.removeAll(where: revoked.contains)
        replyReceipts = replyReceipts.mapValues { $0.filter { !withdrawn.contains($0.notification_id) } }
        subjectReceipts = subjectReceipts.mapValues { $0.filter { !withdrawnSubjects.contains($0.notification_id) } }
        state = serverRows.isEmpty ? .failed : .loaded
        if !repliesOnly { openedReminders.removeAll { $0.entryId == id } }
        persist(pending: pending)
    }

    func refresh(loadMore: Bool = false, followingSignal: Bool = false, retrying: Bool = false) async {
        if let refreshTask {
            if followingSignal { receivedRefreshSignal = true }
            if retrying { receivedRetry = true }
            Self.log.debug("Joined active activity refresh")
            await refreshTask.value
            return
        }
        guard let viewer, currentViewer() == viewer, generation == LocalStore.writeGeneration else {
            Self.log.notice("Activity refresh unavailable for current account")
            state = .failed
            return
        }
        let cursor = loadMore ? serverRows.last?.id : nil
        if loadMore && (!hasMore || cursor == nil) { return }

        let request = UUID()
        requestID = request
        state = (hasSnapshot || hasAppliedPage || !serverRows.isEmpty) ? .refreshing : .initialLoading
        Self.log.debug("Activity request started, pagination=\(loadMore)")
        let task = Task { [weak self] in
            guard let self else { return }
            var nextCursor = cursor
            repeat {
                self.receivedRefreshSignal = false
                self.receivedRetry = false
                await self.load(request: request, viewer: viewer, cursor: nextCursor)
                guard self.requestID == request else { return }
                nextCursor = nil
            // Signals received before a transport failure share its outcome.
            // A user retry can still ask for a fresh request during handoff.
            } while self.currentViewer() == viewer &&
                (self.receivedRetry || (self.receivedRefreshSignal && self.state != .failed))
            self.refreshTask = nil
        }
        refreshTask = task
        await task.value
    }

    private func load(request: UUID, viewer: UUID, cursor: UUID?) async {
        let started = LatencyDiagnostics.clock.now
        do {
            // If a receipt action completes during the fetch, read again so
            // no older page can undo its durable read/dismiss/snooze state.
            while requestID == request && !Task.isCancelled {
                let expectedMutation = mutationRevision
                var fetched = try await fetchPageWithDeadline(cursor)
                if let cursor, fetched.contains(where: { $0.id == cursor }) {
                    throw ActivityPagingError.repeatedCursor
                }
                var canContinue = fetched.count == 50
                let desiredCount = cursor == nil ? serverRows.count : 0
                var cursors: Set<UUID> = []
                while canContinue, fetched.count < desiredCount, let last = fetched.last?.id {
                    guard cursors.insert(last).inserted else { throw ActivityPagingError.repeatedCursor }
                    let page = try await fetchPageWithDeadline(last)
                    fetched.append(contentsOf: page)
                    canContinue = page.count == 50
                }
                guard requestID == request else {
                    Self.log.notice("Discarded superseded activity response")
                    return
                }
                try Task.checkCancellation()
                guard currentViewer() == viewer, generation == LocalStore.writeGeneration else {
                    Self.log.notice("Discarded activity response after account change")
                    state = .failed
                    return
                }
                guard expectedMutation == mutationRevision else { continue }
                Self.log.debug("Decoded activity response, count=\(fetched.count)")
                var seen: Set<UUID> = []
                let combined = cursor == nil ? fetched : serverRows + fetched
                let rows = combined.filter { seen.insert($0.id).inserted }
                let activePreviews = Set(rows.compactMap(ActivityReplyPreview.Target.init))
                let previewEpoch = previewAuthorization
                let targets = cursor == nil ? activePreviews : activePreviews.subtracting(previews.keys)
                let presentation = await loadPreviews(for: targets)
                guard requestID == request, !Task.isCancelled, currentViewer() == viewer,
                      generation == LocalStore.writeGeneration else { return }
                guard expectedMutation == mutationRevision else { continue }
                let canApplyPreviews = previewEpoch == previewAuthorization && presentation != nil
                let retained = previews.filter {
                    activePreviews.contains($0.key) && (!canApplyPreviews || !targets.contains($0.key))
                }
                let nextPreviews = canApplyPreviews
                    ? retained.merging(presentation ?? [:]) { _, fresh in fresh } : retained
                if rows == serverRows && nextPreviews != previews { objectWillChange.send() }
                previews = nextPreviews
                if rows != serverRows { serverRows = rows }
                hasMore = canContinue
                hasAppliedPage = true
                hasSnapshot = true
                state = serverRows.isEmpty ? .confirmedEmpty : .loaded
                persist(pending: pending)
                Self.log.debug("Applied activity state, count=\(self.serverRows.count), more=\(canContinue)")
                LatencyDiagnostics.mark(.activityApplied, since: started, count: fetched.count)
                return
            }
            try Task.checkCancellation()
        } catch {
            guard requestID == request else {
                Self.log.notice("Activity request cancelled or superseded")
                return
            }
            if error is DecodingError {
                Self.log.error("Activity response could not be decoded")
            } else if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                Self.log.notice("Activity request cancelled")
            } else if (error as? URLError)?.code == .timedOut {
                Self.log.error("Activity request timed out")
            } else {
                Self.log.error("Activity request failed, type=\(String(reflecting: type(of: error)), privacy: .public)")
            }
            state = .failed
        }
    }

    private func fetchPageWithDeadline(_ cursor: UUID?) async throws -> [MultiplayerActivity] {
        try await readWithDeadline { try await self.fetchPage(cursor) }
    }

    private func readWithDeadline<Value: Sendable>(
        _ read: @escaping @MainActor () async throws -> Value
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask { @MainActor in try await read() }
            group.addTask {
                try await Task.sleep(for: Self.pageTimeout)
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw CancellationError() }
            return result
        }
    }

    private enum ActivityPagingError: Error { case repeatedCursor }

    func markReminderOpened(_ occurrence: ReminderOccurrence) {
        guard occurrence.userId == viewer, !openedReminders.contains(occurrence) else { return }
        openedReminders.append(occurrence)
        if !persist(pending: pending) {
            openedReminders.removeLast()
            actionError = "Couldn’t save the reminder acknowledgement on this device."
        }
    }

    @discardableResult
    func enqueue(_ action: ActivityChange.Action, ids: [UUID], now: Date = .now) -> Bool {
        let uniqueIDs = Array(Set(ids)).sorted { $0.uuidString < $1.uuidString }
        guard !uniqueIDs.isEmpty else { return false }
        let reminder = action == .snooze ? ActivityChange.tomorrow(from: now) : nil
        if action == .snooze && reminder == nil { return false }
        let packet = ActivityChange(id: UUID(), notificationIDs: uniqueIDs, action: action,
                                    date: now, snoozedUntil: reminder)
        let next = pending + [packet]
        guard persist(pending: next) else {
            actionError = "Couldn’t save this activity change on this device."
            return false
        }
        actionError = nil
        pending = next
        if action == .dismiss { lastDismissal = uniqueIDs }
        if action == .restore { lastDismissal.removeAll(where: uniqueIDs.contains) }
        return true
    }

    func sync() async {
        guard let repository, let viewer, !syncing else { return }
        syncing = true
        defer { syncing = false }
        while let occurrence = openedReminders.first, !Task.isCancelled, currentViewer() == viewer {
            do {
                if let id = try await repository.markReminderOpened(occurrence) {
                    guard currentViewer() == viewer else { return }
                    mutationRevision += 1
                    if let index = serverRows.firstIndex(where: { $0.id == id }) {
                        serverRows[index].read_at = serverRows[index].read_at ?? .now
                    }
                }
            } catch {
                guard (error as? PostgrestError)?.code == "PT404" else { break }
            }
            openedReminders.removeAll { $0 == occurrence }
            if !persist(pending: pending) {
                openedReminders.insert(occurrence, at: 0)
                break
            }
        }
        while let change = pending.first, !Task.isCancelled, repository.supabase.auth.currentSession?.user.id == viewer {
            do {
                let started = LatencyDiagnostics.clock.now
                try await repository.changeActivity(change)
                guard repository.supabase.auth.currentSession?.user.id == viewer else { return }
                if change.action == .read {
                    LatencyDiagnostics.mark(.readCommitted, since: started, count: change.notificationIDs.count)
                }
                mutationRevision += 1
                let ids = Set(change.notificationIDs)
                serverRows = serverRows.map { ids.contains($0.id) ? change.applying(to: $0) : $0 }
                if change.action.suppressesUnreadReply {
                    replyReceipts = replyReceipts.mapValues { $0.filter { !ids.contains($0.notification_id) } }
                    subjectReceipts = subjectReceipts.mapValues { $0.filter { !ids.contains($0.notification_id) } }
                }
            } catch {
                guard (error as? PostgrestError)?.code == "PT404" else { return }
                actionError = "That activity is no longer available."
                await refresh()
            }
            let next = pending.filter { $0.id != change.id }
            guard persist(pending: next) else { return }
            pending = next
        }
    }

    @discardableResult
    private func persist(pending: [ActivityChange]) -> Bool {
        guard let viewer else { return false }
        let safeRows = serverRows.prefix(150).map { $0.redactedForCache() }
        return LocalStore.save(Snapshot(rows: safeRows, pending: pending,
                                        hasMore: hasMore || safeRows.count < serverRows.count,
                                        reminderPolicyVerified: true, openedReminders: openedReminders),
                               as: Self.cacheKey(viewer), generation: generation,
                               options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
