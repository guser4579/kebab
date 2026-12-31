import Foundation
import Supabase

/// Realtime only selects what to refresh through authorized canonical reads.
@MainActor
struct MultiplayerRealtimeInvalidator {
    let supabase: SupabaseClient
    enum Signal {
        case checklist(UUID)
        case reaction(UUID)
        case accessChanged(UUID)
        case roster
        case replyReceipt
        case reminderReceipt
        case general(UUID?)
    }

    func run(userID: UUID, onConnectionChange: @escaping @MainActor (Bool) -> Void = { _ in },
             onInvalidation: @escaping @MainActor (Signal) -> Void) async {
        guard supabase.auth.currentSession?.user.id == userID else { return }

        // A user-specific topic prevents a channel configured for an old
        // session from being reused during a rapid account switch.
        let channel = supabase.channel("multiplayer-signals-\(userID.uuidString.lowercased())")
        let inserts = channel.postgresChange(
            InsertAction.self,
            schema: "public",
            table: "multiplayer_realtime_signals",
            filter: .eq("user_id", value: userID)
        )

        let status = channel.statusChange
        let monitor = Task {
            var wasSubscribed = false
            for await value in status {
                guard !Task.isCancelled, supabase.auth.currentSession?.user.id == userID else { break }
                let subscribed = value == .subscribed
                if subscribed && !wasSubscribed {
                    LatencyDiagnostics.mark(.realtimeSubscribed, since: LatencyDiagnostics.launchStart)
                    // The channel can resubscribe without restarting this
                    // task. Catch up after every gap, including the first.
                    onInvalidation(.general(nil))
                }
                wasSubscribed = subscribed
                onConnectionChange(subscribed)
            }
        }
        defer {
            monitor.cancel()
            onConnectionChange(false)
        }

        do {
            try await channel.subscribeWithError()
            guard !Task.isCancelled, supabase.auth.currentSession?.user.id == userID else {
                await supabase.removeChannel(channel)
                return
            }

            for await event in inserts {
                guard !Task.isCancelled,
                      supabase.auth.currentSession?.user.id == userID else { break }
                LatencyDiagnostics.realtime(commit: event.commitTimestamp)
                let kind = event.record["kind"]?.stringValue
                let target = event.record["subject_id"]?.stringValue.flatMap(UUID.init(uuidString:))
                if event.record["reminder_only_139"]?.boolValue == true {
                    onInvalidation(.reminderReceipt)
                    continue
                }
                if kind == "membership_changed", let target {
                    onInvalidation(.accessChanged(target))
                    continue
                }
                if let target, event.record["reaction_only"]?.boolValue == true {
                    onInvalidation(.reaction(target))
                    continue
                }
                if event.record["roster_only"]?.boolValue == true {
                    onInvalidation(.roster)
                    continue
                }
                if event.record["reply_receipt_only"]?.boolValue == true {
                    onInvalidation(.replyReceipt)
                    continue
                }
                let subject = kind == "content_changed" ? target : nil
                if let subject, event.record["checklist_only"]?.boolValue == true {
                    onInvalidation(.checklist(subject))
                } else {
                    onInvalidation(.general(subject))
                }
            }
        } catch {
            // Polling remains active. Subscription failures never switch the
            // app to a mock or relax any authorization path.
        }

        await supabase.removeChannel(channel)
    }
}
