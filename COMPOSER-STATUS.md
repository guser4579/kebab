# Carousel end alignment and reminder editing in build 112

Branch `codex/composer-112` starts at `deb61cce818383b15cc643c6d3661d1a38f2d538`.

Multi-photo galleries start at the body-text edge. The viewport spans the
row, so an early swipe still brings the first photo to the left screen
edge. The shared card layout aligns the last photo at maximum scroll to
the ellipsis artwork’s visible right edge. The trailing space is part of
the scrolling content and leaves a 22-point gutter on the current card.
Ancestor rows with a hidden action use the same alignment. Tile dimensions,
spacing, corners, photo viewer, and the inline single-photo layout are
preserved.

Tapping blue reminder metadata opens the current reminder’s timing step
with the saved date and time. The note is prefilled at the next step.
Random reminders open their existing confirmation and keep the saved time
private. The three-dot action and post-capture shortcut still open the
preset choices. The feed, search and lenses, entry detail, and focused
thread use the same sheet host and the existing save and remove actions.

The complete Debug and Release suites passed with 297 and 296 tests,
respectively. The three-account hosted regression passed for sharing,
signed media, Activity Center, reply ordering, Realtime access, idempotency,
author edits, and tombstones. All three hosted fixtures were cleaned up.
Hosted verification used the existing backend.

Simulator QA covered feed, detail, shared posts, comments, nested replies,
focus changes, and inline single photos at regular and accessibility text
sizes, including iPhone SE at Accessibility Large. Pixel checks on the shared, comment, focused reply, and dark feed
screenshots put the last tile and dot on the same pixel column, with
44 px of gutter on iPhone SE and 66 px on iPhone 17. Accessibility checks used native labels, control state, and
frames. Spoken VoiceOver and physical-device installation remain unverified.

Other native checks passed for compact and full-screen attachment previews,
picker round trips, Reduce Motion, and focused-thread Back. The offline
photo draft recovered after relaunch and synced on reconnect. The reminder
scenario confirmed the prefilled date, time, and note, tested dismissal
by tapping outside and by dragging down, saved a new time, recovered it
after an offline relaunch, and cleared the reminder from the focused
thread.

[Shared gallery at rest](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/SE-Shared-Gallery-Initial.png)
· [Shared gallery at the end](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/SE-Shared-Gallery-Trailing.png)
· [Comment gallery at the end](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/Light-Comment-Gallery-Trailing.png)
· [Focused reply gallery at the end](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/Light-Focused-Reply-Gallery-Trailing.png)
· [Dark feed gallery at the end](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/Dark-Feed-Gallery-Trailing.png)
· [Pixel alignment measurements](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/Optical-Alignment.txt)

[Reminder editor on iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/SE-Reminder-Edit-Initial.png)
· [Updated reminder](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/SE-Reminder-Saved.png)
· [Reminder editor in a focused thread](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/SE-Thread-Reminder-Edit.png)
· [Recovered photo draft](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Visual/Dark-Offline-Draft-Restored.png)

The signed Release archive used source
`18e676bff6f5ce2c0f5ac88017afaa35719b4e3c` for `com.sean.kebab` version
`1.0 (112)` with Apple Distribution team `CPAS7LJ7Q5`. The exported
IPA SHA-256 is `781d62e0fa80bd0dbd4dc0b9be2fbdc0dd25e0756b2affe90647763eab4eaaab`.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Kebab-1.0-112.xcarchive)
· [Signature verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/ipa-verification.json)

Apple accepted the upload at 13:19:07 UTC on December 29, 2026.
App Store Connect shows version `1.0 (112)` as **Testing** in both groups.
The internal group received the build automatically. The external group
assignment cleared TestFlight Beta App Review with What to Test notes.

