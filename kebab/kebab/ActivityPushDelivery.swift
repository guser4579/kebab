import Combine
import Foundation
import Supabase
import UIKit
import UserNotifications

/// Resolves opaque alerts under the active installation login and
/// handles background badge reconciliation independently of alert delivery.
@MainActor
final class ActivityPushDelivery: ObservableObject {
    static let shared = ActivityPushDelivery()
    nonisolated static let routeKey = "kebab.activity.route"
    static let badgeKey = "kebab.activity.badge"
    nonisolated static let receiptKey = "kebab.activity.receipt"
    static let identifierPrefix = "kebab.activity."

    nonisolated enum Tap: Equatable {
        case direct(UUID)
        case legacyReceipt(UUID)

        static func parse(_ userInfo: [AnyHashable: Any]) -> Self? {
            if let raw = userInfo[ActivityPushDelivery.routeKey] as? String, let id = UUID(uuidString: raw) {
                return .direct(id)
            }
            if let raw = userInfo[ActivityPushDelivery.receiptKey] as? String, let id = UUID(uuidString: raw) {
                return .legacyReceipt(id)
            }
            return nil
        }
    }

    nonisolated struct Target: Decodable {
        let entry_id: UUID
        let fire_at: Date?
        let reminder_created_at: Date?
    }

    @Published private(set) var tappedActivity: Tap?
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

    static var enabled: Bool {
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
            guard let binding = badge.nonce(for: viewer) else { return }
            let badgeBinding = settings.badgeSetting == .enabled ? binding : nil
            // A device opts in only after removing the legacy reminder
            // requests that were scheduled before it could receive a direct alert.
            await UserNotificationScheduler().cancelAll()
            guard supabase.auth.currentSession?.user.id == viewer,
                  badge.nonce(for: viewer) == binding else { return }
            _ = try? await supabase.rpc("notification_register_device_139", params: DeviceRegistration(
                device: deviceID, token: encoded, binding: binding, badgeBinding: badgeBinding
            )).execute()
        }
        registration = task
        await task.value
    }

    private nonisolated struct DeviceRegistration: Encodable, Sendable {
        let device: UUID
        let token: String
        let binding: UUID
        let badgeBinding: UUID?

        enum CodingKeys: String, CodingKey {
            case device = "p_device", token = "p_token", binding = "p_binding", badgeBinding = "p_badge_binding"
        }

        func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(device, forKey: .device)
            try values.encode(token, forKey: .token)
            try values.encode(binding, forKey: .binding)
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

    func binding(for viewer: UUID) -> UUID? { badge.nonce(for: viewer) }

    func resolve(_ tap: Tap, viewer: UUID, binding: UUID) async throws -> Target? {
        guard let supabase, supabase.auth.currentSession?.user.id == viewer,
              badge.nonce(for: viewer) == binding else { return nil }
        let target: Target?
        switch tap {
        case let .direct(route):
            let rows: [Target] = try await supabase.rpc("notification_resolve_direct_139", params: [
                "p_route": route.uuidString, "p_device": deviceID.uuidString, "p_binding": binding.uuidString,
            ]).execute().value
            target = rows.first
        case let .legacyReceipt(receipt):
            let rows: [MultiplayerActivity] = try await supabase.rpc(
                "notification_resolve_receipt_135", params: ["p_receipt": receipt.uuidString]
            ).execute().value
            target = rows.first?.entry_id.map { Target(entry_id: $0, fire_at: nil, reminder_created_at: nil) }
        }
        guard supabase.auth.currentSession?.user.id == viewer,
              badge.nonce(for: viewer) == binding else { return nil }
        return target
    }

    func receiveTap(_ tap: Tap) { tappedActivity = tap }

    func clearTap() { tappedActivity = nil }

    @discardableResult
    func clearSession() -> Task<Void, Never> {
        let clearing = badge.clear()
        tappedActivity = nil
        let center = UNUserNotificationCenter.current()
        Task {
            let identifiers = await center.deliveredNotifications().map(\.request.identifier)
                .filter { $0.hasPrefix(Self.identifierPrefix) }
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
        return clearing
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
        // A legacy group wake already in flight cannot schedule a second
        // local alert on an installation that now uses the direct transport.
        return .noData
    }
}
