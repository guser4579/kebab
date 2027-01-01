//
//  ReminderNotifications.swift
//  kebab
//

import Foundation
import UIKit
import UserNotifications

/// OS permission reality, collapsed to the three states the UI reasons
/// about. Provisional/ephemeral count as authorized — delivery works.
nonisolated enum ReminderAuthorization: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied

    var canDeliver: Bool { self == .authorized }

    init(_ settings: UNNotificationSettings) {
        switch settings.authorizationStatus {
        case .notDetermined: self = .notDetermined
        case .authorized, .provisional, .ephemeral: self = .authorized
        default: self = .denied
        }
    }
}

/// The same schedule key used by the server's reminder receipt.
nonisolated struct ReminderOccurrence: Codable, Hashable, Sendable {
    let entryId: UUID
    let userId: UUID
    // Keep subsecond identity through both the notification payload and the
    // durable outbox, whose ordinary date encoding uses whole seconds.
    private let creationTime: TimeInterval
    private let fireTime: TimeInterval
    var createdAt: Date { Date(timeIntervalSinceReferenceDate: creationTime) }
    var fireAt: Date { Date(timeIntervalSinceReferenceDate: fireTime) }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.entryId == rhs.entryId && lhs.userId == rhs.userId &&
        lhs.createdMicroseconds == rhs.createdMicroseconds && lhs.fireMicroseconds == rhs.fireMicroseconds
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(entryId)
        hasher.combine(userId)
        hasher.combine(createdMicroseconds)
        hasher.combine(fireMicroseconds)
    }

    private var createdMicroseconds: TimeInterval { DatabaseTimestamp.microseconds(createdAt) }
    private var fireMicroseconds: TimeInterval { DatabaseTimestamp.microseconds(fireAt) }

    init(_ reminder: EntryReminder) {
        self.init(entryId: reminder.entryId, userId: reminder.userId,
                  createdAt: reminder.createdAt, fireAt: reminder.fireAt)
    }

    init(entryId: UUID, userId: UUID, createdAt: Date, fireAt: Date) {
        self.entryId = entryId
        self.userId = userId
        creationTime = createdAt.timeIntervalSinceReferenceDate
        fireTime = fireAt.timeIntervalSinceReferenceDate
    }
}

/// One scheduled delivery. The store builds these from the durable record;
/// the scheduler is a dumb sink so it can be faked in tests.
nonisolated struct ReminderNotificationRequest: Equatable, Sendable {
    let entryId: UUID
    let fireAt: Date
    let title: String
    let body: String
    var occurrence: ReminderOccurrence? = nil
}

/// The delivery mechanism, abstracted so reminder logic is testable without
/// the notification centre (and so the store can never accidentally treat
/// pending requests as its source of truth).
protocol ReminderScheduling: Sendable {
    func authorizationStatus() async -> ReminderAuthorization
    func requestAuthorization() async -> ReminderAuthorization
    func schedule(_ request: ReminderNotificationRequest) async
    func cancel(entryIds: [UUID]) async
    func cancelAll() async
    /// Entry ids that currently have a pending (undelivered) request —
    /// used to reconcile scheduling against the durable records.
    func pendingEntryIds() async -> Set<UUID>
    func pendingRequests() async -> [UUID: ReminderNotificationRequest]?
}

extension ReminderScheduling {
    func pendingRequests() async -> [UUID: ReminderNotificationRequest]? { nil }
}

/// Notification copy. One canonical title for every reminder, Random
/// included: the delivered notification never reveals how it was scheduled.
nonisolated enum ReminderNotificationContent {

    static let protectedBody = "Open Kebab to view your reminder."

    static func title(displayName: String?) -> String {
        let name = NotificationCopy.systemLine(displayName ?? "", limit: 60)
        return "Reminder for \(name.isEmpty ? "you" : name)"
    }

    struct Payload: Equatable {
        let primary: String
        let secondary: String?

        init(note: String?, preview: String?) {
            let note = Self.nonempty(note)
            let preview = Self.nonempty(preview)
            primary = note ?? preview ?? "An entry you saved."
            secondary = note == nil || note == preview ? nil : preview
        }

        var systemBody: String { ReminderNotificationContent.truncated(primary) }

        private static func nonempty(_ value: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
            return value
        }
    }
    private static let bodyCharacterLimit = 120

    /// The note wins when there is one — it is the user's own words about
    /// why they wanted this back. Otherwise a sensible excerpt of whatever
    /// the entry actually is.
    static func body(for entry: Entry, note: String?) -> String {
        Payload(note: note, preview: excerpt(of: entry)).systemBody
    }

    static func excerpt(of entry: Entry) -> String {
        if entry.isContentHidden {
            return "A hidden entry."
        }
        let text = entry.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            // Checklists read as their first item rather than a marker line.
            let flattened = Checklist.hasChecklist(text)
                ? checklistExcerpt(text)
                : Markup.plainText(text)
            if !flattened.isEmpty { return truncated(flattened) }
        }
        if let link = entry.linkAttachment {
            if let title = link.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                return truncated(title)
            }
            if let host = URL(string: link.url)?.host {
                return truncated(host)
            }
            return truncated(link.url)
        }
        let images = entry.imageAttachments.count
        if images == 1 { return "A photo you saved." }
        if images > 1 { return "\(images) photos you saved." }
        if let name = entry.fileAttachments.first?.file?.name { return truncated(name) }
        return "An entry you saved."
    }

    private static func checklistExcerpt(_ text: String) -> String {
        for block in Markup.document(text).blocks {
            let source: String
            switch block {
            case .paragraph(_, let paragraph): source = Markup.plainText(paragraph)
            case .item(_, _, _, _, let content): source = Markup.inline(content).plainText
            }
            let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }

    private static func truncated(_ text: String) -> String {
        NotificationCopy.systemLine(text, limit: bodyCharacterLimit)
    }
}