[kebab-beta builds](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [kebab-beta-ext builds](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Internal group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Build-112-Internal.png)
· [External group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-112-Evidence.8jBQl1/Build-112-External.png)

# Posted gallery alignment in build 111

Branch `codex/composer-111` starts at `69b6c5e04c4446d9aed255d3ee087411fc53dc15`.

The post rail gives the body and gallery the same leading inset, including
the scaled avatar width at larger text sizes. Multi-photo galleries start
at that inset. The inset moves with the photos inside an edge-to-edge
scroll viewport, so a swipe can take the first photo to the left edge and
the last photo to the right edge.

Single photos use the same 221 × 175-point rounded tile as photos in a
multi-photo strip. They sit inline at the body edge in entries, comments,
replies, shared posts, and edits. Tapping opens the zoomable photo viewer.
Only multi-photo runs scroll or page. The posted media stack applies the
same 8-point body-to-gallery gap throughout.

The complete Debug and Release suites passed with 296 and 295 tests,
respectively. The three-account hosted regression passed for signed media,
authorization, activity, Realtime, duplicate receipts, revisions, and
tombstones. All three hosted fixtures were cleaned up.

Native QA measured the initial text alignment, both scroll edges, the
shared tile dimensions, and the 8-point gap. The scenarios covered plain
entries and comments, rich multi-paragraph bodies and checklists, shared
media, nested and edited replies, the single-photo viewer, and the
multi-photo pager. The simulators used light and dark appearances on
iPhone 17 and Accessibility Large on iPhone SE. Offline draft recovery,
posting after relaunch, and compact and full-screen photo previews passed.
The toolbar’s picker round trip, Reduce Motion, and focused-thread Back
also passed. Accessibility checks covered photo labels and paging behavior
in the single-photo and multi-photo viewers. Spoken VoiceOver and
physical-device installation remain unverified.

[Gallery at rest](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/Feed-Gallery-Initial.png)
· [Scrolled to the left edge](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/Feed-Gallery-Scrolled-Leading.png)
· [Scrolled to the right edge](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/Feed-Gallery-Scrolled-Trailing.png)
· [Edited reply’s single tile](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/Edited-Reply-Single-Tile.png)
· [Rich comment with a checklist](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/Rich-Comment-Single-Tile.png)
· [Shared gallery at Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/SE-Shared-Gallery-Initial.png)
· [Single shared photo on iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Visual/SE-Shared-Single-Tile.png)

The signed Release archive used source
`69fdebd1688a63591c3ac7117e42b7efb13c9a12` for `com.sean.kebab` version
`1.0 (111)` with Apple Distribution team `CPAS7LJ7Q5`. The signed export
SHA-256 is `629627067a07b88f961b5e5c03b3b5170908c7877f4b5d57bca4c647a334e5b2`.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Kebab-1.0-111.xcarchive)
· [Signature verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/ipa-verification.json)

Apple accepted the upload at 04:21:08 UTC on December 29, 2026.
[Build 1.0 (111)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/52737c68-47cc-4242-be43-71812dcbdd8a)
shows **Testing** in `kebab-beta` and `kebab-beta-ext`. The internal group
received it automatically. The external group assignment cleared
TestFlight Beta App Review with What to Test notes saved.
[Internal group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Build-111-Internal.jpg)
· [External group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-111-Evidence.dIIjD1/Build-111-External.jpg)

# Posted media and photo drafts in build 110

Branch `codex/composer-110` starts at `50d013b5a740c25182bba857ccbc36cfb465fbda`.

The shared post layout measures the avatar and text column independently
from photo galleries. Gallery viewports use the full row width in the feed,
entry detail, and focused threads, including shared entries and replies.
Single photos fill that width at the existing card aspect ratio. Multi-photo
strips retain their sideways scroll, rounded corners, and full-screen pager.
The text, bylines, avatar anchors, actions, and non-image attachments keep
their existing alignment.

The compact composer and full-screen editor display the same rounded
thumbnails above the text. The compact row sits inside the glass surface
with its bottom actions anchored. Each tile has a labeled remove button
and a preparation state. Failed photos stay in their original positions
and offer retry. After a relaunch, a photo whose original source is no
longer available can be replaced in place through Photos. Ready photos
remain in the account- and entry-scoped draft and follow its existing
outbox handoff. Closing an edit with photo changes keeps that draft
available to reopen while the posted entry keeps its saved version.

