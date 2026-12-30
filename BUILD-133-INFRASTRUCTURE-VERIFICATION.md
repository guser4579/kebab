# Kebab 1.0 (133) infrastructure verification

December 30, 2026. The [discovery audit and component inventory](INFRASTRUCTURE-AUDIT.md)
were committed at `8640624` before implementation. The branch
`codex/infrastructure-133` continues from Build 132 release record
`2c668c3fedd2238d815be4ae37d730df42088e72`. The archive was signed from
`1fa899471d70bdacca6c23e07c23a70dad7ec900`.

## Implemented foundations

- The existing header offset and Activity foreground roles are reusable
  `Style` values. A common Back control preserves the established surface
  footprints and supplies one explicit accessibility label.
- Roster and reaction attribution use the same loading, empty, and retry
  presentation. Existing sheet and reaction motion values live in
  `Style.Animation`. The sheet presenter still owns the single entrance
  haptic and the gesture and keyboard paths keep their existing behavior.
- `ActivityReplyTarget` identifies both the canonical root and the exact
  reply for preview resolution, exposure, and receipt lookup. The Activity
  store projects optimistic read, dismiss, and snooze through one
  suppression rule and redacts cached events through one model method.
  The 450 ms receipt exposure and 900 ms dot presentation remain independent.
- Native shared-activity fixtures bind the intended gateway and synthetic
  identities by variant. Typed receipt assertions verify exact content IDs
  and independent read state for three accounts.
- The loopback pagination counter includes the current All and scoped feed
  RPCs alongside the earlier feed routes. This correction is in the native
  fixture gateway and leaves the archived app bytes unchanged.
- The [decision ledger](MULTIPLAYER-DECISION-LEDGER.md) records ownership
  of these contracts. The [migration plan](INFRASTRUCTURE-PLAN.md) records
  motion rules, priorities, and decisions that still need approval.

## Automated verification

| Check | Result |
| --- | --- |
| Debug app suite | **343 passed in 32 suites.** [Result](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Debug.xcresult) · [Log](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/debug.log) |
| Release app suite | **342 passed in 32 suites.** The first attempt reached the Mac simulator process limit. A fresh run with fewer simulator processes passed. [Result](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Release-Verified.xcresult) · [Log](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/release-verified.log) |
| Local backend contracts | **Three passed.** Shared reply authorization, chronology, exact read, hide, delete, revocation and explicit resurface. Reaction idempotency and private reminder occurrences, including read, dismissal, Undo and snooze. [Shared activity](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/local-shared-activity.log) · [Reactions](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/local-reactions.log) · [Reminder cutover](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/local-reminders.log) |
| Hosted contract | **Passed on the current schema.** Authorized recipient and outsider observed **1/0** deliveries in each of three scoped Realtime checks. Exact replies and receipts, actor isolation, and revocation passed. The contract verified cleanup of all **4** synthetic accounts. [Log](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/hosted-shared-activity.log) |

## Native and rendered verification

**Ten native scenarios passed** on iPhone 17 Pro Max and the third-generation
iPhone SE. Legacy fixture numbers in the test names and evidence filenames
identify the fixtures. All cases exercised the Build 133 source.

