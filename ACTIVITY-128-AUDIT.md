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
  and generation. A 12-second per-page deadline bounds the loading state
  when the transport stalls or the app moves through the background.
  Timeouts show Retry and preserve an existing page. An expired request
  and an authorized empty page have distinct states. Status stays
  visible when an old scroll anchor disappears.
- The hosted ledger records the reminder Activity rollout at **December 30,
  2026, 8:48:22 a.m. ET** (`2026-12-30T13:48:22Z`). The hosted audit
  observed 49 receipts due at or before that moment. All 49 still exist
  after rollout. The post-deploy inventory included 11 active users and
  54 records across the two reminder schedule tables.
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
  the previous reaction icon.
- Build 127 has a single SwiftUI soft-impact presentation trigger at 0.65.
  Increase the intensity to 0.80, the same 0.15 increment used by Build 126,
  with the same presenter sequence and system delivery.

## Hosted verification

The additive migration `20270101000000_reminder_activity_cutover_128.sql`
was applied locally, replayed, and recorded on the hosted project as
`20261230150521` under `kebab_reminder_activity_cutover_128_d384223d37c4`.
It replaces existing RPC implementations in place and adds the authenticated
exact-occurrence read RPC. Historical schedules and their materialized
receipts remain stored. The change does not require replacing a client build
already in TestFlight.

The dedicated local and hosted contracts checked the exact boundary and
a September-created schedule transitioning from future to due, repeat page
requests, note and entry preview, a replacement occurrence, idempotent read,
dismiss and restore, snooze, private notes, mismatched accounts, and
revocation. The hosted Build 127 reaction contract and broader hosted
four-account multiplayer contract passed, including Realtime isolation and
private signed media. All hosted synthetic accounts used for verification
were cleaned up.

## Notification compatibility

Build 128 includes the schedule creation and fire times and the viewer in
new notification payloads. When the app can refresh existing scheduled
requests, it replaces those requests in place with the new payload and copy.
Already delivered notifications from older builds can open the entry,
but their entry-only payload cannot identify an exact Activity receipt.
The store will not infer an occurrence from that payload. iOS scheduling,
same-entry request replacement, and independent Activity snoozing continue.

## Native reproduction and repair

On iPhone 17 Pro Max, the Build 127 client opened a cold inbox while the
fixture delayed each Activity page by 17 seconds. A pull followed by four
background and foreground transitions displaced four requests in the
controlled run. The screen still showed only a loading indicator after the
first response window. Activity recovered when the interruption ended.

On an intermediate Build 128 candidate, logs confirmed that Retry decoded
and applied two rows, while the simulator still displayed an empty
viewport. The final layout keeps the scroll area sized while the inbox is
empty, keeps status and history independent of the lazy row layout, and
explicitly returns the scroll position to the top when the first rows
arrive. Refreshing an existing list retains its scroll view. The replay
then displayed Retry and rendered the two reminder rows after one tap.
A separate native run verified a malformed response, Retry, the two
reminder formats and post-cutover eligibility, opening an exact receipt,
and an offline relaunch retaining authorized row structure. Offline
snapshots continue to redact profiles and previews until a new authorized
page is fetched. Exact-comment navigation and Back restored the tested
Activity row position.

The dot is centered on the complete row. A pixel check of the light
sample measured differences of 0.26 and 0.10 pixels against the centered
overflow actions at the 1,000-pixel preview scale. The dark Accessibility
Large simulator also rendered the same alignment. Entry and multiline
comment captures show the shared reaction spacing, 4-point pill padding,
wrapped chips, and the supplied action asset. UIKit touch targets remain at
least 44 points. The haptic remains a single centrally controlled soft
impact at 0.80. Simulator tests observed the entrance sequence under
standard and reduced motion. Physical feel and spoken VoiceOver remain
unverified without a physical device. The system notification tap was
verified through occurrence encoding and the hosted receipt contract.
A physical tap from iOS Notification Center was unavailable.

[Build 127 reproduction](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Before-ColdForeground.mp4) ·
[Build 128 recovery](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Large-Scroll.mp4) ·
[Light reminders and unread dots](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/after-light-reminders.png) ·
[Unread dot pixel measurements](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/unread-dot-pixel-check.txt) ·
[Dark Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/dark-ax-reminders.png) ·
[Entry attachment and reactions](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/native-entry-photo-reactions.png) ·
[Multiline reply reactions](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/native-thread-comment-reactions.png).