Debug passed 296 tests and Release passed 295 tests. The hosted
three-account regression passed for signed uploads and reads,
authorization, activity, Realtime, duplicate receipts, revisions, removal,
and tombstones. Cleanup succeeded for all three fixture accounts.

[Compact composer previews](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Compact-Photo-Previews.png)
· [Image-only draft](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Image-Only-Composer.png)
· [Full-screen previews](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Full-Screen-Photo-Previews.png)
· [Shared gallery’s leading edge](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Shared-Gallery-Leading.png)
· [Shared gallery’s trailing edge](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Shared-Gallery-Trailing.png)
· [Focused comment gallery](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Focused-Comment-Gallery.png)
· [Reopened photo edit](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Reopened-Photo-Edit.png)
· [Recovered offline draft](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/Offline-Draft-Restored.png)
· [Scrollable previews on iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Visual/SE-Scrollable-Photo-Previews.png)

Simulator QA exercised photo selection and removal, image-only Send
availability, keyboard handoff, compact and full-screen preview layout,
offline relaunch and posting, both gallery edges and the full-screen pager.
The iPhone SE run showed signed shared photos at Accessibility Extra Large
and verified that a four-photo preview scrolls while the keyboard stays open.
Native tests also covered posting a reply with a photo, adding and removing
photos in an existing edit, reopening that edit, the focused ancestor path
and Back, and the compact menu’s spacing with Reduce Motion. Accessibility
checks verified photo labels, remove controls, and hit targets. Spoken
VoiceOver and physical-device TestFlight installation remain unverified.

`supabase/tests/composer_media_simulator.mjs --serve` supplies simulator-only
loopback photo uploads and downloads alongside the existing visual gateway.
The hosted regression independently checked real signed-media access and
account boundaries.

The signed Release archive used source
`52bbfa32b4422b678dbc557e1d4c09df841e1662` for `com.sean.kebab`, version
`1.0 (110)`, with Apple Distribution team `CPAS7LJ7Q5`. The local signed
export SHA-256 is
`d0414b5f17736e577634dce54fffbac46a76be55c9359654a901addb7c4b9d26`.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Kebab-1.0-110.xcarchive)
· [Signature verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/ipa-verification.json)

Apple accepted the upload at 03:37:02 UTC on December 29, 2026.
[Build 1.0 (110)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/ed47f0d5-9655-4ba8-94c5-6abf8bd778d2)
shows **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. The external assignment cleared
TestFlight Beta App Review with What to Test notes saved.
[Internal group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Build-110-Internal.jpg)
· [External group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-110-Evidence.Fu1kvS/Build-110-External.jpg)

# Composer controls in build 109

Branch `codex/composer-109` starts at `db50eecf408fac913c86a46029dc39ddde3f1b63`.

The options overlay resolves the compact capsule’s bounds after layout. The
panel shares its horizontal edges and sits 12 points above it at rest.
When the viewport is short, the panel keeps that position and scrolls within
the available height. Rich text, Files, Photos, and Camera keep their
established order. Choosing an option, tapping outside, a keyboard show or
hide transition, or using the accessibility escape action dismisses the
compact menu.

The full-screen editor keeps Plus at the leading edge of the same Liquid
Glass capsule as the scrolling formatting controls. Plus opens Files,
Photos, and Camera. The toolbar and its options leave the native editor in
place, and the picker return path restores keyboard focus when the editor
had it. New entries, comments, nested replies, and edits use the same
editor and attachment pipeline. The hosted multiplayer schema and contract
are unchanged. Attachment warnings wrap at accessibility text sizes.

The signed archive source passed 294 Debug tests and 293 Release tests.
The hosted three-account regression passed, including signed reply media,
authorization, Activity Center, Realtime, duplicate receipts, revisions,
and tombstones. Fixture cleanup was verified for all three accounts.