| Area | Result and evidence |
| --- | --- |
| Shared feed and exact reads | Light-mode chronological movement deferred during scrolling. A shared root moved once at the live edge. Three accounts confirmed separate unread receipts. Activity and feed agreed after exact reply exposure. Back and interactive swipe-back restored the Activity group and scroll position. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Activity.mp4) · [Swipe-back recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Swipe.mp4) · [Exact nested reply](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Activity/131-activity-exact-nested-reply.png) · [Restored row](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Swipe/131-activity-swipe-back-restored-position.png) |
| Explicit resurface and history | The resurface count appeared offline, survived relaunch, and stayed correct after reconnect. Rapid scrolling triggered the next history request. The gateway observed a signed avatar request and zero per-row identity requests. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Resurface-Cold.mp4) · [Confirmed resurface](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Resurface-Cold/102-resurface-confirmed.png) · [Rapid history](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Resurface-Cold/102-rapid-history.png) |
| Offline and export | A queued offline reply survived relaunch, moved its root provisionally, and reconciled to one server reply. Send to AI showed retry while offline, then handed off authorized Markdown through native Share and Copy. [Offline reconciliation](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Activity/131-recovered-reply-once.png) · [Native Markdown share](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Activity/131-native-markdown-share.png) |
| Sheets and composer | Light-mode Entry Actions, Reminder, Share, collection actions, short-drag return, full drag and outside-tap dismissal. The email keyboard appeared and dismissed with its sheet. The composer scenario checked Reduce Motion, empty, focused, wrapped, attachment and sending states. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Sheets-Verified.mp4) · [Keyboard-visible Share](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Sheets-Verified/115-share-keyboard-light.png) · [Composer](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Sheets-Verified/123-composer-wrapped.png) · [Roster](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Activity/130-large-light-participants.png) |
| Collections | Dark-mode Reduce Motion with parent, child and metadata navigation, overflowing tabs, long independent labels and the shared selector. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Collections.mp4) · [Long breadcrumb](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Collections/126-both-long-dark.png) |
| Accessibility Large | Dark iPhone SE Activity previews remained distinct and opened the exact nested reply. Emoji picker search used the keyboard, and chips, attribution and private reminders remained readable. XCTest checked accessible element labels and values. [Activity recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Accessibility.mp4) · [Reply preview](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Accessibility/132-dark-accessibility-nested-preview.png) · [Reactions recording](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Native-Reactions-Verified.mp4) · [Attribution](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Reactions-Verified/127-attribution-dark.png) |

Rendered screenshots were inspected for shared headers, exact reply rows,
grouped previews, sheet actions and lookup content, dark collection breadcrumbs,
and Accessibility Large reaction controls. A comparison with Build 132 on
the dark iPhone SE confirmed the existing Back and Activity title placement,
avatar rails, preview wrapping and blue unread dots.
[Build 132 comparison screenshot](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Small/132-dark-accessibility-nested-preview.png).
Frames from the native recordings were also checked around shared feed scrolling,
the Reminder transition, and Share keyboard appearance and dismissal.

Initial reaction and sheet UI attempts stopped at expired or missing fixture
sign-ins. Fresh loopback fixtures supported the recorded runs. The original
pagination counter predated the current All feed RPC. The first rerun
confirmed paging with a cached avatar. The final cold run passed paging and
signed avatar loading with a fresh account and app installation.

## Signed artifact and remaining checks

Apple Distribution team `CPAS7LJ7Q5` signed bundle `com.sean.kebab`,
version **1.0 (133)**. The archive export and strict signature verification
passed. The IPA includes the hosted multiplayer flag and omits debug QA
bootstrap. Build 133 is a local signed candidate. Build 132 remains the
distributed TestFlight build.
[Archive](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/Kebab-1.0-133.xcarchive) ·
[IPA](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/export/kebab.ipa) ·
[Signing verification](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/ipa-verification.json) ·
[SHA-256](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/ipa-sha256.txt).

- Sean subsequently confirmed completion of physical-device verification for
  Build 133. This archive record's simulator assertions cover accessibility
  metadata and the entrance trigger. The device report did not itemize
  spoken VoiceOver traversal. See the
  [autonomy pilot verification](AUTONOMY-PILOT-VERIFICATION.md).
- The intermittent scroll-to-top new-entry count remains tracked for the
  separate bug audit. Count semantics, touch geometry, stale-state policy,
  and Markdown round-trip boundaries are listed in the migration plan.
- The separately named Product Vault Index, Design Standards, and Visual
  Polish Backlog and the live Refero connector were unavailable. The
  discovery audit identifies the release and saved sources used.
- The hosted verification ran against the existing deployment. The branch
  contains client, verification, and documentation changes.
