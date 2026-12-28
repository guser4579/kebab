import Foundation
import Supabase

/// Realtime only selects what to refresh through authorized canonical reads.
@MainActor
struct MultiplayerRealtimeInvalidator {
    let supabase: SupabaseClient

    func run(userID: UUID, onInvalidation: @escaping @MainActor (UUID?) -> Void) async {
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

        do {
            try await channel.subscribeWithError()
            guard !Task.isCancelled, supabase.auth.currentSession?.user.id == userID else {
                await supabase.removeChannel(channel)
                return
            }

            // Close the subscribe/reconnect race with a canonical refresh.
            onInvalidation(nil)
            for await event in inserts {
                guard !Task.isCancelled,
                      supabase.auth.currentSession?.user.id == userID else { break }
                let subject = event.record["kind"]?.stringValue == "content_changed"
                    ? event.record["subject_id"]?.stringValue.flatMap(UUID.init(uuidString:)) : nil
                onInvalidation(subject)
            }
        } catch {
            // Polling remains active. Subscription failures never switch the
            // app to a mock or relax any authorization path.
        }

        await supabase.removeChannel(channel)
    }
}
