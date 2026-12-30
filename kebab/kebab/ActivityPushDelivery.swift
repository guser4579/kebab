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
    static let receiptKey = "kebab.activity.receipt"
    static let identifierPrefix = "kebab.activity."

    @Published private(set) var tappedReceipt: UUID?
    private var supabase: SupabaseClient?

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
        guard Self.enabled, let supabase, let viewer = supabase.auth.currentSession?.user.id,
              await UserNotificationScheduler().authorizationStatus().canDeliver,
              supabase.auth.currentSession?.user.id == viewer else { return }
        let encoded = token.map { String(format: "%02x", $0) }.joined()
        do {
            _ = try await supabase.rpc("notification_register_device_135", params: [
                "p_device": deviceID.uuidString, "p_token": encoded
            ]).execute()
        } catch {
            // Signup, permission and Activity Center work on older backends.
        }
    }

    func unregister(supabase: SupabaseClient) async {
        guard Self.enabled else { return }
        _ = try? await supabase.rpc("notification_unregister_device_135",
                                    params: ["p_device": deviceID.uuidString]).execute()
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    func receive(group: UUID, inBackground: Bool) async -> Bool {
        guard Self.enabled, inBackground, let supabase, let viewer = supabase.auth.currentSession?.user.id,
              await UserNotificationScheduler().authorizationStatus().canDeliver,
              supabase.auth.currentSession?.user.id == viewer else { return false }
        do {
            let rows: [MultiplayerActivity] = try await supabase.rpc(
                "notification_claim_group_135", params: ["p_group": group.uuidString, "p_device": deviceID.uuidString]
            ).execute().value
            guard let row = rows.first, let target = ActivityReplyPreview.Target(row),
                  let root = row.root_id, supabase.auth.currentSession?.user.id == viewer else { return false }

            let entries = EntryRepository(supabase: supabase, multiplayerEnabled: true)
            let subjects = try await entries.fetchEntries(ids: [target.entryID])
            guard let subject = subjects.first else { return false }
            let parents = try await entries.fetchEntries(ids: [subject.parent_id].compactMap { $0 })
            let presentation = ActivityReplyPreview.presentations(for: [target], from: subjects + parents)[row.id]
            guard let ownership = presentation?.ownership,
                  let current = try await resolve(row.id), current.read_at == nil,
                  current.dismissed_at == nil, (current.snoozed_until ?? .distantPast) <= .now,
                  supabase.auth.currentSession?.user.id == viewer else { return false }

            let actors = Set(rows.dropFirst().compactMap(\.actor?.person_id))
                .subtracting([row.actor?.person_id].compactMap { $0 }).count
            let action = NotificationCopy.action(for: rows, latest: current, viewer: viewer, ownership: ownership)
            let content = UNMutableNotificationContent()
            content.title = NotificationCopy.headline(actor: current.actor?.name, otherActors: actors, action: action)
            content.body = NotificationCopy.systemLine(presentation?.preview ?? "Open Kebab to view the update.")
            content.threadIdentifier = Self.identifierPrefix + root.uuidString.lowercased()
            content.sound = .default
            content.userInfo = [Self.receiptKey: row.id.uuidString]
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: Self.identifierPrefix + group.uuidString.lowercased(), content: content, trigger: nil
            ))
            return true
        } catch {
            return false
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
        guard let raw = userInfo[ActivityPushDelivery.groupKey] as? String,
              let group = UUID(uuidString: raw) else { return .noData }
        let delivered = await ActivityPushDelivery.shared.receive(group: group, inBackground: application.applicationState != .active)
        return delivered ? .newData : .noData
    }
}