Simulator QA used iPhone 17 and iPhone SE in light and dark appearances,
including Accessibility Extra Large and Reduce Motion. The menu gap,
horizontal alignment, hit targets, and option order were checked with an
idle composer, a visible keyboard, a multiline draft at its height cap,
after picker dismissal, and with a photo limit warning. The layout also
passed a device rotation check with Kebab's portrait interface policy.
Tests covered attachment-only draft recovery, comment edits, opening a
nested reply editor, the focused thread and Back, and offline checklist
recovery and sync after relaunch. Files, Photos, and Camera round trips
preserved keyboard focus, the text selection, checklist formatting, and
undo history across the picker presentations.

Spoken VoiceOver navigation, physical camera capture, and installation
on a physical device remain outside this simulator verification.

[Compact menu at the height cap](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Visual/Compact-Menu-At-Cap.png)
· [Full-screen glass toolbar](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Visual/Editor-Glass-Toolbar.png)
· [SE accessibility menu](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Visual/SE-Accessibility-Scrollable-Menu.png)
· [Attachment limit on SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Visual/Editor-Attachment-Limit.png)

Xcode signed Release source `eac5c4b7d6b857ed50e27a8c87b5b4f7835d5977`
for `com.sean.kebab` version `1.0 (109)` using Apple Distribution team
`CPAS7LJ7Q5`. The signed export SHA-256 is
`5853c4604792ebab0aa0e5dc5f27380eac8f4fc1a5a0c2b5927f9be75d49f87c`.
The IPA verification confirmed hosted multiplayer is enabled and the
package has Release distribution entitlements.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Kebab-1.0-109.xcarchive)
· [Signature verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/ipa-verification.json)

Apple accepted the upload at 02:56:30 UTC on December 29, 2026.
[Build 1.0 (109)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/7130fed9-01c4-4d32-a242-86037e4a8e84)
shows **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received the build automatically. TestFlight Beta App Review
cleared the external group assignment with What to Test notes saved.
[Internal group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Build-109-Internal.jpg)
· [External group proof](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-109-Evidence.RC2HaQ/Build-109-External.jpg)

# Composer and rich text in build 108

Branch `codex/composer-108` starts at `caa865f17182dad54a8fa16133b58a89d6c7da76`.

## Compact capture

The entry and reply composers use the same bottom-aligned Plus, dictation,
and Send layout. Send enters when there is text or a ready attachment and
goes away when the draft is empty. The text view grows upward and then
scrolls internally at its viewport limit. Keyboard focus and text selection
do not change Send availability.

Plus opens the existing over-composer menu in Rich text, Files, Photos,
Camera order. The attachment choices open system pickers directly and stage
the results in the same draft. Rich text opens Kebab’s existing full-screen
editor. The compact view has a text-only editing surface.

## Full-screen editing

The formatting controls live in a horizontal Liquid Glass capsule. Lists,
checklists, bold, and italic have direct controls. Strikethrough, indent,
and outdent are available by scrolling. The full-screen Plus menu has
Files, Photos, and Camera. New entries file to the active collection
scope, and the editor has no collection picker.

New entries, comments, nested replies, and three-dot edits use the same
structured editor. Keyboard handoff waits for the editor’s native text
view to attach. The composer preserves draft state and selection across
presentations. Existing checklists and media continue to use the durable
outbox and the build 107 hosted contract. No database migration was
needed for build 108.

## Verification and release

The archive source passed all 294 Debug and 293 Release tests. The iPhone 17
and iPhone SE simulator runs covered empty and focused-empty capture,
selection, Send appearance and removal, wrapped and pasted text, scrolling
at the height limit, bottom action alignment, and the options menu at the
height limit. Native checks also covered keyboard handoff, the horizontal
formatting capsule, checklist state and continuation, attachment-only
recovery, native Files, Photos and Camera presentation, comment photo
staging, canceling and saving an edit, and offline relaunch. The focused
thread regression and Reduce Motion smoke test passed. Visual QA covered
light and dark appearances and Accessibility Extra Large.

