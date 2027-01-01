//
//  ReminderStore.swift
//  kebab
//

import Combine
import Foundation
import UIKit
import Supabase

/// Server persistence for reminders, abstracted for tests.
protocol ReminderSyncing: AnyObject {
    func fetchAll() async throws -> [EntryReminder]
    func upsert(_ reminder: EntryReminder) async throws
    func delete(entryId: UUID) async throws
    func upsert(_ reminder: EntryReminder, changedAt: Date, scheduleChange: Bool) async throws
    func delete(entryId: UUID, changedAt: Date) async throws
    func acknowledge(_ acknowledgement: ReminderAcknowledgement) async throws -> Bool
}

nonisolated struct ReminderAcknowledgement: Codable, Equatable, Sendable {
    let occurrence: ReminderOccurrence
    let openedAt: Date
    var dismissedAt: Date?

    func apply(to reminder: inout EntryReminder) {
        reminder.acknowledgedAt = reminder.acknowledgedAt ?? openedAt
        reminder.noteDismissedAt = reminder.noteDismissedAt ?? dismissedAt
    }
}

extension ReminderSyncing {
    func upsert(_ reminder: EntryReminder, changedAt: Date, scheduleChange: Bool) async throws {
        try await upsert(reminder)
    }

    func delete(entryId: UUID, changedAt: Date) async throws {
        try await delete(entryId: entryId)
    }
}

/// Disk mirror of the reminder set, abstracted for tests.
protocol ReminderPersisting: AnyObject {
    func load(key: String) -> ReminderMirror?
    func save(_ mirror: ReminderMirror, key: String)
}

/// What survives app termination on-device: the records themselves, the
/// per-record sync intent, and the notification bodies (so a reminder can be
/// re-scheduled offline without re-reading the entry).
nonisolated struct ReminderMirror: Codable, Equatable {
    var reminders: [EntryReminder] = []
    var pendingSyncIds: [UUID] = []
    var pendingDeleteIds: [UUID] = []
    var bodies: [String: String] = [:]
    var pendingDates: [UUID: Date]?
    var pendingScheduleIds: [UUID]?
    var personalEntryIds: [UUID]?
    var occurrences: [ReminderOccurrence]?
    var feedOccurrences: [UUID: Date]?
    var pendingAcknowledgements: [ReminderAcknowledgement]?
}

final class LocalStoreReminderPersistence: ReminderPersisting {
    func load(key: String) -> ReminderMirror? {
        guard var mirror = LocalStore.load(ReminderMirror.self, from: key) else { return nil }
        let precise = Dictionary((mirror.occurrences ?? []).map { ($0.entryId, $0) },
                                 uniquingKeysWith: { first, _ in first })
        for index in mirror.reminders.indices {
            let reminder = mirror.reminders[index]
            guard let occurrence = precise[reminder.entryId], occurrence.userId == reminder.userId else { continue }
            mirror.reminders[index].createdAt = occurrence.createdAt
            mirror.reminders[index].fireAt = occurrence.fireAt
        }
        return mirror
    }

    func save(_ mirror: ReminderMirror, key: String) {
        var precise = mirror
        precise.occurrences = mirror.reminders.map(ReminderOccurrence.init)
        LocalStore.save(precise, as: key)
    }
}

nonisolated enum ReminderSaveOutcome: Equatable {
    case saved(EntryReminder)
    /// The OS will not deliver — the reminder is deliberately NOT persisted,
    /// because Kebab never claims a reminder it cannot deliver.
    case permissionDenied
    case timeElapsed
    case notConfigured
}

/// The reminder system's single source of truth.
///
/// Durability model, deliberately the same shape as the rest of Kebab:
/// the record lives in Supabase (`entry_reminders`, one row per entry), a
/// local mirror makes it offline-complete and instant to read, and iOS local
/// notifications are only the delivery mechanism — scheduling is reconciled
/// *from* the records on every launch and foreground, never trusted as
/// state. Nothing about a reminder's lifecycle is inferred from whether a
/// notification request happens to exist.
@MainActor
final class ReminderStore: ObservableObject, ReminderEventReceiving {

