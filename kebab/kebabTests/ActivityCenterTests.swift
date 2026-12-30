import Foundation
import Testing
@testable import kebab

struct ActivityCenterTests {
    private func row(root: UUID?, kind: String = "reply_added", date: Date,
                     read: Bool = false, request: UUID? = nil) -> MultiplayerActivity {
        MultiplayerActivity(id: UUID(), kind: kind, entry_id: UUID(), created_at: date, read_at: read ? date : nil,
                            actor: nil, root_id: root, root_label: nil, request_id: request,
                            dismissed_at: nil, snoozed_until: nil)
    }

    @Test func groupsByRootAndTakesPendingDecisionsOutOfOrdinaryHistory() {
        let date = Date(timeIntervalSince1970: 1000)
        let root = UUID()
        let first = row(root: root, date: date, read: true)
        let newer = row(root: root, date: date.addingTimeInterval(3))
        let separateRoot = row(root: UUID(), date: date.addingTimeInterval(2))
        let resolvedRequest = row(root: nil, kind: "access_requested", date: date, request: UUID())
        let pendingID = UUID()
        let pending = row(root: nil, kind: "access_requested", date: date, request: pendingID)
        let groups = ActivityGroup.groups([first, newer, separateRoot, resolvedRequest, pending],
                                          scope: .inbox, at: date, pendingRequests: [pendingID])
        #expect(groups.count == 3)
        #expect(groups.first?.rows.map(\.id) == [newer.id, first.id])
        #expect(groups.first?.unread == true)
        #expect(groups.contains { $0.latest.id == resolvedRequest.id })
        #expect(!groups.contains { $0.latest.id == pending.id })
    }

    @Test func readDismissUndoAndSnoozePreserveReadStateAndExactTargets() {
        let now = Date(timeIntervalSince1970: 1000)
        let source = row(root: UUID(), date: now)
        let read = ActivityChange(id: UUID(), notificationIDs: [source.id], action: .read, date: now, snoozedUntil: nil)
        let dismiss = ActivityChange(id: UUID(), notificationIDs: [source.id], action: .dismiss, date: now, snoozedUntil: nil)
        let undo = ActivityChange(id: UUID(), notificationIDs: [source.id], action: .restore, date: now, snoozedUntil: nil)
        let reviewed = read.applying(to: source)
        let dismissed = dismiss.applying(to: reviewed)
        #expect(ActivityGroup.groups([dismissed], scope: .inbox, at: now).isEmpty)
        #expect(ActivityGroup.groups([dismissed], scope: .dismissed, at: now).first?.latest.entry_id == source.entry_id)
        #expect(undo.applying(to: dismissed) == reviewed)
        let expiry = now.addingTimeInterval(900)
        let snooze = ActivityChange(id: UUID(), notificationIDs: [source.id], action: .snooze, date: now, snoozedUntil: expiry)
        let postponed = snooze.applying(to: reviewed)
        #expect(ActivityGroup.groups([postponed], scope: .snoozed, at: now).count == 1)
        #expect(ActivityGroup.groups([postponed], scope: .inbox, at: expiry).first?.unread == false)
    }

    @Test func tomorrowUsesLocalWallClockAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 16)))
        let tomorrow = try #require(ActivityChange.tomorrow(from: date, calendar: calendar))
        #expect(calendar.component(.day, from: tomorrow) == 8)
        #expect(calendar.component(.hour, from: tomorrow) == 9)
    }
}