/// `UNUserNotificationCenter`-backed delivery.
///
/// Identity is the entry id: one request per entry, and re-scheduling the
/// same entry replaces its request rather than stacking a second one — the
/// structural guarantee behind "one active reminder per entry, no duplicates".
nonisolated struct UserNotificationScheduler: ReminderScheduling {

    static let identifierPrefix = "kebab.reminder."
    static let entryIdKey = "kebab.reminder.entryId"
    static let occurrenceKey = "kebab.reminder.occurrence"
    static let threadIdentifier = "kebab.reminders"

    static func triggerComponents(for fireAt: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let rounded = Date(timeIntervalSince1970: ceil(fireAt.timeIntervalSince1970))
        return calendar.dateComponents([.timeZone, .year, .month, .day, .hour, .minute, .second], from: rounded)
    }

    static func occurrence(from userInfo: [AnyHashable: Any]) -> ReminderOccurrence? {
        guard let encoded = userInfo[occurrenceKey] as? String,
              let data = Data(base64Encoded: encoded) else { return nil }
        return try? JSONDecoder().decode(ReminderOccurrence.self, from: data)
    }

    private var center: UNUserNotificationCenter { .current() }

    static func identifier(for entryId: UUID) -> String {
        identifierPrefix + entryId.uuidString
    }

    static func entryId(fromIdentifier identifier: String) -> UUID? {
        guard identifier.hasPrefix(identifierPrefix) else { return nil }
        return UUID(uuidString: String(identifier.dropFirst(identifierPrefix.count)))
    }

    func authorizationStatus() async -> ReminderAuthorization {
        await ReminderAuthorization(center.notificationSettings())
    }

    func requestAuthorization() async -> ReminderAuthorization {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            return granted ? .authorized : .denied
        } catch {
            return .denied
        }
    }

    func schedule(_ request: ReminderNotificationRequest) async {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        content.sound = .default
        content.threadIdentifier = Self.threadIdentifier
        content.userInfo = [Self.entryIdKey: request.entryId.uuidString]
        if let occurrence = request.occurrence, let data = try? JSONEncoder().encode(occurrence) {
            content.userInfo[Self.occurrenceKey] = data.base64EncodedString()
        }

        let trigger = UNCalendarNotificationTrigger(dateMatching: Self.triggerComponents(for: request.fireAt), repeats: false)
        let notification = UNNotificationRequest(
            identifier: Self.identifier(for: request.entryId),
            content: content,
            trigger: trigger
        )
        // Same identifier replaces in place — never a second delivery.
        try? await center.add(notification)
    }

    func cancel(entryIds: [UUID]) async {
        let identifiers = entryIds.map(Self.identifier(for:))
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func cancelAll() async {
        let pending = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(Self.identifierPrefix) }
        let delivered = await center.deliveredNotifications()
            .map(\.request.identifier)
            .filter { $0.hasPrefix(Self.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        center.removeDeliveredNotifications(withIdentifiers: delivered)
    }

    func pendingRequests() async -> [UUID: ReminderNotificationRequest]? {
        await center.pendingNotificationRequests().reduce(into: [:]) { result, request in
            let content = request.content
            guard let id = Self.entryId(fromIdentifier: request.identifier),
                  content.threadIdentifier == Self.threadIdentifier,
                  let occurrence = Self.occurrence(from: content.userInfo),
                  occurrence.entryId == id else { return }
            result[id] = ReminderNotificationRequest(
                entryId: id, fireAt: occurrence.fireAt, title: content.title,
                body: content.body, occurrence: occurrence
            )
        }
    }

    func pendingEntryIds() async -> Set<UUID> {
        let requests = await center.pendingNotificationRequests()
        return Set(requests.compactMap { Self.entryId(fromIdentifier: $0.identifier) })
    }
}

/// What the notification layer hands back to the app.
@MainActor
protocol ReminderEventReceiving: AnyObject {
    /// The user tapped a reminder notification — deep-link to that entry.
    func handleReminderTap(entryId: UUID)
    func handleReminderTap(entryId: UUID, occurrence: ReminderOccurrence?)
    /// A reminder came due while the app was in the foreground. Returns
    /// true when the app handled the presentation itself (in-app banner, or
    /// deliberate silence because the user is already on that entry).
    func handleForegroundDelivery(entryId: UUID) -> Bool
    func handleForegroundDelivery(entryId: UUID, occurrence: ReminderOccurrence?) -> Bool
}

extension ReminderEventReceiving {
    func handleForegroundDelivery(entryId: UUID, occurrence: ReminderOccurrence?) -> Bool {
        handleForegroundDelivery(entryId: entryId)
    }

    func handleReminderTap(entryId: UUID, occurrence: ReminderOccurrence?) {
        handleReminderTap(entryId: entryId)
    }
}

/// Buffers notification events until the app's reminder store exists.
///
/// A cold launch from a notification tap delivers the response before any
/// SwiftUI state is alive; holding the entry id here and replaying it on
/// attach is what makes that path land on the right entry every time.
@MainActor
final class ReminderNotificationBridge {

    static let shared = ReminderNotificationBridge()

    private weak var receiver: ReminderEventReceiving?
    private var bufferedTap: (UUID, ReminderOccurrence?)?

    /// The app always uses `shared`; the initializer is reachable so the
    /// buffer/replay behavior can be tested without global state.
    init() {}

    func attach(_ receiver: ReminderEventReceiving) {
        self.receiver = receiver
        if let (entryId, occurrence) = bufferedTap {
            bufferedTap = nil
            receiver.handleReminderTap(entryId: entryId, occurrence: occurrence)
        }
    }

    func detach(_ receiver: ReminderEventReceiving) {
        if self.receiver === receiver { self.receiver = nil }
    }

    func receiveTap(entryId: UUID, occurrence: ReminderOccurrence? = nil) {
        if let receiver {
            receiver.handleReminderTap(entryId: entryId, occurrence: occurrence)
        } else {
            bufferedTap = (entryId, occurrence)
        }
    }

    func receiveForegroundDelivery(entryId: UUID, occurrence: ReminderOccurrence? = nil) -> Bool {
        receiver?.handleForegroundDelivery(entryId: entryId, occurrence: occurrence) ?? true
    }
}

/// The notification-centre delegate. Installed at launch (before the first
/// frame) so a tap that cold-launched the app is never dropped.
final class ReminderNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {

    static let shared = ReminderNotificationDelegate()

    /// Call once, as early as possible in the launch sequence.
    static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    private func entryId(from notification: UNNotification) -> UUID? {
        if let raw = notification.request.content.userInfo[UserNotificationScheduler.entryIdKey] as? String,
           let id = UUID(uuidString: raw) {
            return id
        }
        return UserNotificationScheduler.entryId(fromIdentifier: notification.request.identifier)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        if let tap = ActivityPushDelivery.Tap.parse(userInfo) {
            LatencyDiagnostics.mark(.notificationTap)
            await ActivityPushDelivery.shared.receiveTap(tap)
            return
        }
        guard let entryId = entryId(from: response.notification) else { return }
        LatencyDiagnostics.mark(.notificationTap)
        let occurrence = UserNotificationScheduler.occurrence(from: response.notification.request.content.userInfo)
        await MainActor.run {
            ReminderNotificationBridge.shared.receiveTap(entryId: entryId, occurrence: occurrence)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        guard ActivityPushDelivery.Tap.parse(notification.request.content.userInfo) == nil,
              let entryId = entryId(from: notification) else { return [] }
        LatencyDiagnostics.mark(.reminderForeground)
        let occurrence = UserNotificationScheduler.occurrence(from: notification.request.content.userInfo)
        let handledInApp = await MainActor.run {
            ReminderNotificationBridge.shared.receiveForegroundDelivery(entryId: entryId, occurrence: occurrence)
        }
        // Kebab presents its own quiet in-app banner (or deliberately
        // nothing when the user is already on the entry) — never the system
        // banner on top of the app.
        return handledInApp ? [] : [.banner, .sound]
    }
}
