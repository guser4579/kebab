import Foundation
import Observation
import Supabase

nonisolated struct ActivityReplyCue: Decodable, Equatable, Sendable {
    let root_id: UUID
    let notification_id: UUID
    let entry_id: UUID
}

nonisolated struct ActivityChange: Codable, Equatable, Identifiable, Sendable {
    enum Action: String, Codable, Sendable {
        case read, dismiss, restore, snooze, unsnooze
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
            case (let root?, "reply_added"): ID(source: root, family: "replies")
            case (let root?, "entry_shared"), (let root?, "invite_accepted"): ID(source: root, family: "sharing")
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
final class ActivityCenterStore {
    private struct Snapshot: Codable {
        let rows: [MultiplayerActivity]
        let pending: [ActivityChange]
        let hasMore: Bool
    }

    private let repository: MultiplayerRepository?
    private let viewer: UUID?
    private let generation: UUID
    private var serverRows: [MultiplayerActivity] = []
    private var replyCues: [UUID: ActivityReplyCue] = [:]
    private(set) var pending: [ActivityChange] = []
    private(set) var loading = false
    private(set) var hasLoaded = false
    private(set) var hasMore = true
    private(set) var stale = false
    private(set) var actionError: String?
    private(set) var lastDismissal: [UUID] = []
    private var syncing = false
    private var requestID = UUID()
    private var cueRequestID = UUID()

    init(repository: MultiplayerRepository?, viewer: UUID?) {
        self.repository = repository
        self.viewer = viewer
        generation = LocalStore.writeGeneration
        if let viewer, let snapshot = LocalStore.load(Snapshot.self, from: Self.cacheKey(viewer)) {
            serverRows = snapshot.rows
            pending = snapshot.pending
            hasMore = snapshot.hasMore
            hasLoaded = true
            stale = true
        }
    }

    private static func cacheKey(_ viewer: UUID) -> String { "activity-center-v125-\(viewer)" }

    var rows: [MultiplayerActivity] {
        serverRows.map { row in
            pending.reduce(row) { value, change in
                change.notificationIDs.contains(row.id) ? change.applying(to: value) : value
            }
        }
    }

    func cue(for root: UUID) -> ActivityReplyCue? {
        guard let cue = replyCues[root] else { return nil }
        let hidesCue = pending.contains { change in
            change.notificationIDs.contains(cue.notification_id) &&
                [.read, .dismiss, .snooze].contains(change.action)
        }
        return hidesCue ? nil : cue
    }

    func refreshCues() async {
        let request = UUID()
        cueRequestID = request
        guard let repository, let viewer, repository.supabase.auth.currentSession?.user.id == viewer,
              let loaded = try? await repository.activityReplyCues(), !Task.isCancelled,
              cueRequestID == request,
              repository.supabase.auth.currentSession?.user.id == viewer
        else { return }
        replyCues = Dictionary(uniqueKeysWithValues: loaded.map { ($0.root_id, $0) })
    }

    func evict(root: UUID) {
        requestID = UUID()
        cueRequestID = UUID()
        loading = false
        // A redacted status may have no root key. Let the next authorized
        // page restore those rows instead of keeping unidentified history.
        let revoked = Set(serverRows.filter { $0.root_id == nil || $0.root_id == root || $0.entry_id == root }.map(\.id))
        serverRows.removeAll { revoked.contains($0.id) }
        // Batches are atomic. A batch containing a withdrawn receipt must
        // not be replayed against the old membership.
        pending.removeAll { $0.notificationIDs.contains(where: revoked.contains) }
        lastDismissal.removeAll(where: revoked.contains)
        replyCues.removeValue(forKey: root)
        persist(pending: pending)
    }

    func refresh(loadMore: Bool = false) async {
        guard let repository, let viewer, repository.supabase.auth.currentSession?.user.id == viewer else { return }
        if loadMore && (!hasMore || loading) { return }
        let request = UUID()
        requestID = request
        loading = true
        defer { if requestID == request { loading = false } }
        if loadMore {
            do {
                let page = try await repository.activityPage(before: serverRows.last?.id)
                guard requestID == request, !Task.isCancelled else { return }
                let knownIDs = Set(serverRows.map(\.id))
                serverRows.append(contentsOf: page.filter { !knownIDs.contains($0.id) })
                hasMore = page.count == 50
                persist(pending: pending)
            } catch {
                if requestID == request && !Task.isCancelled { stale = true }
            }
            return
        }
        do {
            var fetched = try await repository.activityPage()
            var canContinue = fetched.count == 50
            let previousCount = serverRows.count
            while canContinue, fetched.count < previousCount, let cursor = fetched.last?.id {
                let page = try await repository.activityPage(before: cursor)
                guard requestID == request, !Task.isCancelled else { return }
                fetched.append(contentsOf: page)
                canContinue = page.count == 50
            }
            guard requestID == request, !Task.isCancelled,
                  repository.supabase.auth.currentSession?.user.id == viewer else { return }
            serverRows = fetched
            hasMore = canContinue
            hasLoaded = true
            stale = false
            persist(pending: pending)
        } catch {
            if requestID == request && !Task.isCancelled { stale = true }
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
        while let change = pending.first, !Task.isCancelled, repository.supabase.auth.currentSession?.user.id == viewer {
            do {
                try await repository.changeActivity(change)
                guard repository.supabase.auth.currentSession?.user.id == viewer else { return }
                let ids = Set(change.notificationIDs)
                serverRows = serverRows.map { ids.contains($0.id) ? change.applying(to: $0) : $0 }
                if [.read, .dismiss, .snooze].contains(change.action) {
                    replyCues = replyCues.filter { !ids.contains($0.value.notification_id) }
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
        let safeRows = serverRows.prefix(150).map {
            var redacted = $0
            redacted.actor = nil
            redacted.root_label = nil
            redacted.reminder_note = nil
            redacted.emoji = nil
            return redacted
        }
        return LocalStore.save(Snapshot(rows: safeRows, pending: pending,
                                        hasMore: hasMore || safeRows.count < serverRows.count),
                               as: Self.cacheKey(viewer), generation: generation,
                               options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
