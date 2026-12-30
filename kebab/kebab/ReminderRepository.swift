import Foundation
import Supabase

/// Durable reminder schedules. The versioned projection includes private
/// schedules on shared content and retains the legacy table for older apps.
final class ReminderRepository: ReminderSyncing {
    private let supabase: SupabaseClient
    private let owner: UUID?

    init(supabase: SupabaseClient) {
        self.supabase = supabase
        owner = supabase.auth.currentSession?.user.id
    }

    func fetchAll() async throws -> [EntryReminder] {
        guard let owner, supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
        let rows: [EntryReminder] = try await supabase.rpc("entry_reminders_127").execute().value
        guard supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
        return rows
    }

    func upsert(_ reminder: EntryReminder) async throws {
        try await upsert(reminder, changedAt: .now, scheduleChange: true)
    }

    func delete(entryId: UUID) async throws {
        try await delete(entryId: entryId, changedAt: .now)
    }

    func upsert(_ reminder: EntryReminder, changedAt: Date, scheduleChange: Bool) async throws {
        try await write(id: reminder.entryId, reminder: reminder, changedAt: changedAt, scheduleChange: scheduleChange)
    }

    func delete(entryId: UUID, changedAt: Date) async throws {
        try await write(id: entryId, reminder: nil, changedAt: changedAt, scheduleChange: true)
    }

    private func write(id: UUID, reminder: EntryReminder?, changedAt: Date, scheduleChange: Bool) async throws {
        guard let owner, supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
        nonisolated struct Parameters: Encodable, Sendable {
            let p_entry_id: UUID
            let p_changed_at: Date
            let p_reminder: EntryReminder?
            let p_schedule_change: Bool
            let p_expected_user: UUID
        }
        _ = try await supabase.rpc("write_entry_reminder_127", params: Parameters(
            p_entry_id: id, p_changed_at: changedAt, p_reminder: reminder, p_schedule_change: scheduleChange, p_expected_user: owner
        )).execute()
    }
}
