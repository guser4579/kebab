# Activity Center hardening

## Baseline and findings

The source baseline is signed Build 127 commit `ba9ffe6aa68508efb44d07de82e134336f9714ac`.
The review used the Habit and Humane Product Design Brief, Multiplayer
Technical Brief and Decision Ledger, Engineering Handoff, Activity Center
discovery, reactions audit, and release status. The exact Product Vault Index
and Visual Polish Backlog were unavailable. Refero did not expose a connected
tool in this session and its endpoint returned HTTP 401.

Apple recommends concise notification text, opening the related content,
and avoiding duplicates. Linear separates reminder scheduling from snoozing
the inbox receipt. Todoist makes the schedule and related task explicit.
Craft keeps inline reactions attached to their exact subject. Kebab's existing
Activity rows and contextual sheet set the visual direction.
[Apple notifications](https://developer.apple.com/design/human-interface-guidelines/notifications/) ·
[Apple notification grouping](https://developer.apple.com/documentation/watchos-apps/grouping-notifications) ·
[Linear Inbox](https://linear.app/docs/inbox) ·
[Todoist reminders](https://www.todoist.com/help/todoist/features/introduction-to-reminders-9PezfU) ·
[Craft comments and notifications](https://support.craft.do/en/introduction/navigation/comments).

- A foreground tick or Realtime revision changes SwiftUI's task identity.
  That cancels the active fetch, while the next fetch replaces its request
  token. Pull-to-refresh starts another fetch rather than joining it. Before
  rows are applied, cancellation has no terminal presentation. Old snapshots
  also set the same flag as an authoritative decoded page, and loading,
  failure, pagination, and empty-state visibility are inferred independently.
  The correction gives the store ownership of a shared request, renders
  explicit states, and applies a decoded response under its original account
  and generation. Empty and failure status must stay reachable even when an
  old scroll anchor disappears.
- The hosted ledger records the reminder Activity rollout at **December 30,
  2026, 8:48:22 a.m. ET** (`2026-12-30T13:48:22Z`). The hosted audit
  observed 51 schedules and 49 receipts due at or before that moment.
  Materialization currently scans every overdue retained schedule, and the
  clear/edit trigger can materialize an older occurrence again. Both paths
  need the same strict server cutoff. Existing historical receipts are
  suppressed in the page, badge, and row actions while schedules stay intact.
- Activity opens mark receipt IDs read. System taps carry only an entry ID,
  so they can acknowledge the current schedule without identifying the
  original receipt after rescheduling. New local requests will carry the
  existing schedule tuple. An account-scoped durable outbox will replay the
  exact receipt acknowledgment. Activity and system notifications will
  share note-first copy.
- The unread dot uses fixed top padding. Feed and detail add spacers above
  reactions while comments add their spacer beneath the chips. A shared
  reaction layout will own equal spacing on both sides, 4-point internal
  padding, and a separate accessible hit area. The supplied SVG replaces
  the existing buildup.
- Build 127 has a single SwiftUI soft-impact presentation trigger at 0.65.
  Increase the intensity to 0.80, the same 0.15 increment used by Build 126,
  with the same presenter sequence and system delivery.