    /// A reminder that came due while the app was open and the user was
    /// somewhere else — drives the lightweight in-app banner.
    struct ForegroundDelivery: Identifiable, Equatable {
        let id = UUID()
        let entryId: UUID
        let title: String
        let body: String
        let occurrence: ReminderOccurrence
    }

    @Published private(set) var reminders: [UUID: EntryReminder] = [:]
    @Published private(set) var authorization: ReminderAuthorization = .notDetermined
    /// Set when a reminder notification is tapped; the app deep-links into
    /// this entry's normal detail screen and clears it.
    @Published var deepLinkEntryId: UUID?
    private(set) var deepLinkOccurrence: ReminderOccurrence?
    @Published var foregroundDelivery: ForegroundDelivery?
    /// Bumped whenever a reminder crosses its fire time (or state is
    /// otherwise re-derived) so time-derived UI re-renders without polling.
    @Published private(set) var clockTick: Int = 0
    @Published private(set) var feedOccurrences: [UUID: Date] = [:]
    @Published private(set) var acknowledgementRevision = 0

    /// The entry on screen right now. A reminder for it fires silently —
    /// the user is already where the reminder wanted to take them.
    var currentlyViewedEntryId: UUID?
    /// Resolves an entry for notification copy when the local body cache
    /// misses (e.g. a record synced from another device).
    var entryProvider: ((UUID) -> Entry?)?
    var displayName: String?

    private var personalEntries: Set<UUID> = []

    private let repository: ReminderSyncing
    private let scheduler: ReminderScheduling
    private let directDelivery: Bool
    private let persistence: ReminderPersisting
    private let now: () -> Date

    private var userId: UUID?
    private var pendingSyncIds: Set<UUID> = []
    private var pendingDeleteIds: Set<UUID> = []
    private var pendingDates: [UUID: Date] = [:]
    private var pendingScheduleIds: Set<UUID> = []
    private var pendingRevisions: [UUID: UUID] = [:]
    private var pendingAcknowledgements: [ReminderOccurrence: ReminderAcknowledgement] = [:]
    private var flushTask: Task<Void, Never>?
    private var refreshSequence = 0
    private var bodies: [UUID: String] = [:]

    private var storageKey: String {
        "reminders_\(userId?.uuidString ?? "anonymous")"
    }

    init(
        repository: ReminderSyncing,
        scheduler: ReminderScheduling = UserNotificationScheduler(),
        persistence: ReminderPersisting = LocalStoreReminderPersistence(),
        directDelivery: Bool = false,
        now: @escaping () -> Date = Date.init
    ) {
        self.repository = repository
        self.scheduler = scheduler
        self.directDelivery = directDelivery
        self.persistence = persistence
        self.now = now
    }

    // MARK: - Lifecycle

    /// Binds the store to an account and hydrates from disk. Reminders are
    /// keyed per user, like the other local history stores.
    @discardableResult
    func configure(userId: UUID) -> Task<Void, Never>? {
        guard self.userId != userId else { return nil }
        self.userId = userId
        refreshSequence += 1
        foregroundDelivery = nil
        deepLinkEntryId = nil
        deepLinkOccurrence = nil
        currentlyViewedEntryId = nil
        hydrate()
        recordDueFeedOccurrences()
        ReminderNotificationBridge.shared.attach(self)
        return Task { await refresh() }
    }

