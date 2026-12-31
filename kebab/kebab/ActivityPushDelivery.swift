import Combine
import Foundation
import Supabase
import UIKit
import UserNotifications

/// A wakeup carries only an opaque delivery-group ID. No actor or content
/// can be displayed until the current authenticated account claims it.
@MainActor
final class ActivityPushDelivery: ObservableObject {
    static let shared = ActivityPushDelivery()
    static let groupKey = "kebab.activity.group"
    static let badgeKey = "kebab.activity.badge"
    static let receiptKey = "kebab.activity.receipt"
    static let identifierPrefix = "kebab.activity."

    @Published private(set) var tappedReceipt: UUID?
    private var supabase: SupabaseClient?
    private let badge = ActivityIconBadge()
    private var registration: Task<Void, Never>?

    private var deviceID: UUID {
        let key = "kebab.notification.installation"
        if let stored = UserDefaults.standard.string(forKey: key), let id = UUID(uuidString: stored) {
            return id
        }
        let id = UUID()
        UserDefaults.standard.set(id.uuidString, forKey: key)
        return id
    }

    private static var enabled: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "KebabActivityPushEnabled") as? String) == "YES"
    }

    func configure(_ supabase: SupabaseClient) {
        self.supabase = supabase
    }

    func activateBadge(viewer: UUID) {
        badge.activate(viewer: viewer)
    }

    func refreshBadge() async throws -> Int? {
        guard let supabase, let viewer = supabase.auth.currentSession?.user.id else { return nil }
        let started = LatencyDiagnostics.clock.now
        let refreshed = try await badge.reconcile(viewer: viewer) {
            let count: Int = try await supabase.rpc("multiplayer_activity_unread_count_137").execute().value
            guard supabase.auth.currentSession?.user.id == viewer else { throw CancellationError() }
            return count
        }
        if refreshed != nil { LatencyDiagnostics.mark(.badgeReconciled, since: started) }
        return refreshed
    }

    func receiveBadgeWake(_ binding: UUID) async -> Bool {
        // On a background cold launch Auth may still be restoring its session.
        guard Self.enabled, let supabase, let session = try? await supabase.auth.session,
              badge.nonce(for: session.user.id) == binding,
              supabase.auth.currentSession?.user.id == session.user.id else { return false }
        return (try? await refreshBadge()) != nil
    }

    func reconcilePermission() async {
        guard Self.enabled, let supabase, let viewer = supabase.auth.currentSession?.user.id else { return }
        let permission = await UserNotificationScheduler().authorizationStatus()
        guard supabase.auth.currentSession?.user.id == viewer else { return }
        if permission.canDeliver {
            UIApplication.shared.registerForRemoteNotifications()
        } else {
            await unregister(supabase: supabase)
        }
    }

    func register(token: Data) async {
        guard Self.enabled, let supabase, let viewer = supabase.auth.currentSession?.user.id else { return }
        let encoded = token.map { String(format: "%02x", $0) }.joined()
        let previous = registration
        let task = Task {
            await previous?.value
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            guard ReminderAuthorization(settings).canDeliver,
                  supabase.auth.currentSession?.user.id == viewer else { return }
            let binding = settings.badgeSetting == .enabled ? badge.nonce(for: viewer) : nil
            do {
                _ = try await supabase.rpc("notification_register_device_137", params: DeviceRegistration(
                    device: deviceID, token: encoded, badgeBinding: binding
                )).execute()
            } catch let error as PostgrestError where error.code == "PGRST202" {
                // Keep grouped alerts available while an older backend rolls forward.
                _ = try? await supabase.rpc("notification_register_device_135", params: [
                    "p_device": deviceID.uuidString, "p_token": encoded
                ]).execute()
            } catch { }
        }
        registration = task
        await task.value
    }

    private nonisolated struct DeviceRegistration: Encodable, Sendable {
        let device: UUID
        let token: String
        let badgeBinding: UUID?

        enum CodingKeys: String, CodingKey {
            case device = "p_device", token = "p_token", badgeBinding = "p_badge_binding"
        }

        func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(device, forKey: .device)
            try values.encode(token, forKey: .token)
            try values.encode(badgeBinding, forKey: .badgeBinding)
        }
    }

    func unregister(supabase: SupabaseClient) async {
        guard Self.enabled else { return }
        let viewer = supabase.auth.currentSession?.user.id
        let previous = registration
        let task = Task {
            await previous?.value
            guard supabase.auth.currentSession?.user.id == viewer else { return }
            _ = try? await supabase.rpc("notification_unregister_device_135",
                                        params: ["p_device": deviceID.uuidString]).execute()
            if supabase.auth.currentSession?.user.id == viewer {
                UIApplication.shared.unregisterForRemoteNotifications()
            }
        }
        registration = task
        await task.value
    }

    func receive(group: UUID, inBackground: Bool) async -> Bool {
        guard Self.enabled, inBackground, let supabase, let viewer = supabase.auth.currentSession?.user.id,
              await UserNotificationScheduler().authorizationStatus().canDeliver,
              supabase.auth.currentSession?.user.id == viewer else { return false }
        let started = LatencyDiagnostics.clock.now
        do {
            let rows: [MultiplayerActivity] = try await supabase.rpc(
                "notification_claim_group_135", params: ["p_group": group.uuidString, "p_device": deviceID.uuidString]
            ).execute().value
            guard let row = rows.first, let target = ActivityReplyPreview.Target(row),
                  let root = row.root_id, supabase.auth.currentSession?.user.id == viewer else { return false }

            guard let snapshot = try await presentationContext(for: target, using: supabase),
                  let presentation = ActivityReplyPreview.presentations(for: [target], from: snapshot.entries)[row.id],
                  let ownership = presentation.ownership,
                  supabase.auth.currentSession?.user.id == viewer else { return false }
            let current = snapshot.receipt

            let actors = Set(rows.dropFirst().compactMap(\.actor?.person_id))
                .subtracting([row.actor?.person_id].compactMap { $0 }).count
            let action = NotificationCopy.action(for: rows, latest: current, viewer: viewer, ownership: ownership)
            let content = UNMutableNotificationContent()
            content.title = NotificationCopy.headline(actor: current.actor?.name, otherActors: actors, action: action)
            content.body = NotificationCopy.systemLine(presentation.preview ?? "Open Kebab to view the update.")
            content.threadIdentifier = Self.identifierPrefix + root.uuidString.lowercased()
            content.sound = .default
            content.userInfo = [Self.receiptKey: row.id.uuidString]
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: Self.identifierPrefix + group.uuidString.lowercased(), content: content, trigger: nil
            ))
            LatencyDiagnostics.mark(.localAlertScheduled, since: started)
            return true
        } catch {
            return false
        }
    }

    private struct PresentationContext: Decodable {
        let receipt: MultiplayerActivity
        let entries: [Entry]
    }

    private func presentationContext(for target: ActivityReplyPreview.Target, using supabase: SupabaseClient)
        async throws -> PresentationContext? {
        do {
            return try await supabase.rpc("notification_presentation_138", params: [
                "p_receipt": target.notificationID.uuidString
            ]).execute().value
        } catch let error as PostgrestError where error.code == "PGRST202" {
            let repository = EntryRepository(supabase: supabase, multiplayerEnabled: true)
            let entries = try await repository.fetchEntries(ids: [target.entryID])
            guard let entry = entries.first else { return nil }
            let parent = try await repository.fetchEntries(ids: [entry.parent_id].compactMap { $0 })
            guard let receipt = try await resolve(target.notificationID),
                  receipt.read_at == nil, receipt.dismissed_at == nil,
                  (receipt.snoozed_until ?? .distantPast) <= .now else { return nil }
            return PresentationContext(receipt: receipt, entries: entries + parent)
        }
    }

    func resolve(_ receipt: UUID) async throws -> MultiplayerActivity? {
        guard let supabase, let viewer = supabase.auth.currentSession?.user.id else { return nil }
        let rows: [MultiplayerActivity] = try await supabase.rpc(
            "notification_resolve_receipt_135", params: ["p_receipt": receipt.uuidString]
        ).execute().value
        guard supabase.auth.currentSession?.user.id == viewer else { return nil }
        return rows.first
    }

    func receiveTap(_ receipt: UUID) { tappedReceipt = receipt }

    func clearTap() { tappedReceipt = nil }

    func clearSession() {
        badge.clear()
        tappedReceipt = nil
        let center = UNUserNotificationCenter.current()
        Task {
            let identifiers = await center.deliveredNotifications().map(\.request.identifier)
                .filter { $0.hasPrefix(Self.identifierPrefix) }
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
    }
}

final class NotificationAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await ActivityPushDelivery.shared.register(token: deviceToken) }
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async
        -> UIBackgroundFetchResult {
        if let raw = userInfo[ActivityPushDelivery.badgeKey] as? String, let binding = UUID(uuidString: raw) {
            LatencyDiagnostics.mark(.wakeReceived)
            return await ActivityPushDelivery.shared.receiveBadgeWake(binding) ? .newData : .noData
        }
        guard let raw = userInfo[ActivityPushDelivery.groupKey] as? String,
              let group = UUID(uuidString: raw) else { return .noData }
        LatencyDiagnostics.mark(.wakeReceived)
        let delivered = await ActivityPushDelivery.shared.receive(group: group, inBackground: application.applicationState != .active)
        if delivered { _ = try? await ActivityPushDelivery.shared.refreshBadge() }
        return delivered ? .newData : .noData
    }
}
