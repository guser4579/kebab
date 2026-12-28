import Foundation
import Supabase

/// Realtime is only a wake-up signal. The signal row is never decoded or
/// rendered; every event causes a fresh, authorized read of canonical data.
@MainActor
struct MultiplayerRealtimeInvalidator {
    let supabase: SupabaseClient

    func run(userID: UUID, onInvalidation: @escaping @MainActor () -> Void) async {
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
            onInvalidation()
            for await _ in inserts {
                guard !Task.isCancelled,
                      supabase.auth.currentSession?.user.id == userID else { break }
                onInvalidation()
            }
        } catch {
            // Polling remains active. Subscription failures never switch the
            // app to a mock or relax any authorization path.
        }

        await supabase.removeChannel(channel)
    }
}
