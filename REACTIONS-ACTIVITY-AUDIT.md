# Emoji reactions and Activity Center

Build 127 continues from `codex/collection-126` at
`63ba2980e61b794666141f451c4207afe083c867`.

## Discovery and reference decisions

The governing sources were the Habit and Humane Product Design Brief,
Multiplayer Technical Brief, Multiplayer Decision Ledger, Engineering Handoff,
Activity Center and Shared Entry Discovery, and the Build 125 and 126 release
records. Build 126 supplied the production sheet, feed, and collection reference.
The Product Vault Index and Visual Polish Backlog were unavailable in the local
mirror and the connected Drive.

Refero MCP returned HTTP 401. The six supplied Refero references were available
as user-provided findings, without direct access to their screens or flows.
Linear and Craft remained the interaction references. Linear's public guidance
covers reacting to exact replies and notifying their authors. Craft's covers
toggling a chip, long-pressing for attribution, and navigating to the relevant
content from an inbox. Linear's inbox documentation distinguishes a scheduled
reminder from snoozing an existing notification. Kebab uses the existing
contextual sheet for both picking and attribution.
[Linear comments and reactions](https://linear.app/docs/comment-on-issues) ·
[Linear's reaction notifications](https://linear.app/changelog/2020-07-08-emoji-reactions) ·
[Craft comments and notifications](https://support.craft.do/en/introduction/navigation/comments) ·
[Linear Inbox](https://linear.app/docs/inbox).

The Emil Kowalski Design Engineering, Audit, Gesture-Driven UI, and Improving
Animations references guided the short opacity and count feedback, interruptible
sheet presentation, and Reduce Motion behavior. The picker retains the same
sheet presenter through quick selection, browsing, and search.
[Great Animations](https://emilkowal.ski/ui/great-animations) ·
[You Don’t Need Animations](https://emilkowal.ski/ui/you-dont-need-animations).

## Architecture

- An entry or comment uses its canonical entry ID. The exact target holds one
  row per user and fully qualified Unicode emoji. A desired-state write uses a
  durable client mutation ID, and retries replay the prior result. The app
  shares the same account-scoped store across feed, collection, Search, and
  thread views. A saved local journal reapplies pending intent and drains it
  in order, without writing reaction data into entry snapshots.
- Inline chips wrap and keep their historical first-added order until their
  count reaches zero. Picker recents are stored on the device. The bundled
  Unicode 17 catalog supplies names, categories, and complete emoji sequences.
  SwiftUI uses one shared contextual sheet and the existing profile rail.
- Activity Center groups reaction receipts by the exact item. Only its author
  receives a collaborator's new contribution. Deactivation hides a receipt
  and marks its deduplication record read. Reactivating that same contributor's
  emoji cannot make the original receipt unread. Existing Activity Center
  row actions operate on the IDs visible when the action was taken.
- Reminder schedules remain account-owned and retain the existing local
  system notifications. A private companion schedule slot lets collaborators
  set independent reminders on the same entry while preserving the older
  upsert contract. Activity reads reconcile due occurrences by user, entry,
  creation time, and fire time. Delivered occurrences survive app termination,
  missing notifications, and later editing or clearing. A reconnecting
  cancellation carries the original intent time so activity reconciles even
  if another device saw the old schedule before learning of the cancellation.
  Inbox snooze changes only the receipt.
- The new page and unread functions reuse the existing Activity Center
  navigation, cursor, actions, and reply-cue paths. The disk snapshot redacts
  actor identity, reaction glyphs, previews, and reminder notes. Server
  reads check current account and exact subject/root access. Realtime
  transports a scoped invalidation and the client reloads the authorized
  aggregate for that target. The existing foreground sync cadence is the
  fallback if the subscription is unavailable.

## Hosted safety and compatibility

The additive migration `20261231230000_reactions_activity_127.sql` was applied
as hosted version `20261230134822`. It adds private tables, Unicode reference
data, reminder lifecycle triggers, versioned RPCs, and reaction signal metadata.
The legacy Activity Center RPCs, historical fire and resurface data, existing
reminder schedules, and the read-only web companion retain their existing
contracts.

The hosted baseline was catalog and aggregate inventory, with 11 active users
and 51 schedules. The post-verification active-user and schedule totals matched.
Fixture retirement followed the existing hosted cleanup flow. Historical
fixture tombstones remain subject to that flow's existing retention semantics.
[Hosted migration receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-migration-receipt.json) ·
[Local contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/local-contract-final.log) ·
[Hosted reaction and reminder contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-reactions-contract.log) ·
[Build 125 Activity regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-activity-125-regression.log) ·
[Hosted multiplayer regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-multiplayer-regression.log).

## Verification and limitations

The simulator checks cover quick and full selection, keyboard search, attribution,
exact comment reactions, wrapped chips, Activity Center opening and Back, a
missed reminder with its note, and an offline reaction surviving relaunch.
See the Build 127 section in [MULTIPLAYER-STATUS.md](/Users/seanforquer/Documents/Codex/Kebab-Reactions-127/MULTIPLAYER-STATUS.md)
for the final device matrix, recordings, archive, and distribution status.

Spoken VoiceOver and physical device haptics require an available iPhone.
Offline devices keep local schedules and queued changes. A distinct device
cannot know about a cancellation made while the originating device is offline
until it synchronizes. Server reconciliation removes the stale occurrence
when that intent arrives. The new Activity Center reminder history is populated
from schedules still retained at rollout.
