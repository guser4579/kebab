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

    func acknowledge(_ acknowledgement: ReminderAcknowledgement) async throws -> Bool {
        let occurrence = acknowledgement.occurrence
        guard let owner, owner == occurrence.userId,
              supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
        return try await ReminderAcknowledgementResult.write(occurrence,
            dismissNote: acknowledgement.dismissedAt != nil, using: supabase).applied
    }

    private func write(id: UUID, reminder: EntryReminder?, changedAt: Date, scheduleChange: Bool) async throws {
        guard let owner, supabase.auth.currentSession?.user.id == owner else { throw CancellationError() }
        nonisolated struct Schedule: Encodable, Sendable {
            let fire_at: String
            let created_at: String
            let mode: ReminderMode
            let note: String?
            let acknowledged_at: Date?
            let note_dismissed_at: Date?

            init(_ reminder: EntryReminder) {
                fire_at = DatabaseTimestamp.microsecondString(reminder.fireAt)
                created_at = DatabaseTimestamp.microsecondString(reminder.createdAt)
                mode = reminder.mode
                note = reminder.note
                acknowledged_at = reminder.acknowledgedAt
                note_dismissed_at = reminder.noteDismissedAt
            }
        }
        nonisolated struct Parameters: Encodable, Sendable {
            let p_entry_id: UUID
            let p_changed_at: Date
            let p_reminder: Schedule?
            let p_schedule_change: Bool
            let p_expected_user: UUID
        }
        _ = try await supabase.rpc("write_entry_reminder_127", params: Parameters(
            p_entry_id: id, p_changed_at: changedAt, p_reminder: reminder.map(Schedule.init),
            p_schedule_change: scheduleChange, p_expected_user: owner
        )).execute()
    }
}

nonisolated struct ReminderAcknowledgementResult: Decodable, Sendable {
    let applied: Bool
    let receipt_id: UUID?

    static func write(_ occurrence: ReminderOccurrence, dismissNote: Bool,
                      using supabase: SupabaseClient) async throws -> Self {
        guard supabase.auth.currentSession?.user.id == occurrence.userId else { throw CancellationError() }
        struct Parameters: Encodable, Sendable {
            let p_entry_id: UUID
            let p_schedule_created_at: String
            let p_fire_at: String
            let p_dismiss_note: Bool
            let p_expected_user: UUID
        }
        let result: Self = try await supabase.rpc("acknowledge_entry_reminder_147", params: Parameters(
            p_entry_id: occurrence.entryId,
            p_schedule_created_at: DatabaseTimestamp.microsecondString(occurrence.createdAt),
            p_fire_at: DatabaseTimestamp.microsecondString(occurrence.fireAt),
            p_dismiss_note: dismissNote,
            p_expected_user: occurrence.userId
        )).execute().value
        guard supabase.auth.currentSession?.user.id == occurrence.userId else { throw CancellationError() }
        return result
    }
}