The hosted three-account regression passed for signed reply media,
authorization, Activity Center, Realtime, duplicate receipts, revision
conflicts, removal and tombstones. The three synthetic accounts were
cleaned up. Simulator accessibility checks covered labels, control order
and focus handoff. Spoken VoiceOver, physical camera capture, and a
physical TestFlight installation remain outside the verified coverage.

Xcode signed Release source `a9bb2ade5518f62c6591ce4846c5d617c6e493fc`
for `com.sean.kebab` version `1.0 (108)` using Apple Distribution team
`CPAS7LJ7Q5`. The local signed export SHA-256 is
`74432e3de6aa3240bbae5ed3d8dc7c26aec34036e1bbf5564cb3d474a470c573`.
Apple accepted the upload at 02:24:29 UTC on December 29, 2026.
[Build 1.0 (108)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/3f905e3a-0ccd-468b-a57b-a30eeba9fe9d)
shows **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. The external group received it through
TestFlight Beta App Review with What to Test notes saved.

The archive, signed export, simulator screenshots, hosted results, and
App Store Connect proof are in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-108-Evidence.yQIRdO`.

---

# Composer and rich text in build 107

Branch `codex/composer-107` starts at `7ee0d4564cc87c932e02d90eebb4887a71e01ad3`.

## Composer and posting

- Kebab's existing bottom-up full-screen Edit presentation now handles entry
  and reply drafts as well as three-dot edits. The compact composer keeps
  text, dictation, attachments entry, and send. Its corner icon opens the
  editor after typing. Posted rich bodies use a text disclosure.
- The editor preserves UTF-16 selection and keyboard focus across the two
  presentations. Formatting, live checklist controls, and attachment
  editing appear in the full-screen editor. Only new root entries show the
  optional collection and conditional sub-collection selectors.
- Photos, Files, and Camera feed the existing staging pipeline. Editable
  drafts scope their photos and files to the signed-in account and, for
  replies and edits, to the target. The outbox preserves the attachment
  order, stable identifiers, and local previews across relaunch. Closing
  an unsaved edit discards its changes. An accepted offline edit stays
  queued against the original entry and syncs in place.
- Posted comment media uses the same photo viewer, file cards, and signed
  delivery as entry media. Adjacent attachments of the same kind share
  a strip and maintain the order from the draft.

## Hosted media

`20261231160000_multiplayer_composer_107.sql` was applied to Supabase
`bjhyaqjimicxtgulvnrl` as hosted migration `20261229013508`
(`kebab_multiplayer_composer_107_363f1e58481c`). The additive migration uses
the existing private `entry-files` bucket for reply and edit photos and
thumbnails, with a private table of entry-to-object associations. The legacy
photo bucket is public and continues to serve its existing capture and
avatar paths. This migration does not move historical objects.

Shared writes compare author and membership, bind owned uploaded objects,
and commit the body, attachment order, revision, and idempotency receipt
together. Shared objects stay out of the legacy attachment column. Valid
members can request signed delivery. Removed media and tombstones revoke
new signing immediately. Previously issued signed URLs expire on their
normal schedule. Existing account removal inventories the same private
bucket. Physical removal after an edit or deletion is best effort, with
scheduled orphan cleanup still a follow-up.

The migration was applied twice to the local fixture to verify repeatability.
Hosted verification used Avery, Blake, and an outsider. It passed
attachment-only replies, ordered file/photo delivery, original and
thumbnail byte checks, duplicate receipt replay, Activity Center,
Realtime audience, author-only edits, stale-revision rejection, media
removal and tombstone boundaries. Cleanup was verified for all three
synthetic accounts.

## Verification and release

The complete Xcode test suites passed on the archive source, with 294 Debug
and 293 Release tests. Native iPhone 17 and iPhone SE runs covered the
compact-to-full-screen handoff, light and dark appearances, Accessibility
Extra Large, selection, checklist continuation and checked state, offline
posting and relaunch, three-dot comment edit and cancel, and native Files
and Photos presentation. A picked photo was restored after relaunch, then
removed before submission. A fresh simulator fixture verified ancestor
paths, direct replies, avatar fallback, and back navigation. An iPhone 17
run with Reduce Motion enabled verified opening and dismissing the editor
and its attachment menu. The hosted three-account check uploaded and
downloaded the actual comment attachment bytes.

The QA simulator cannot capture a new photo with a physical camera.
Spoken VoiceOver feedback and a physical TestFlight install were outside
the verified coverage. Older clients ignore the new shared-media projection,
so they can read the reply text but need build 107 to see its attachments.

Xcode archived implementation commit
`de25811828dd5ee7e64c290e4a462a60e1cca286` as Release `com.sean.kebab`,
version `1.0 (107)`, using Apple Distribution team `CPAS7LJ7Q5`. The local signed export SHA-256 is
`54a8c8d33165cf9df883b4d1de2756e4909653ed268d51484ec2140aa7d19bf1`.
Apple accepted the upload at 01:46:59 UTC on December 29, 2026.
[Build 1.0 (107)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/3fcfc77b-e705-4c1a-ae59-4b949b727afe)
shows **Testing** in `kebab-beta` and `kebab-beta-ext`. The internal group
received the build automatically. The external group received it through
TestFlight Beta App Review with the What to Test notes saved.

The archive, signed export, simulator captures, hosted verification logs,
and App Store Connect screenshots are in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-107-Evidence.NyTwLd`.