    private func hydrate() {
        let mirror = persistence.load(key: storageKey) ?? ReminderMirror()
        feedOccurrences = mirror.feedOccurrences ?? [:]
        reminders = Dictionary(
            mirror.reminders.map { ($0.entryId, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        pendingSyncIds = Set(mirror.pendingSyncIds)
        pendingDeleteIds = Set(mirror.pendingDeleteIds)
        pendingDates = mirror.pendingDates ?? [:]
        pendingScheduleIds = Set(mirror.pendingScheduleIds ?? mirror.pendingSyncIds)
        pendingRevisions = Dictionary(uniqueKeysWithValues: pendingSyncIds.union(pendingDeleteIds).map { ($0, UUID()) })
        pendingAcknowledgements = Dictionary((mirror.pendingAcknowledgements ?? [])
            .filter { $0.occurrence.userId == userId }.map { ($0.occurrence, $0) },
            uniquingKeysWith: { $1.dismissedAt == nil ? $0 : $1 })
        // Earlier builds queued acknowledgements as edits to the schedule.
        // Recover those edits with the exact occurrence stored in the mirror.
        for id in pendingSyncIds.subtracting(pendingScheduleIds) {
            guard let reminder = reminders[id], let opened = reminder.acknowledgedAt ?? reminder.noteDismissedAt else { continue }
            let occurrence = ReminderOccurrence(reminder)
            pendingAcknowledgements[occurrence] = ReminderAcknowledgement(
                occurrence: occurrence, openedAt: opened, dismissedAt: reminder.noteDismissedAt)
            pendingSyncIds.remove(id)
            pendingDates.removeValue(forKey: id)
            pendingRevisions.removeValue(forKey: id)
        }
        for (occurrence, acknowledgement) in pendingAcknowledgements {
            guard var current = reminders[occurrence.entryId], ReminderOccurrence(current) == occurrence else { continue }
            acknowledgement.apply(to: &current)
            reminders[occurrence.entryId] = current
        }
        personalEntries = Set(mirror.personalEntryIds ?? [])
        bodies = Dictionary(
            mirror.bodies.compactMap { key, value in
                UUID(uuidString: key).map { ($0, value) }
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private func persist() {
        let mirror = ReminderMirror(
            reminders: Array(reminders.values),
            pendingSyncIds: Array(pendingSyncIds),
            pendingDeleteIds: Array(pendingDeleteIds),
            bodies: Dictionary(
                bodies.map { ($0.key.uuidString, $0.value) },
                uniquingKeysWith: { first, _ in first }
            ),
            pendingDates: pendingDates,
            pendingScheduleIds: Array(pendingScheduleIds),
            personalEntryIds: Array(personalEntries),
            feedOccurrences: feedOccurrences,
            pendingAcknowledgements: Array(pendingAcknowledgements.values)
        )
        persistence.save(mirror, key: storageKey)
    }

    /// The occurrence instant drives ordering even after acknowledgement or
    /// replacement. This is the account's offline mirror, never a resurface write.
    private func recordDueFeedOccurrences() {
        guard let userId else { return }
        let instant = now()
        var next = feedOccurrences
        for reminder in reminders.values where reminder.userId == userId && reminder.fireAt <= instant {
            next[reminder.entryId] = max(next[reminder.entryId] ?? .distantPast, reminder.fireAt)
        }
        guard next != feedOccurrences else { return }
        feedOccurrences = next
        persist()
    }

    /// Feed chronology is independent of whether iOS can show a reminder.
    /// Only an unobserved occurrence can request a wake.
    var nextFeedOccurrence: ReminderOccurrence? {
        reminders.values.filter {
            $0.userId == userId && $0.fireAt > (feedOccurrences[$0.entryId] ?? .distantPast)
        }.min {
            $0.fireAt == $1.fireAt ? $0.entryId.uuidString < $1.entryId.uuidString : $0.fireAt < $1.fireAt
        }.map(ReminderOccurrence.init)
    }

    func waitForFeedOccurrence(_ occurrence: ReminderOccurrence) async {
        while occurrence.fireAt > now() {
            do { try await Task.sleep(for: .seconds(occurrence.fireAt.timeIntervalSince(now()))) }
            catch { return }
        }
        guard !Task.isCancelled, userId == occurrence.userId,
              let reminder = reminders[occurrence.entryId], ReminderOccurrence(reminder) == occurrence else { return }
        recordDueFeedOccurrences()
        if currentlyViewedEntryId == occurrence.entryId { markOpened(entryId: occurrence.entryId) }
    }

    // MARK: - Reads

    func reminder(for entryId: UUID) -> EntryReminder? {
        reminders[entryId]
    }

    /// The reminder the entry points should reopen: only one that still owes
    /// a delivery. A fired reminder has finished its job, so "Remind me"
    /// starts a fresh one.
    func activeReminder(for entryId: UUID) -> EntryReminder? {
        guard let reminder = reminders[entryId], reminder.isActive(now: now()) else { return nil }
        return reminder
    }

    func lifecycle(for entryId: UUID) -> EntryReminder.Lifecycle? {
        reminders[entryId]?.lifecycle(now: now())
    }

    /// The delivered note still owed to the user on this entry, if any.
    func pendingNote(for entryId: UUID) -> String? {
        reminders[entryId]?.pendingNoteContext(now: now())
    }

    // MARK: - Permission

    func refreshAuthorization() async {
        authorization = await scheduler.authorizationStatus()
    }

    /// Contextual permission request — only ever called at the moment the
    /// user actually tries to set a reminder.
    private func ensureAuthorization() async -> ReminderAuthorization {
        var status = await scheduler.authorizationStatus()
        if status == .notDetermined {
            status = await scheduler.requestAuthorization()
        }
        authorization = status
        if status.canDeliver { await ActivityPushDelivery.shared.reconcilePermission() }
        return status
    }

    // MARK: - Writes

    /// Creates or replaces the entry's reminder. One record per entry, so
    /// this is always a replacement, never an addition.
    ///
    /// Returns `.permissionDenied` — and writes nothing — when the OS won't
    /// deliver, so the UI can tell the truth instead of pretending.
    func save(
        entry: Entry,
        mode: ReminderMode,
        fireAt: Date,
        note: String?
    ) async -> ReminderSaveOutcome {
        guard let userId else { return .notConfigured }
        let wasFuture = fireAt > now()
        let status = await ensureAuthorization()
        guard self.userId == userId, !Task.isCancelled else { return .notConfigured }
        guard status.canDeliver else { return .permissionDenied }
        if wasFuture && fireAt <= now() { return .timeElapsed }

        let existing = reminders[entry.id]
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let reminder = EntryReminder(
            entryId: entry.id,
            userId: userId,
            fireAt: fireAt,
            mode: mode,
            note: (trimmedNote?.isEmpty ?? true) ? nil : trimmedNote,
            createdAt: existing?.createdAt ?? now(),
            // A newly set reminder starts a fresh cycle: nothing delivered,
            // nothing acknowledged, no stale note context left behind.
            acknowledgedAt: nil,
            noteDismissedAt: nil
        )

        recordDueFeedOccurrences()
        reminders[entry.id] = reminder
        personalEntries.remove(entry.id)
        if isPersonalReminderEntry(entry) { personalEntries.insert(entry.id) }
        bodies[entry.id] = ReminderNotificationContent.excerpt(of: entry)
        pendingDeleteIds.remove(entry.id)
        pendingSyncIds.insert(entry.id)
        pendingScheduleIds.insert(entry.id)
        markWrite(for: entry.id)
        persist()

        await scheduleDelivery(for: reminder)
        await flushPendingWrites()
        return .saved(reminder)
    }

    /// Removes the reminder entirely: delivery cancelled, metadata cleared,
    /// every affordance gone. The entry itself is untouched.
    func removeReminder(entryId: UUID) async {
        guard reminders[entryId] != nil else { return }
        recordDueFeedOccurrences()
        reminders[entryId] = nil
        bodies[entryId] = nil
        personalEntries.remove(entryId)
        pendingSyncIds.remove(entryId)
        pendingScheduleIds.remove(entryId)
        pendingDeleteIds.insert(entryId)
        markWrite(for: entryId)
        if foregroundDelivery?.entryId == entryId { foregroundDelivery = nil }
        persist()

        await scheduler.cancel(entryIds: [entryId])
        await flushPendingWrites()
    }

    /// The user revisited a delivered entry — the unread state ends here.
    func markOpened(entryId: UUID) {
        guard let reminder = reminders[entryId] else { return }
        acknowledge(ReminderOccurrence(reminder), dismissNote: false)
    }

    /// The user dismissed the delivered note banner — the last piece of
    /// reminder UI for this entry goes away.
    func dismissNote(_ occurrence: ReminderOccurrence) {
        acknowledge(occurrence, dismissNote: true)
    }

    private func acknowledge(_ occurrence: ReminderOccurrence, dismissNote: Bool) {
        guard userId == occurrence.userId, var reminder = reminders[occurrence.entryId],
              ReminderOccurrence(reminder) == occurrence, reminder.fireAt <= now(),
              reminder.acknowledgedAt == nil || (dismissNote && reminder.noteDismissedAt == nil) else { return }
        let instant = now()
        let acknowledgement = ReminderAcknowledgement(
            occurrence: occurrence, openedAt: reminder.acknowledgedAt ?? instant,
            dismissedAt: dismissNote ? instant : reminder.noteDismissedAt)
        acknowledgement.apply(to: &reminder)
        reminders[occurrence.entryId] = reminder
        pendingAcknowledgements[occurrence] = acknowledgement
        refreshSequence += 1
        if foregroundDelivery?.occurrence == occurrence { foregroundDelivery = nil }
        persist()
        Task { await flushPendingWrites() }
    }

    /// Entry deletion cleanup: cancel delivery, drop the metadata, and
    /// tombstone the id.
    ///
    /// The server row cascades with the entry, but the tombstone matters
    /// anyway: without it a refresh that races the cascade would re-adopt
    /// the row and reschedule a delivery for an entry that no longer
    /// exists. Called only after a delete the server confirmed.
    func handleEntryDeleted(id: UUID) {
        let removedFeedOccurrence = feedOccurrences.removeValue(forKey: id) != nil
        let hadAcknowledgements = pendingAcknowledgements.count
        pendingAcknowledgements = pendingAcknowledgements.filter { $0.key.entryId != id }
        if removedFeedOccurrence || pendingAcknowledgements.count != hadAcknowledgements { persist() }
        guard reminders[id] != nil else { return }
        reminders[id] = nil
        bodies[id] = nil
        pendingSyncIds.remove(id)
        pendingScheduleIds.remove(id)
        pendingDeleteIds.insert(id)
        markWrite(for: id)
        if deepLinkEntryId == id { deepLinkEntryId = nil }
        if foregroundDelivery?.entryId == id { foregroundDelivery = nil }
        persist()
        Task {
            await scheduler.cancel(entryIds: [id])
            await flushPendingWrites()
        }
    }

    // MARK: - Sync

    /// Server reconciliation plus scheduling reconciliation. Cheap enough to
    /// run on every foreground; silent when offline (the mirror stays
    /// authoritative).
    func refresh() async {
        guard userId != nil else { return }
        refreshSequence += 1
        let request = refreshSequence
        await refreshAuthorization()
        await flushPendingWrites()

        do {
            let serverRows = try await repository.fetchAll()
            guard request == refreshSequence else { return }
            var merged: [UUID: EntryReminder] = [:]
            for var row in serverRows where row.userId == userId && !pendingDeleteIds.contains(row.entryId) {
                let occurrence = ReminderOccurrence(row)
                if let local = reminders[row.entryId], ReminderOccurrence(local) == occurrence {
                    if pendingAcknowledgements[occurrence] == nil,
                       let opened = local.acknowledgedAt ?? local.noteDismissedAt,
                       row.acknowledgedAt == nil || (row.noteDismissedAt == nil && local.noteDismissedAt != nil) {
                        pendingAcknowledgements[occurrence] = ReminderAcknowledgement(
                            occurrence: occurrence, openedAt: opened, dismissedAt: local.noteDismissedAt)
                    }
                    row.acknowledgedAt = row.acknowledgedAt ?? local.acknowledgedAt
                    row.noteDismissedAt = row.noteDismissedAt ?? local.noteDismissedAt
                }
                pendingAcknowledgements[occurrence]?.apply(to: &row)
                merged[row.entryId] = row
            }
            // Local writes that haven't reached the server yet outrank the
            // server's older copy.
            for id in pendingSyncIds {
                if let local = reminders[id] { merged[id] = local }
            }
            reminders = merged
            bodies = bodies.filter { merged[$0.key] != nil }
            personalEntries.formIntersection(merged.keys)
            persist()
            if !pendingAcknowledgements.isEmpty { Task { await flushPendingWrites() } }
        } catch {
            // Offline: the mirror remains the truth. Scheduling still gets
            // reconciled below from whatever we hold.
        }

        recordDueFeedOccurrences()
        clockTick += 1
        await reconcileScheduling()
    }

    func retryPendingActivityWrites() async {
        await flushPendingWrites()
    }

    func handleAccessLoss(entryId: UUID) {
        feedOccurrences[entryId] = nil
        refreshSequence += 1
        reminders[entryId] = nil
        bodies[entryId] = nil
        personalEntries.remove(entryId)
        pendingSyncIds.remove(entryId)
        pendingScheduleIds.remove(entryId)
        pendingDeleteIds.remove(entryId)
        pendingDates.removeValue(forKey: entryId)
        pendingRevisions.removeValue(forKey: entryId)
        pendingAcknowledgements = pendingAcknowledgements.filter { $0.key.entryId != entryId }
        if deepLinkEntryId == entryId { deepLinkEntryId = nil }
        if foregroundDelivery?.entryId == entryId { foregroundDelivery = nil }
        persist()
        Task { await scheduler.cancel(entryIds: [entryId]) }
    }

    private func markWrite(for id: UUID) {
        refreshSequence += 1
        pendingDates[id] = now()
        pendingRevisions[id] = UUID()
    }

    private func flushPendingWrites() async {
        if let flushTask {
            await flushTask.value
            return
        }
        let task = Task { [weak self] in
            if let self {
                await self.processWrites()
                await self.processAcknowledgements()
            }
        }
        flushTask = task
        await task.value
        flushTask = nil
    }

    private func processAcknowledgements() async {
        var attempted = Set<ReminderOccurrence>()
        var committed = false
        while let (occurrence, acknowledgement) = pendingAcknowledgements.first(where: {
            $0.key.userId == userId && !pendingSyncIds.contains($0.key.entryId) && !attempted.contains($0.key)
        }) {
            attempted.insert(occurrence)
            do {
                let matched = try await repository.acknowledge(acknowledgement)
                guard occurrence.userId == userId else { return }
                committed = matched || committed
                if pendingAcknowledgements[occurrence] != acknowledgement { attempted.remove(occurrence) }
            } catch {
                if (error as? PostgrestError)?.code == "PT404", pendingAcknowledgements[occurrence] == acknowledgement {
                    handleAccessLoss(entryId: occurrence.entryId)
                }
                continue
            }
            guard pendingAcknowledgements[occurrence] == acknowledgement else { continue }
            pendingAcknowledgements.removeValue(forKey: occurrence)
            persist()
        }
        if committed { acknowledgementRevision += 1 }
    }

    private func processWrites() async {
        var attempted = Set<UUID>()
        while let (id, revision) = pendingRevisions.first(where: { !attempted.contains($0.value) }) {
            attempted.insert(revision)
            let date = pendingDates[id] ?? now()
            do {
                if pendingDeleteIds.contains(id) {
                    try await repository.delete(entryId: id, changedAt: date)
                } else if let reminder = reminders[id] {
                    try await repository.upsert(reminder, changedAt: date, scheduleChange: pendingScheduleIds.contains(id))
                }
            } catch {
                if (error as? PostgrestError)?.code == "PT404", pendingRevisions[id] == revision {
                    handleAccessLoss(entryId: id)
                }
                continue
            }
            // An edit or clear made during a write must stay pending.
            guard pendingRevisions[id] == revision else { continue }
            pendingSyncIds.remove(id)
            pendingScheduleIds.remove(id)
            pendingDeleteIds.remove(id)
            pendingDates.removeValue(forKey: id)
            pendingRevisions.removeValue(forKey: id)
            persist()
        }
    }

    /// Brings the notification centre in line with the records: every
    /// still-scheduled reminder has exactly one pending request, and nothing
    /// else does. This is what makes a reinstall-free relaunch, a device
    /// restart, or a record synced from another device end up scheduled —
    /// and what guarantees no ghost deliveries after removal or firing.
    private func reconcileScheduling() async {
        let pending = await scheduler.pendingEntryIds()
        if directDelivery {
            if !pending.isEmpty { await scheduler.cancel(entryIds: Array(pending)) }
            return
        }
        let requests = await scheduler.pendingRequests()
        let live = reminders.values.filter { $0.fireAt > now() }
        for reminder in live {
            let desired = notificationRequest(for: reminder)
            let isCurrent = requests.map { $0[reminder.entryId] == desired } ?? pending.contains(reminder.entryId)
            guard !isCurrent else { continue }
            await scheduleDelivery(for: reminder)
        }
        let liveIds = Set(reminders.values.filter { $0.fireAt > now() }.map(\.entryId))
        let orphans = pending.subtracting(liveIds)
        if !orphans.isEmpty {
            await scheduler.cancel(entryIds: Array(orphans))
        }
    }

    func refreshNotificationCopy(displayName: String?) async {
        self.displayName = displayName
        await reconcileScheduling()
    }

    private func scheduleDelivery(for reminder: EntryReminder) async {
        guard !directDelivery, reminders[reminder.entryId] == reminder, reminder.fireAt > now() else { return }
        await scheduler.schedule(notificationRequest(for: reminder))
    }

    private func notificationRequest(for reminder: EntryReminder) -> ReminderNotificationRequest {
        ReminderNotificationRequest(
            entryId: reminder.entryId,
            fireAt: reminder.fireAt,
            title: ReminderNotificationContent.title(displayName: displayName),
            body: notificationBody(for: reminder),
            occurrence: ReminderOccurrence(reminder)
        )
    }

    private func isPersonalReminderEntry(_ entry: Entry) -> Bool {
        entry.user_id == userId && entry.share_context_id == nil && !entry.isTombstone && !entry.isContentHidden
    }

    private func notificationBody(for reminder: EntryReminder) -> String {
        let entry = entryProvider?(reminder.entryId)
        let isPersonal = entry.map(isPersonalReminderEntry) ?? personalEntries.contains(reminder.entryId)
        guard isPersonal else { return ReminderNotificationContent.protectedBody }
        return ReminderNotificationContent.Payload(
            note: reminder.trimmedNote,
            preview: entry.map(ReminderNotificationContent.excerpt) ?? bodies[reminder.entryId]
        ).systemBody
    }

    /// The active scene still shows the existing rich in-app reminder at
    /// its due time. Scheduling this task never creates an iOS notification.
    var foregroundSchedule: [ReminderOccurrence] {
        guard directDelivery, authorization.canDeliver else { return [] }
        let instant = now()
        return reminders.values.filter { $0.fireAt > instant }
            .sorted { $0.fireAt < $1.fireAt }
            .map(ReminderOccurrence.init)
    }

    func deliverWhileForegrounded(_ schedule: [ReminderOccurrence]) async {
        for occurrence in schedule {
            let wait = max(0, occurrence.fireAt.timeIntervalSince(now()))
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
            _ = handleForegroundDelivery(entryId: occurrence.entryId, occurrence: occurrence)
        }
    }

    // MARK: - Notification events

    func handleReminderTap(entryId: UUID) {
        handleReminderTap(entryId: entryId, occurrence: nil)
    }

    func handleReminderTap(entryId: UUID, occurrence: ReminderOccurrence?) {
        if let occurrence, occurrence.userId != userId || occurrence.entryId != entryId { return }
        deepLinkOccurrence = occurrence
        clockTick += 1
        foregroundDelivery = nil
        deepLinkEntryId = entryId
    }

    func handleForegroundDelivery(entryId: UUID) -> Bool {
        handleForegroundDelivery(entryId: entryId, occurrence: nil)
    }

    func handleForegroundDelivery(entryId: UUID, occurrence: ReminderOccurrence?) -> Bool {
        if let occurrence {
            guard let reminder = reminders[entryId], ReminderOccurrence(reminder) == occurrence else { return true }
        }
        // Time-derived state just changed for this entry.
        recordDueFeedOccurrences()
        clockTick += 1
        guard let reminder = reminders[entryId], reminder.acknowledgedAt == nil else {
            // Delivery for something we no longer track (removed elsewhere,
            // entry deleted): swallow it rather than show a dead banner.
            return true
        }
        if currentlyViewedEntryId == entryId {
            // Already exactly where the reminder wanted to bring them: no
            // banner, no interruption. The note banner (if any) appears in
            // the entry on its own.
            markOpened(entryId: entryId)
            return true
        }
        foregroundDelivery = ForegroundDelivery(
            entryId: entryId,
            title: ReminderNotificationContent.title(displayName: displayName),
            body: notificationBody(for: reminder),
            occurrence: ReminderOccurrence(reminder)
        )
        return true
    }

    // MARK: - Session end

    /// Reminder delivery must not survive a session: a queued notification
    /// belongs to the account that scheduled it. The local mirror is wiped
    /// with the rest of the cache directory by `LocalStore.removeAll()`.
    nonisolated static func cancelAllDeliveryForSessionEnd() {
        let scheduler = UserNotificationScheduler()
        Task { await scheduler.cancelAll() }
    }
}