---

# Composer and rich text in build 106

Branch `codex/composer-106` starts at build 105 commit
`42b4001e6e05a4531a2e96f4bfc1ea62365c08c5`.

## Writing and posting

- The inline and expanded composer share one UIKit text view. Resizing keeps
  its first responder, selection, draft, formatting controls, media, and send
  path. The expand control appears after focus and typing. Expanding adds the
  optional collection row, with a sub-collection picker after parent selection.
- The document stores paragraph and list metadata separately from visible
  text and keeps inline styles on the selected range. Return continues a list
  or exits an empty item. The checklist gutters expose tappable buttons and
  the selected item has a text-view accessibility action.
- Drafts, offline outbox payloads, and entries use the existing text column.
  Checklist markers and physical line positions still match the hosted
  synchronization contract. Ordinary bold and italic serialize as existing
  markup where that representation is lossless. Selections such as part of
  a word use invisible inline controls that the older client renders as
  readable, unstyled text. Existing entries remain compatible.
- Feed, entry detail, and comment detail use the same checkbox glyph and
  state. Long formatted bodies put the expand or collapse control above
  their preview so it stays in place during the height change.
- The backend schema, server code, and configuration are outside this pass.

## Verification and release

The signed source passed all 292 Debug and 291 Release tests across 22 suites
in each configuration. The iPhone 17 simulator verified repeated format
toggles, keyboard and caret continuity, draft checkboxes across collapse and
relaunch, and an offline checklist that appeared once after reconnect. The
long-entry disclosure stayed in the same scroll position in both states.
The iPhone SE at Accessibility Large with Reduce Motion enabled verified
that bold and italic selection survived both size changes. Accessibility
labels and checked values were verified in the simulator UI tree. Spoken
VoiceOver feedback remains unverified.

The shared-entry simulator regression also passed for ancestor context,
direct replies, avatar fallback, and restoration of the previous focus.
The loopback share, invitation receipt, and recipient-only claim contract
passed.

Xcode archived and signed Release source
`a6de3f88c9491927e8d2df3513e569c9dc19a255` for `com.sean.kebab`,
version `1.0 (106)`, team `CPAS7LJ7Q5`. The signed IPA SHA-256 is
`3abc6d63dac68272999722fd48b5290955e7ff161f8f8c7c86078ca7b8b1ee02`.
The archive, signed export, simulator captures, and test results are in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-106-Evidence.1CaS7M`.

Apple accepted the existing signed archive at 00:56:03 UTC on December 29,
2026. App Store Connect marks the upload **Complete** and shows
[build 1.0 (106)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/66bb1b0a-3229-41d1-a9a7-14e81b422cb4)
as **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. The external group received it through
TestFlight Beta App Review with the What to Test notes saved. App Store
Connect screenshots are in the release evidence folder.
