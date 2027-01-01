# Kebab multiplayer v1

December 28, 2026 · `codex/multiplayer-v1` · Supabase `bjhyaqjimicxtgulvnrl`

Implementation commit `50df3d58eb36cf762a32f6d476dd6605f6df36dc`.

## Client 148 rollout · Collection naming

Version **1.0 (148)** was signed from
`bc18a689a45c290fa0b36dab544c2e7addb8aa55` on `codex/collection-naming-148`.
Apple accepted the upload at **1:02:59 p.m. ET on January 1, 2027**.
App Store Connect verified the exact iOS build is **Testing** in both groups.
[kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
[kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
[Distribution verification](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Delivery/testflight-verification.json)

Creating or renaming collections and sub-collections uses the compact
Remind me sheet. It focuses the name field after entrance, validates the
same name for keyboard Done and the primary action, and retains the
full-screen entry picker and its pending selection on cancellation.
Production schema and data were untouched.

**390 Debug tests, 389 Release tests, and three Build 148 native cases
passed.** A fourth native case captured the Build 147 reference. The
iPhone 17 and iPhone SE recordings cover light and dark appearances,
Accessibility Large, Reduce Motion, keyboard and dismissal, long names,
validation, and saved hierarchy after relaunch. Physical installation,
haptic feel and spoken VoiceOver remain unverified.

[Verification and recordings](COLLECTION-NAMING-148-VERIFICATION.md) ·
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Collection-Naming-148-Evidence/Delivery/Kebab-1.0-148.xcarchive)

## Client 147 rollout · Activity, sharing and reminders

Version **1.0 (147)** was signed from
`26f5af66c6ad1cb8e0e38d99997332ef378fdfc5` on `codex/device-refinement-147`.
Apple accepted the upload at **11:34:01 a.m. ET on January 1, 2027**.
App Store Connect finished processing the build. The exact iOS build
is **Testing** in both groups.
[kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Apple verification](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/testflight-verification.json)
· [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/upload.log)

Activity Center uses balanced standalone rows with the avatar and unread
dot centered on the visible text. Authorized recipients can open
entries with web previews and attached media. Terminal sharing failures
offer Done. Reminder acknowledgement and dismissal are durable for the
exact private occurrence. “Reminded” keeps the seven-day feed context
after the unread treatment clears.

The hosted release applied `20270101162020` from
`20270101080000_share_links_and_reminder_ack_147.sql`.
The separate owner, recipient and outsider checks passed. Hosted
fixture cleanup verified all three accounts.

**390 Debug tests, 389 Release tests and six native scenarios passed.**
Evidence covers the iPhone 17 and iPhone SE, light and dark appearances,
Accessibility Large, exact invitation acceptance, and legacy reminder
acknowledgement through an offline relaunch and reconnect. Physical
installation, spoken VoiceOver, haptics and hardware APNs delivery
remain unverified in this pass.

[Audit](DEVICE-REFINEMENT-147-AUDIT.md) · [Verification and recordings](DEVICE-REFINEMENT-147-VERIFICATION.md)
· [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/Kebab-1.0-147.xcarchive)
· [Signed export identity](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/signed-build.json)

## Client 146 rollout · Reminder order and reliability

Version **1.0 (146)** was signed from
`0cbd1a9a54cde359c4c6f9c3ebd07cbb27484e27` on `codex/reliability-146`.
Apple accepted the upload at **10:29:55 a.m. ET on January 1, 2027**.
App Store Connect marked the iOS upload **Complete** and each group's
Builds tab marked the exact version **Testing**.
[Apple verification](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Delivery/testflight-verification.json)
· [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Delivery/upload.log)

| TestFlight group | iOS 1.0 (146) |
| --- | --- |
| [kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) | **Testing** |
| [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) | **Testing** |

Due reminders advance one entry in the reminder owner's All feed and
show a seven-day explanation. Search has flat, parent-only Collection
options and independent session filters. Activity receipt rows can
appear before protected previews. Recent attachment lists use ordinary
detail and retain image paging. Copy Link shows a recovery state for
unavailable attachments. Private leaf deletion removes the row. An
owned root with comments keeps its redacted thread.

Hosted migration `20270101151434` applied
`20270101070000_reminder_feed_and_private_root_146.sql`.
Local and hosted reminder/deletion regression passed and both hosted
synthetic accounts were cleaned up. The change was distributed through TestFlight. The existing notification settings and delivery paths remain in service.

**388 Debug tests, 387 Release tests, and 11 native scenarios passed.**
Ten native scenarios used the exact signed source. Coverage used
iPhone 17 and iPhone SE across light, dark, Accessibility Large,
Reduce Motion, relaunch, and a real account switch. The activity first
content callbacks in the final-source replay were 282 ms cold, 70 ms
warm with revalidation, 122 ms offline, and 169 ms after switching.
Physical installation, spoken VoiceOver, haptics and APNs delivery on
hardware were not verified with this build.

[Audit](RELIABILITY-146-AUDIT.md) · [Verification and recordings](RELIABILITY-146-VERIFICATION.md)
· [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Delivery/Kebab-1.0-146.xcarchive)
· [Signed IPA identity](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Delivery/signed-build.json)
· [Hosted migration receipt](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Hosted-Migration-Applied.json)

## Client 145 rollout · Search and vertical motion

Version **1.0 (145)** was signed from
`8ad514cd7b0c609c05dc4c5da09782b403cee7ba` on `codex/search-motion-145`.
Xcode reported upload success at **23:25:48 ET on December 31, 2026**.
App Store Connect marked the exact iOS upload **Complete** and showed
the following statuses on the individual group Builds tabs.
[Upload log](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Delivery/upload.log) · [Apple verification record](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Delivery/testflight-verification.json)

| TestFlight group | iOS 1.0 (145) | Assignment |
| --- | --- | --- |
| [kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) | **Testing** | Confirmed the existing internal assignment |
| [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) | **Testing** | Added the exact build, submitted it for TestFlight beta review and verified availability |

Search starts each new session across the authorized archive, opens an
independent sheet for each of its seven filters and restores state and
scroll position when returning from detail. The Collections shortcut
has a measured 16pt gap below its row, and browser rows use symmetric
vertical insets. Activity groups, Search disclosures, long entries and
reminder notes share the standing 200ms ease-out motion contract. Each
new or changed inline vertical transition requires a rendered comparison
to reminder-note dismissal before release.

**385 Debug**, **384 Release** and **14 distinct native scenarios** passed.
Coverage includes iPhone 17 and iPhone SE, light and dark mode,
Accessibility Large, Reduce Motion, sheet keyboard and drag dismissal,
feed anchoring, attachment paging and offline relaunch. Physical
installation, spoken VoiceOver and physical haptic quality remain
unverified for Build 145. The hosted backend and production
configuration have zero changes. The release was distributed via TestFlight.

[Pre-edit audit](SEARCH-MOTION-145-AUDIT.md) · [Standing motion standard](VERTICAL-MOTION-STANDARD.md)
· [Verification and recordings](SEARCH-MOTION-145-VERIFICATION.md)
· [Signed Release archive](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Delivery/Kebab-1.0-145.xcarchive)
· [Signed distribution artifact and SHA-256](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Delivery/signed-build.json)

## Client 144 rollout · Shared sheets and Search

Version **1.0 (144)** signed from `9b36f0fbfc9d400a2b9dce01582b472f7cf055c7` on
`codex/sheets-search-144`. Xcode reported upload success at **19:22:41 ET** on
December 31, 2026. App Store Connect showed the exact iOS build as
**Complete** in Build Uploads and **Testing** on both group Builds tabs.
[Upload log](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/upload.log) · [iOS Build Uploads](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios)
· [Verification record](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/testflight-verification.json)

| TestFlight group | iOS 1.0 (144) | Assignment |
| --- | --- | --- |
| [kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) | **Testing** | Confirmed the existing internal assignment |
| [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) | **Testing** | Added the exact build, submitted it for TestFlight beta review and verified availability |

The shared sheet now establishes a stable height before entrance. Three
paired native Share replays kept the prior settled height and showed no
overshoot in the sampled Build 144 frames. Search uses the supplied glyphs,
the measured optical gutters, horizontally scrollable filters and compact
attachment recents. Photos use the existing image viewer, and detail can
page through the same authorized list without losing the Back destination.

Debug passed **383** tests, Release passed **382**, and seven distinct
native scenarios passed in nine device/scenario runs on iPhone 17 and
iPhone SE. Coverage includes light and dark, Accessibility Large, Reduce
Motion, keyboard and drag dismissal, offline relaunch, repeated navigation
and restored list position. Physical installation, spoken VoiceOver and
physical haptic quality remain unverified. The hosted backend and production
configuration have zero changes. No App Store production submission.

[Implementation audit](SHEETS-SEARCH-144-AUDIT.md) · [Verification and recordings](SHEETS-SEARCH-144-VERIFICATION.md)
· [Signed Release archive](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/Kebab-1.0-144.xcarchive)
· [Signed distribution artifact and SHA-256](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/signed-build.json)

## Client 143 rollout · First Experience refinement

Version **1.0 (143)** signed from `31520de7fa388281bd0a85642d983494dca37d64` on `codex/first-experience-refinement`. The later release record is documentation only.

Xcode [reported upload success](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/upload.log) at **18:01:51 ET** on 31 December 2026. The iOS [Build Uploads table](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/processing.jpg) subsequently showed 1.0 (143) **Complete**. The group checks below were read from their own Builds tabs.

| TestFlight group | iOS 1.0 (143) | Group evidence |
|---|---|---|
| [kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) | **Testing** | [18:06:46 ET](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/internal.jpg) · Confirmed the existing internal assignment |
| [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) | **Testing** | [18:07:27 ET](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/external.jpg) · Added the build and submitted it for external TestFlight review |

[Apple records](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/testflight-verification.json) · [Both group rows](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/group-proof.png) · [Vault index readback](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/vault.jpg)

Restored the 141 animated welcome, authentication lava and compact owner actions. Retained the Menu field and 142 recovery and audience protections. Empty All is quiet. Every new deliberate invitation checks for a missing name or photo. Profile edits never trigger a delivery or clipboard change.

[Release verification](FIRST-EXPERIENCE-REFINEMENT-VERIFICATION.md) · [Implementation and Vault follow-up](FIRST-EXPERIENCE-REFINEMENT.md) · [Visual comparison](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Comparison.png) · [Private evidence](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/INDEX.md) · [Release archive](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/Kebab-1.0-143.xcarchive) · [Xcode upload IPA](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/upload-package/kebab.ipa) · [Separate distribution export](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Refinement-Evidence/Delivery/export/kebab.ipa).

Upload IPA SHA-256 `41a8a6bf77483ab2e03f46c7ae1a3959c18fdbd10315461180919b16a548b2b2`. Both packages match before the regenerated signature. Debug 380 and Release 379 passed across 37 suites each. Across the 143 iterations, 34 distinct native scenarios passed, including 10 runs on the final source. Five failed attempts and their successful repeats remain available. Physical installation, spoken VoiceOver, haptics, real notification permission changes and production delivery remain unverified. No App Store production submission.

## Client 142 rollout · First Experience

Version **1.0 (142)** from `59789206ea7ffd06d61aef7df8662780680551b4` on `codex/first-experience`. Apple accepted the upload at **4:30:09 p.m. ET, December 31, 2026**. Build Uploads showed **Complete**. The group tables independently displayed **Testing** for iOS 1.0 (142) in [kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) and [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds). The external group required a TestFlight beta review submission. No App Store production submission.

[Verification and all 68 states](FIRST-EXPERIENCE-VERIFICATION.md) · [design](FIRST-EXPERIENCE-VISUAL-DIRECTION.md) · [private evidence](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence/INDEX.md) · [signed archive](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence/Delivery/Kebab-1.0-142.xcarchive) · [IPA](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence/Delivery/export/kebab.ipa) · [signing](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence/Delivery/signed-build.json) · [Apple group records](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence/Delivery/testflight-verification.json).

IPA SHA-256 `a597d52259b4dd24b6025c4fb09d342e1d4bbfaafdb39f4232acdde0261066ed`. Final app tests passed 378 Debug and 377 Release across 37 suites each. The signed source and the later verification harness are distinguished in the report. The observed sign-in, draft, identity, invitation, media retry, retrieval and account paths are simulator evidence. Real installation, push, haptics, spoken VoiceOver, physical permissions and human outcomes remain open. See the report for retained failures and manual checks.

Current reusable invitations require explicit acceptance. The original immediate-access summary below belongs to the v1 rollout. First Experience adds contextual profile help and safe return paths without changing backend grants, privacy or notification delivery.

## Original deployment summary · historical

The production backend is deployed on Supabase Free. Existing Kebab accounts
receive sharing access immediately. The recipient sees the entry in All and a
generic Activity Center item. Shared entries retain author-controlled edits,
threaded collaboration, per-user hide and leave, and deletion tombstones.

## Client 141 rollout

Version **1.0 (141)** signed from `b0c6141ca0e6f72dc0a8ff971e2082c41b36cb5e`
on `codex/retrieval-search-141`. Apple accepted the upload at **2:58:36 p.m.
ET on December 31, 2026**. The exact build shows **Testing** in both
`kebab-beta` and `kebab-beta-ext` in App Store Connect.
[Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Delivery/testflight-verification.json).

- Search covers the authorized archive with grouped exact matches,
  collection navigation and scope, filters, spelling recovery, and bounded
  on-device related matches. Back restores the result session. Random
  replaces entries in one route and preserves drafts by their exact parent.
- **372 Debug**, **371 Release** and **8 native scenarios** passed. Native
  evidence covers iPhone 17 and iPhone SE, light and dark modes, larger
  text, Accessibility Large, Reduce Motion, sign-out, offline relaunch and
  reconnect. Separate physical-device and spoken VoiceOver checks remain
  unverified.
- The hosted three-account check verified exact target reads, roster access,
  revocation and recipient-only Realtime. All synthetic accounts were
  cleaned up. Hosted migrations and deploys for this release total zero.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Delivery/Kebab-1.0-141.xcarchive)
· [Apple upload log](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Delivery/upload.log)
· [Visual direction](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md)
· [Verification and recordings](RETRIEVAL-SEARCH-VERIFICATION.md).

## Client 140 rollout

Version **1.0 (140)** signed from `3a391c5506add4d03cdb53dc103bef1f805c5f1c`
on `codex/smoothness-140`. Apple accepted the upload at **11:38:14 a.m. ET
on December 31, 2026**. App Store Connect showed processing **Complete**
and the exact build **Testing** in both `kebab-beta` and `kebab-beta-ext`.
[Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/testflight-verification.json).

- Shared reply text and its known reactions now arrive together. Activity
  Center retains authorized exact previews, expanded groups and the scroll
  anchor on return. Personal snapshots support offline relaunch.
- In the paired simulator recordings, post-render displacement fell from
  **40.2 pt to 0 pt** for the next reply and **17.2 pt to 0 pt** for the
  lower Activity child. Cold placeholder and warm-return timing are
  documented separately.
- **364 Debug** and **363 Release** tests passed. Native evidence covers
  the iPhone 17 and iPhone SE, dark Accessibility Large, Reduce Motion,
  media, offline recovery and account isolation. Hosted tests verified
  scoped Realtime, exact replies, reaction updates and access withdrawal.
  Hosted migrations and deploys for this release total zero.
- Collection navigation passed. The supplemental iPhone SE collection-edit
  probe remains inconclusive. Physical-device timing and spoken VoiceOver
  remain unverified.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/Kebab-1.0-140.xcarchive)
· [Apple upload log](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/upload.log)
· [Smoothness audit](SMOOTHNESS-AUDIT.md)
· [Verification and recordings](SMOOTHNESS-VERIFICATION.md).

## Client 139 rollout

Version **1.0 (139)** signed from `0240bed71ff4ef678ea9c70df14d97309048a7d6`
on `codex/direct-alerts-139`. Xcode validated, exported and uploaded the
signed archive. Apple accepted the upload at **10:37:47 a.m. ET on
December 31, 2026**. App Store Connect showed processing **Complete**
and Build 139 **Testing** in both `kebab-beta` and `kebab-beta-ext`.
[Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Delivery/testflight-verification.json).

- Direct generic APNs ships for eligible shared activity and synced due
  reminders. The payload carries no private copy or icon badge. An
  account-bound tap resolves the exact authorized target. Badge wakes
  and foreground reconciliation use the current account's unread count.
- Hosted migrations `20270101060000_direct_alerts_139.sql` and
  `20270101061000_direct_alert_activation_139.sql` are recorded at
  versions **20261231152635** and **20261231152755**. Dispatcher
  version **8** passed the hosted smoke through APNs invalid-token
  rejection and cleanup. Recipient/outsider Realtime observations were
  **2/0** for the direct path, **1/0** for access isolation and **3/0**
  for the badge and reminder regression.
- The actual first visible cached feed measured **835 ms** on Build 137,
  **750 ms** on Build 138 and **789 ms** on Build 139 from the full-screen
  launch surface. The XCTest proxy still takes longer because the first
  query begins later. The native test opened a cached row before
  revalidation and reconciled after reconnect.
- **362 Debug** and **361 Release** tests passed. Native verification
  exercised cached and cacheless launch, offline relaunch and touch,
  revocation during hydration, dark Accessibility Large, Reduce Motion
  and exact Home Screen badge changes across offline relaunch and reads.
  Physical iPhone delivery remains a separate check.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Delivery/Kebab-1.0-139.xcarchive)
· [Apple upload log](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Delivery/upload.log)
· [Verification, recordings and device checklist](DIRECT-ALERTS-139-VERIFICATION.md).

## Client 138 rollout

Version **1.0 (138)** signed from `4bc5fd5ed57af69054e6f19de7851f50b91130fd` on
`codex/latency-reliability-138`.

- Cached personal feed rows render while authorization revalidates.
  Uncached All startup uses a smaller first page with the existing keyset.
  Initial activation uses one read and Realtime reconnect catches up
  without rebuilding the feed. The paired simulator launch median was
  **3,025 ms** versus **2,177 ms** in Build 137. The candidate's in-app
  cached render milestone was **569 ms** median.
- The alert path now uses two authorized device requests, down from
  four for grouped notifications with a parent. The 45-second grouping
  window is retained and the job scans every **5 seconds**. The privacy
  decision for direct visible alerts remains open.
- Applied `20270101050000_notification_latency_138.sql` as
  `kebab_notification_latency_138_dd4fd05416ff`, version `20261231023749`.
  The dispatcher runs version **5**. Hosted authorization and Realtime
  isolation passed and cleaned up all **seven** synthetic accounts.
- **361 Debug** and **360 Release** tests passed. Native checks covered
  cacheless launch, offline relaunch, revocation during hydration,
  exact Activity navigation and badge changes. Physical APNs delivery
  and physical launch timings remain unverified.
- Apple accepted the upload at **9:53:58 p.m. ET** on December 30, 2026.
  Both `kebab-beta` and `kebab-beta-ext` showed **Testing** for
  **1.0 (138)** by **9:59 p.m. ET**.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) · [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Delivery/Verified/testflight-verification.json).

[Latency audit](LATENCY-RELIABILITY-AUDIT.md) ·
[Verification and recordings](LATENCY-RELIABILITY-VERIFICATION.md) ·
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Delivery/Verified/Kebab-1.0-138.xcarchive).

## Client 137 rollout

Version **1.0 (137)** signed from `cae319cac6306ae2b530644fff7f7e0627a77e8d` on
`codex/app-icon-badges-137`.

- The native icon shows the authorized unread Activity Center event count
  and clears at zero. Exact receipt viewing and per-user read semantics
  control the count. Opening the app or Activity Center leaves unread
  items intact.
- The background wake is silent and bound to the current installation
  login. The app fetches the count after a wake and reconciles on
  foreground and reconnect. The local reminder carries no badge value.
- Supabase recorded `20270101040000_app_icon_badge_137.sql` as
  `kebab_app_icon_badge_137_785ae289a9ea`, version `20261231015840`.
  The existing dispatcher is active at version **4**. Its separate
  minute badge schedule passed its initial runs. Hosted badge,
  authorization and Realtime isolation checks passed, with all **seven**
  synthetic accounts cleaned up.
- **361 Debug** and **360 Release** tests passed across **35** suites each.
  Native iPhone 17 captures show the badge at **2**, **1** and absent
  after the final exact read, with the unread total retained across an
  offline relaunch. Disabling Badges in iOS removed the icon count
  while leaving the reply unread. The iPhone SE reminder and offline
  regression passed. Physical iPhone APNs delivery validation is pending.
- Apple accepted the upload at **9:09:35 p.m. ET** on December 30, 2026.
  Both `kebab-beta` and `kebab-beta-ext` showed **Testing** for
  **1.0 (137)** by **9:13 p.m. ET**.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) · [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Group verification](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/testflight-verification.json).

[Badge audit and evidence](APP-ICON-BADGE-137-VERIFICATION.md) ·
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/Kebab-1.0-137.xcarchive) ·
[IPA verification](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/ipa-verification.json).

## Client 136 rollout

Version **1.0 (136)** signed from
`b9739319473a6aeeff886cec5d61c7700244d976` on
`codex/activity-accessibility-136`.

- Creating, copying, regenerating and revoking links leaves feed position
  and unread activity unchanged. Actual joins can move the existing
  entry and generate an unread receipt for eligible existing participants.
  The joiner receives no self notification.
- The unread reply dot holds for **2,700 ms**. Exact reply acknowledgement
  still requires **450 ms** of exposure. Shared control sizing and
  flexible text rows keep the default layout and center larger text.
- Supabase project `bjhyaqjimicxtgulvnrl` recorded
  `20270101030000_shared_activity_136.sql` as
  `kebab_share_link_activity_136_d074094ce632`, version
  `20261231004352`. Live joins, keyset ordering, revocation and Realtime
  isolation passed. All **seven** synthetic accounts were cleaned up.
- Debug passed **358** tests and Release passed **357**, each across
  **34** suites. All **nine** native scenarios passed. The rendered
  review included iPhone 17, iPhone 17 Pro Max and iPhone SE with
  larger type, keyboard, light and dark appearances and Reduce Motion.
  Spoken VoiceOver and physical iPhone push delivery remain unverified.
- Apple accepted the push-enabled archive at **7:51:50 p.m. ET** on
  December 30, 2026. By **8:02 p.m. ET**, App Store Connect showed
  **Testing** for **1.0 (136)** in both `kebab-beta` and `kebab-beta-ext`.
  The internal group picked up the build automatically. The external
  group completed TestFlight Beta App Review with tester notification.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/upload.log) ·
  [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/testflight-verification.json).

[Verification, screenshots and recordings](ACTIVITY-ACCESSIBILITY-136-VERIFICATION.md) ·
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/Kebab-1.0-136.xcarchive) ·
[IPA verification](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/ipa-verification.json).

## Client 135 rollout

Version **1.0 (135)** signed from
`b13edf233378b10151913b437dc45acb7fd06bad` on `codex/notification-delivery-135`.

- Activity uses actor/action/preview copy, exact-target previews, named
  reminders and join receipts from active membership. Debug passed **356**
  tests and Release passed **355**, with **five** native simulator scenarios.
- Supabase project `bjhyaqjimicxtgulvnrl` recorded
  `20270101020000_notification_delivery_135.sql` as
  `kebab_notification_delivery_135_a5d3d3c64a29`, version
  `20261230235602`. Live joins, receipt authorization, access revocation
  and Realtime passed. All **11** synthetic accounts across the three
  hosted runs were cleaned up.
- The `notification-dispatch` function uses a production APNs key scoped
  to `com.sean.kebab`. Its 15-second schedule is active and completed its
  first checks successfully. Eligible activity is grouped for 45 seconds.
- Apple accepted the push-enabled archive at **7:24:36 p.m. ET** on
  December 30, 2026. App Store Connect showed **Testing** for **1.0 (135)**
  in both groups at **7:29 PM ET**. Internal distribution was automatic.
  External distribution completed through TestFlight Beta App Review with
  automatic tester notification. The user will verify physical push
  delivery on the TestFlight build.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/TestFlight/upload.log) ·
  [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/TestFlight/verification.json).

[Discovery](NOTIFICATION-DISCOVERY.md) ·
[Verification and rollout evidence](NOTIFICATION-DELIVERY-135-VERIFICATION.md) ·
[Push-enabled archive](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/Kebab-1.0-135-Push.xcarchive).

## Client 134

The signed source for 1.0 (134) is
`bc79932d0b9e18a469fadccd14754b57ec1fce5a` on `codex/bug-audit-134`.

- The new-entry counter distinguishes genuine new roots above the visible
  anchor from movement of existing roots. Optimistic removal clears every
  feed copy. Database timestamps preserve their explicit offsets and compact
  controls have the intended hit areas.
- Debug passed **350** tests and Release passed **349**, each in **33**
  suites. **22** native scenarios passed. Hosted authorization and Realtime
  passed against the existing deployed schema, with **20** synthetic
  accounts cleaned up across the successful runs.
  [Audit](BUG-AUDIT.md) · [Verification and recordings](BUG-AUDIT-VERIFICATION.md).
- Apple accepted the upload at **4:58:12 p.m. ET** on December 30, 2026.
  App Store Connect showed **Testing** for **1.0 (134)** in both groups
  at approximately **5:02 p.m. ET**. External distribution completed through
  TestFlight Beta App Review with automatic tester notification.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) · [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/upload.log) ·
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/Kebab-1.0-134.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/ipa-verification.json).

## Client 133

The signed source for the local 1.0 (133) candidate is
`1fa899471d70bdacca6c23e07c23a70dad7ec900` on
`codex/infrastructure-133`. Sean confirmed Build 133 physical-device
verification complete. Build 132 was the recorded TestFlight build at the
end of this foundation pass.

- Shared tokens, Back controls, protected sheet lookup states, motion roles
  and exact reply receipt logic carry forward the Build 132 presentation and
  behavior. The audit tracks the intermittent new-entry counter separately.
  [Infrastructure audit](INFRASTRUCTURE-AUDIT.md) ·
  [Migration and motion plan](INFRASTRUCTURE-PLAN.md).
- Debug passed **343** tests and Release passed **342** across **32** suites
  each. All **10** native scenarios passed. Local and hosted authorization
  contracts passed. Hosted verification
  used the existing schema and verified cleanup of four synthetic accounts.
  [Native scenarios, recordings, and limitations](BUILD-133-INFRASTRUCTURE-VERIFICATION.md).
- Apple Distribution signing and local IPA validation passed.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/Kebab-1.0-133.xcarchive) ·
  [Export validation](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/ipa-verification.json).
- `codex/autonomy-foundation` adds the engineering guide, repeatable native
  evidence collection and Back regression coverage. It leaves the runtime
  and signed source intact. The pilot reran **343 Debug tests**, **342
  Release tests** and **10 native scenarios**, plus local authorization and
  hosted Realtime contracts. [Autonomy verification](AUTONOMY-PILOT-VERIFICATION.md).

## Client 132

The signed source for 1.0 (132) is
`b54f01433d47f2fe1528068b46b32bf6eedf1961` on `codex/activity-previews-132`.

- Grouped children show their exact authorized reply previews. The parent
  keeps its entry context and aggregate count.
- The detail unread dot holds for 900 ms during meaningful reply exposure.
  The actual 450 ms read rule, per-viewer receipts, and exact navigation
  retain their existing behavior.
- Debug passed **340** tests and Release passed **339** across **32** suites.
  Three native scenarios passed on the iPhone 17 Pro Max and iPhone SE.
  The hosted contract passed with separate receipts for three participants and
  verified cleanup of all four synthetic accounts. It used the existing
  production schema.
- Apple accepted the existing signed **1.0 (132)** archive at
  **2:32:18 p.m. ET** on December 30, 2026. App Store Connect showed
  **Testing** on both the `kebab-beta` and `kebab-beta-ext` Builds pages
  at **2:51 p.m. ET**. The external group was added through TestFlight
  Beta App Review with automatic tester notification enabled.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Delivery/upload.log) ·
  [Verification and visual audit](ACTIVITY-PREVIEWS-132-AUDIT.md) ·
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Delivery/Kebab-1.0-132.xcarchive).

## Client 131

The signed source for 1.0 (131) is
`f07cf29480a3fdfd224327e797c1715104815fd9` on `codex/shared-activity-131`.

- Shared rows preserve server chronology and use the supplied trending icon
  for unread activity and read recency. The overline expires after seven days.
  Both feed and Activity Center routes require 450 milliseconds of actual
  reply visibility to acknowledge the exact viewer-specific receipt.
- Shared detail removes the status pill and keeps the participant stack and
  participant sheet. Activity Center centers row identities and reminder
  glyphs, aligns nested avatars with the parent text rail, and keeps the bell
  glyph neutral beside its red unread dot.
- The existing owner share sheet offers Send to AI with authorized Markdown
  and a local copy action. Export requires a connection. Private delivery
  URLs and invitation links are omitted. The action uses the supplied
  `ai-brain-03.svg` on the shared 24-point icon grid.
  [Light share sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Share/131-share-actions.png) ·
  [Dark share sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Share/131-share-actions-dark.png).
- Debug passed **336** tests and Release passed **335** tests across **31**
  suites in each configuration. The hosted contract independently verified
  reads, chronology, reactions, revocation, and scoped Realtime. All four
  synthetic accounts were cleaned up. The hosted schema and deployment were
  untouched.
  [Debug results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Debug.xcresult) ·
  [Release results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Release.xcresult) ·
  [Hosted contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/hosted-contract.log).
- The Apple Distribution archive and IPA passed strict signature verification
  under team `CPAS7LJ7Q5`. Apple accepted the signed icon revision at
  **2:02:07 p.m. ET** on December 30, 2026. App Store Connect independently
  listed **1.0 (131)** as **Testing** in `kebab-beta` and `kebab-beta-ext`
  at **2:06 p.m. ET**. The external group was added through TestFlight
  Beta App Review with automatic tester notification enabled.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/upload.log) ·
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/Kebab-1.0-131.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/ipa-verification.json) ·
  [Implementation and visual audit](SHARED-ACTIVITY-131-AUDIT.md).

## Client 130

The signed source for 1.0 (130) is
`1cd30236e0a4c92d842ed2a7f322462b5c359ee3` on `codex/shared-activity-130`.

- All uses the server chronology of entry creation, shared replies, and explicit
  resurface. Each entry stays one row. Reading its activity leaves it at the
  updated position. Reactions do not change its order.
- The `New activity · N` overline counts existing unread reply receipts. An
  exact Activity Center open and visible replies read through the feed update
  the same receipts. The feed defers movement during scroll interactions.
- Shared detail has one horizontal row with Back, overlapping avatars, title
  and participant count, and the blue status pill. The preview shows up to
  two avatars and an overflow circle. The 32-point circles overlap by 12
  points with centered photos and initials. The shared hit area is at least 44
  points high, and the pill and stack center against the title and subtitle.
  The participant sheet lists only current authorized members.
- Supabase recorded migration `20261230172447` from
  `20270101010000_shared_feed_activity_130.sql`. The live contract passed with
  four isolated accounts. Scoped reply, read and roster Realtime checks
  observed one authorized delivery and zero outsider deliveries each.
  Both hosted runs verified cleanup and the final inventory recorded 11
  active accounts and 73 Storage objects.
  [Migration ledger](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/hosted-migration.json) ·
  [Hosted contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/hosted-realtime-130.log) ·
  [Multiplayer regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/hosted-regression.log).
- Debug passed **331** tests and Release passed **330** tests across 30
  suites. Native checks covered chronological movement, stable scrolling,
  exact receipt synchronization, swipe-back, offline relaunch, light and
  dark themes, Reduce Motion, and Accessibility Large.
  [Final header](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/shared-header.png) ·
  [Native feed and receipt recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Feed-Chronology-and-Read.mp4) ·
  [Implementation audit](/Users/seanforquer/Documents/Codex/Kebab-Shared-Activity-130/SHARED-ACTIVITY-130-AUDIT.md).
- The archive validates as Apple Distribution team `CPAS7LJ7Q5`, build
  **1.0 (130)**. Apple accepted the upload at **12:54:14 p.m. ET** on
  December 30, 2026. App Store Connect listed Build 130 as **Processing**
  at the final check. Tester availability is pending Apple processing.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Kebab-1.0-130.xcarchive) ·
  [Validation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/ipa-verification.json) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/upload.log) ·
  [App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios).

## Client 129

Build 129 continues from the verified Build 128 release branch. Signed source
`c5ccab188c0e29368c0245a5be0f8c4528493dce` is on `codex/polish-129`.

- Entry and comment reactions share balanced outer spacing and six-point
  visual pill padding, with a separate 44-point touch target. The shared
  action glyph retains the supplied asset.
  [Single reaction](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/single-reaction.png) ·
  [Wrapped entry and multiline reply](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/wrapped-entry.png) ·
  [Dark Accessibility Large wrapping](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/dark-ax-wrapped-entry.png) ·
  [Dark Accessibility Large reply](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/dark-ax-multiline-comment.png).
- Activity Center uses pull-to-refresh for manual recovery. A failed first
  page displays a pull instruction and an offline refresh retains the last
  visible rows. Notification overflow and receipt-history controls were
  removed. Opening a target still marks its receipt read. The reminder clock
  centers beside the full row. Existing receipt storage and the Build 128
  cutoff remain in use.
  [Failure state](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/activity-pull-recovery.png) ·
  [Recovered inbox](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/activity-centered-clocks.png) ·
  [Short and long reminders on iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/dark-ax-reminder-clocks.png).
- Editor confirmation and shared-entry refreshes preserve the current
  collection ID, name, and parent fields when applying a direct content read.
  Native verification covered parent and child collections, a pending save,
  a retained attachment, offline relaunch and reconnection, and an immediate
  tap into the edited entry's collection.
  [Collection label after saving](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/collection-retained-after-save.png) ·
  [Implementation audit](/Users/seanforquer/Documents/Codex/Kebab-Polish-129/POLISH-129-AUDIT.md).
- Debug passed **329** tests and Release passed **328** tests in 30 suites.
  Native checks used an iPhone 17 Pro Max and iPhone SE in light and dark,
  Accessibility Large, and Reduce Motion. No hosted migration was required.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Debug-Verified.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Release-Verified.xcresult) ·
  [Pull and offline recovery](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Pull-Recovery.xcresult) ·
  [SE Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-SE-AX-Verified.xcresult) ·
  [Confirmed empty](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Empty-AX.xcresult) ·
  [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Reduce-Motion.xcresult).
- The signed Release archive and exported Apple Distribution IPA passed
  signature, team, hosted multiplayer, and external TestFlight eligibility
  validation. Apple accepted **1.0 (129)** at **11:31:59 a.m. ET** on
  December 30, 2026. App Store Connect showed **Processing** after upload.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Kebab-1.0-129.xcarchive) ·
  [IPA validation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/ipa-verification.json) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/upload.log) ·
  [App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios).

## Client 128

Build 128 hardens Activity Center recovery, reminder receipts, reaction
spacing, and the contextual sheet entrance haptic. The signed source is
`9a0392ffffe4e7ae89700b5001f32b025a4c5b4f` on `codex/activity-polish-128`.

- Native Build 127 reproduced the missing rows during an interrupted first
  load. Build 128 reached Retry and rendered both rows after one tap under
  the same scenario. The store coalesces requests, bounds individual page
  requests to 12 seconds, retains valid snapshots, and rejects stale
  account and access responses. The scroll viewport stays sized while the
  first page loads.
  [Before recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Before-ColdForeground.mp4) ·
  [After recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Large-Scroll.mp4) ·
  [Recovered inbox](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/after-reproduced-and-retried.png).
- The hosted cutoff is December 30, 2026, at **8:48:22 a.m. ET**
  (`2026-12-30T13:48:22Z`). Only due times after the cutoff qualify.
  The hosted migration is `20261230150521`, applying
  `20270101000000_reminder_activity_cutover_128.sql`. Older stored
  schedules and receipts were retained. Newly scheduled iOS notifications
  identify the same private receipt as Activity Center. Notes lead when
  present, with the entry preview as context. Older delivered notifications
  contain only the entry ID and cannot identify an exact receipt.
  [Audit](/Users/seanforquer/Documents/Codex/Kebab-Activity-128/ACTIVITY-128-AUDIT.md) ·
  [Hosted migration](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/hosted-migration.json) ·
  [Hosted inventory](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/hosted-inventory-final.json).
- The hosted reminder contract, Build 127 reaction contract, Build 125
  Activity Center contract, and multiplayer regression passed. Coverage
  included idempotency, access loss, Realtime isolation, account retirement,
  reversible inbox actions, and private media. The runs verified cleanup
  for all 13 temporary accounts.
  [Reminder contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/hosted-128.log) ·
  [Reactions](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/hosted-127-regression.log) ·
  [Activity](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/hosted-activity-125-regression.log) ·
  [Multiplayer](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/hosted-multiplayer-regression.log).
- Debug passed **327** tests and Release passed **326** tests, each across
  30 suites. Native iPhone 17 Pro Max and iPhone SE verification covered
  timed-out and malformed requests, a confirmed empty inbox, offline
  relaunch, note-first and no-note reminders, entry photos, multiline
  comment reactions, Dark Mode, Accessibility Large, and Reduce Motion.
  The exact-comment Activity push and Back restored the tested row
  position. Native controls exposed 44-point reaction targets and the established
  Add reaction accessibility label. The supplied `emoji.svg` was imported
  byte for byte. Simulator tests checked a single soft impact at 0.80 on
  sheet entry. Physical haptic feel, spoken VoiceOver, and an iOS
  Notification Center tap on hardware await device verification.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Debug-Scroll.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Release-Scroll.xcresult) ·
  [Native large iPhone](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Large-Scroll.xcresult) ·
  [Native Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-SE-Dark-Scroll.xcresult) ·
  [Native empty](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-SE-Empty.xcresult) ·
  [Exact comment and Back](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Exact-Comment-Back.xcresult) ·
  [Native Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Activity-Reduce-Motion-Viewport.xcresult).
- The signed Release archive and exported Apple Distribution IPA passed
  strict signature, hosted multiplayer, team, and external TestFlight
  eligibility validation.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/Kebab-1.0-128.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/ipa-sha256.txt).
- Apple accepted 1.0 (128) at 10:27:24 a.m. ET on December 30, 2026.
  After processing, App Store Connect assigned the build to the internal
  `kebab-beta` group automatically. Build 128 was then added to
  `kebab-beta-ext` with automatic tester notification enabled. Both groups
  listed **1.0 (128)** as **Testing** when checked at 10:53 a.m. ET on
  December 30, 2026.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-128-Evidence.wZwuVL/upload.log).

## Client 127

Build 127 adds emoji reactions to entries and comments, and brings due private
reminders into Activity Center. The signed source is
`ba9ffe6aa68508efb44d07de82e134336f9714ac` on `codex/reactions-127`.

- A shared quick picker, searchable Unicode catalog, wrapping chips, and
  attribution serve entries and replies. The chip gesture also exposes an
  accessibility action for attribution. A scoped Realtime signal refreshes
  the affected content. The account-scoped write journal preserves optimistic
  state through retries and relaunch.
- Another user's reaction creates Activity for the content author. Groups link
  to the exact entry or comment. A previously removed reaction can return to
  the summary without creating a new unread receipt. Pending access decisions
  retain their existing priority.
- Due reminders are reconciled from the personal schedule and survive a missed
  system notification. Activity Center uses its existing read, dismiss,
  Undo, and snooze actions for both new types. Reminder notes stay private.
- Hosted migration `20261230134822` applies repository migration
  `20261231230000_reactions_activity_127.sql`. Post-verification inventory
  showed 11 active accounts and 51 schedules after fixture cleanup. The
  hosted contract verified audience, multi-user counts and Realtime,
  unauthorized access, exact-content grouping, rescheduling, and
  revocation. The Build 125 Activity contract and hosted multiplayer and
  private media regression passed.
  [Architecture and discovery](/Users/seanforquer/Documents/Codex/Kebab-Reactions-127/REACTIONS-ACTIVITY-AUDIT.md) ·
  [Migration receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-migration-receipt.json) ·
  [Hosted feature contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-reactions-contract.log) ·
  [Hosted baseline Activity regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-activity-125-regression.log) ·
  [Hosted multiplayer regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/hosted-multiplayer-regression.log).
- Debug passed 319 tests and Release passed 318 tests in 28 suites. Native
  tests exercised iPhone 17 Pro Max and iPhone SE in light and dark,
  Accessibility Large, and Reduce Motion. They covered picker search,
  keyboard focus and dismissal, contributor attribution, exact reply
  reactions, wrapped chips, offline relaunch, missed reminders, and opening
  Activity and returning with the previous position. The hosted native test
  captured a collaborator's live reaction during scrolling with a stable
  entry text anchor and an unread bell.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Debug-SignedSource.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Release-SignedSource.xcresult) ·
  [Native author flow](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Author-Light-Verified.xcresult) ·
  [Native shared reply](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Shared-Dark-Verified.xcresult) ·
  [Native Activity and wrapping](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Activity-Wrap.xcresult) ·
  [Native Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/AX-Keyboard-Verified.xcresult) ·
  [Native Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Reduce-Motion.xcresult) ·
  [Native hosted scrolling](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Hosted-Live-Scroll.xcresult).
- Visual QA inspected native picker entrance and exit, one sheet during
  search, keyboard continuity, attribution, wrapped chips, and the live
  feed while scrolling.
  [Author and offline recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Author-Light-Verified.mp4) ·
  [Dark reply recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Shared-Dark-Verified.mp4) ·
  [Activity and wrapped chips recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Activity-Wrap.mp4) ·
  [Accessibility Large recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/AX-Keyboard-Verified.mp4) ·
  [Reduce Motion recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Reduce-Motion.mp4) ·
  [Hosted live scrolling recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Hosted-Live-Scroll.mp4).
- Simulator accessibility labels, selection traits, and actions were
  checked. Spoken VoiceOver and the felt sheet haptic await a physical
  iPhone.
- The signed archive and Apple Distribution IPA passed bundle, signature,
  hosted configuration, and external TestFlight eligibility checks. App
  Store Connect accepted 1.0 (127) at 9:01:41 a.m. ET on December 30, 2026
  and reported processing.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/Kebab-1.0-127.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/ipa-sha256.txt) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-127-Evidence.0Ylpdy/upload.log).
- App Store Connect asks for Apple sign-in in Safari. Build availability
  in `kebab-beta` and assignment to `kebab-beta-ext` are pending.
  [App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios).

## Client 126

Build 126 is the collection-navigation and feed-interaction polish pass.
It starts from the signed Build 125 source
`c45c8ec3d8603df10cbb398c241ffb7241b05d8c` on `codex/collection-126`.

- Subcollections move into the selected parent tab and a lightweight
  contextual selector. The tab uses individual width-based truncation
  for the parent and child, prioritizes the child, and reserves room for
  the slash and chevron. The breadcrumb uses 60% of the scrolling row's
  width at standard text sizes and can use 80% at accessibility sizes.
  The scroll view moves only as far as needed to reveal the selection.
  The selector wraps full names and marks the current destination.
- All-feed collection metadata opens the collection identified by the
  existing one-membership projection. Entry-body taps still open entry
  detail. The production change is client-side. The loopback QA script
  seeds synthetic collections and entries for regression coverage.
- The shared sheet entrance uses the same native soft impact at 0.65
  intensity. Presenter coverage verifies one feedback event per entrance
  across repeated presentation, layout changes, dismissal, and Reduce
  Motion.
- Show Less fades at 25% of the smaller of the entry height and usable
  viewport height and reappears at 30%. Its visibility measurement
  excludes the composer area. The viewport still reaches the screen
  bottom, with the existing 12-point gap above the composer and scrollable
  end clearance. Only tapping Show Less collapses the entry.
- The visual references were Kebab's existing tabs and sheets, the
  Build 122 floating-feed evidence, the Habit and Humane Product Design
  Brief, and the Multiplayer Technical Brief and Decision Ledger. Motion
  follows Emil Kowalski's guidance on short, purposeful, interruptible
  transitions and Reduce Motion.
  [Great Animations](https://emilkowal.ski/ui/great-animations) ·
  [You Don’t Need Animations](https://emilkowal.ski/ui/you-dont-need-animations).
- Debug passed 316 tests and Release passed 315 tests across 27 suites
  each. The iPhone 17 Pro Max and iPhone SE native scenarios checked
  parent and child selection, independent metadata and entry taps,
  long-name truncation, overflowing tabs, full accessibility labels,
  keyboard handoff, outside-tap and drag dismissal, light and dark,
  Accessibility Large, and Reduce Motion.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Debug-Stable.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Release-Stable.xcresult) ·
  [Light navigation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Nav-Light-ReleaseSource.xcresult) ·
  [Accessibility Large navigation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Nav-Dark-AX-Complete.xcresult) ·
  [Reduce Motion navigation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Nav-Reduce-ReleaseSource.xcresult).
- Visual QA inspected slide-in and slide-out video frames, full names
  and visible truncation, and the feed scrolling beneath and around both
  floating controls. The 13-line light and 42-line dark recordings show
  the pill fading before the entry leaves, returning on scroll back, and
  collapsing only when tapped.
  [Light navigation recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Nav-Light-ReleaseSource.mp4) ·
  [Dark Accessibility Large recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Nav-Dark-AX-Complete.mp4) ·
  [Reduce Motion recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Nav-Reduce-ReleaseSource.mp4) ·
  [Ordinary expanded entry](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/ShowLess-Ordinary-Stable.mp4) ·
  [Long expanded entry](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/ShowLess-Long-Stable.mp4).
- Simulator UI tests verified accessibility labels, selected traits, and
  actions. No physical iPhone was connected to verify spoken VoiceOver
  or the felt intensity of the soft impact.

- Signed Release source `1a8501419d5a99dd5545822189c11c1bd06ac526`. The archive and the Apple Distribution
  IPA passed signature, bundle, hosted configuration, and external
  TestFlight eligibility checks. App Store Connect accepted the upload
  at 8:11:55 a.m. ET on December 30, 2026 and reported processing.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/Kebab-1.0-126.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/ipa-sha256.txt) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-126-Evidence.uDOS1z/upload.log).
- TestFlight group availability is pending verification in App Store
  Connect. Its Safari session requires Apple sign-in before Build 126 can
  be verified in `kebab-beta` and assigned to `kebab-beta-ext`.
  [App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios).

## Client 125

Build 125 keeps Activity Center as the only inbox. The Release source is
`c45c8ec3d8603df10cbb398c241ffb7241b05d8c` on `codex/activity-125`.

- Pending access decisions appear first. Related share notices and replies
  group by authorized entry. Each expanded reply retains its own exact
  destination and receipt. Opening an unavailable entry does not mark it
  read. Back restores the Activity group and scroll position.
- Individual and group actions mark read, dismiss with an Undo control below
  the header, and snooze until 9 a.m. the next day in the viewer's time zone.
  Snoozed and dismissed activity can be restored in Activity. Snapshot-bound
  writes are idempotent and user-scoped. The account-scoped offline snapshot
  omits actor and excerpt details; pending actions retry on reconnection.
- All shows one text cue for a real unread reply. It opens the exact focused
  comment without reordering entries. Reading, snoozing, dismissing, hiding,
  deletion, and access loss are reflected by the corresponding authorized
  state.
- Hosted migration `20261230040625` corresponds to
  `20261231220000_multiplayer_activity_center_125.sql`. It adds nullable
  recipient state, an authorized page and cue projection, and a mutation
  RPC. The three-account MVP contract verified exact reply IDs, outsider
  denial, idempotent writes, atomic scope checks, snooze and restore, and
  tombstone and revocation behavior. It passed again for an entry filed
  in a shared collection, where collection membership alone could not
  read the entry before the explicit entry grant. The four-account hosted
  contract passed, including Realtime and private media. The final
  read-only inventory showed 11 active users and zero active fixtures.
  [MVP receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-activity-center-receipt.json) ·
  [Hosted MVP](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-mvp-contract.log) ·
  [Shared collection](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-mvp-collection-retry.log) ·
  [Hosted multiplayer](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-complete-regression.log) ·
  [Final inventory](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-post-verification-inventory.json).
- Debug passed 316 tests and Release passed 315 tests in 27 suites each.
  Native checks passed on iPhone 17 light with offline relaunch and retry,
  iPhone SE dark with Reduce Motion, iPhone SE Accessibility Large, and a
  hosted native revocation run. The runs verified priority, exact nested
  navigation, scroll restoration, mark read, snooze, Undo, and cue clearing.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Activity125-Debug.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Activity125-Release.xcresult) ·
  [Light UI](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/MVP-Native-Light.xcresult) ·
  [Dark UI](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/MVP-Native-Dark-Reduce-Motion.xcresult) ·
  [Accessibility Large UI](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Activity125-Accessibility-Large-Verified.xcresult) ·
  [Hosted native](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Verified-Native-Hosted.xcresult).
- Visual QA inspected the recorded feed cue, focused reply, grouped inbox,
  menu, offline state, and large-text controls.
  [iPhone 17 recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/MVP-iPhone17-light.mp4) ·
  [iPhone SE dark recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/MVP-Dark-Reduce-Motion.mp4) ·
  [Accessibility Large recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Activity125-Accessibility-Large-Verified.mp4) ·
  [Large-text screenshots](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/MVP-Accessibility-Visual).
- No physical iPhone was connected. The tests verified accessibility tree
  labels, traits, and action availability. Spoken VoiceOver and a physical
  TestFlight install remain to be checked. The latest Visual Polish Backlog
  and Product Vault Index were still unavailable, so the pass used the
  discovery reference lock and existing Kebab primitives. Collaboration
  push, permanent mute, and rich change history remain deferred.
- The Apple Distribution archive and IPA passed signature and bundle
  validation. App Store Connect accepted the signed upload on December 29,
  2026 at 11:23:59 p.m. ET.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Kebab-1.0-125.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/ipa-sha256.txt) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/upload.log).
- App Store Connect showed `1.0 (125)` as **Testing** in both
  `kebab-beta` and `kebab-beta-ext` by 11:28 p.m. ET. Internal assignment
  was automatic. The external group became available after TestFlight
  Beta App Review.
  [Internal confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Build-125-Internal.jpg) ·
  [External confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Build-125-External.jpg).

### Hosted authorization gate

Three hosted fixture accounts reproduced the mismatch after revoke and
leave. The base inbox returned zero rows. The identity inbox returned
one generic row after revoke and two after leave, with no entry or actor
details. The former member could still read two previously delivered
Realtime hints, while new collaborator activity did not reach that account.

`20261231210000_multiplayer_activity_authorization.sql`, hosted as
`20261230035027`, checks caller membership before the shared inbox
limit, scopes historical Realtime hints to active members, and sends the
former member an entry-scoped cache eviction signal. It preserves Hide
from All as a feed preference. The native client now lets Activity own the
pop for a revoked detail, so the detail and cached row clear together.

Both inboxes returned zero after revocation and leave in local and hosted
retests. The newly authorized collaborator received the share, the
remaining accounts received their expected reply activity, and the former
member could not load the root/thread or update the receipt. The native
hosted test verified the open detail and inbox row cleared and Back returned
to All. The four-account hosted multiplayer regression also passed.
[Baseline](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-authorization-baseline.log) ·
[Hosted rerun](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-authorization-after.log) ·
[Migration receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-activity-authorization-receipt.json) ·
[Native result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/Hosted-Native-Revocation-Fresh.xcresult) ·
[Hosted multiplayer regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-125-Evidence.vNDTg0/hosted-multiplayer-regression.log).

## Client 124

Build 124 adds one soft iOS impact at the start of each shared Kebab sheet
entrance. Build 123 was already available in both TestFlight groups.
The signed source is `ece03d47181ef960b6e6f4587f73a87c4c2fb8c2`
on `codex/polish-124`.

- The presenter increments a feedback sequence in the transaction that starts
  the existing sheet animation. The shared host requests a native SwiftUI
  soft impact at 0.5 intensity. The existing presentation guard excludes
  canceled mounts, stale callbacks, duplicate requests and geometry updates.
  Internal form steps, dismissal,
  drag and keyboard changes leave it alone. The app audit found no other
  executable haptic calls.
- Sheet appearance, geometry and transition rules are unchanged. The feedback
  follows the same entrance event when Reduce Motion selects the existing
  fade. iOS determines delivery according to hardware and system settings,
  including accessibility vibration. Native pickers and legal readers keep
  their existing system presentation.
  [Apple haptic guidance](https://developer.apple.com/documentation/applepencil/playing-haptic-feedback-in-your-app?changes=_6) ·
  [iPhone vibration accessibility setting](https://support.apple.com/guide/iphone/turn-off-vibration-iphd722c9100/ios).
- Debug passed 313 tests and Release passed 312 tests across 26 suites
  each. The presenter regression exercises reentry, both motion settings,
  premature and interrupted presentations, resize, rerender and dismiss.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Debug.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Release-Retry.xcresult).
- Native iPhone 17 light and dark runs covered Entry Actions, Reminder and
  Share, including replacement, a canceled drag returning to the same
  position, drag and outside-tap dismissal, and keyboard focus. The expired
  invitation opened and dismissed with Reduce Motion on the iPhone 17
  recipient simulator. An iPhone SE run repeated the sheet sequence with
  Reduce Motion enabled in Settings.
  The captured sheets were visually reviewed, including the share form
  above the iPhone SE keyboard.
  [Light and dark native results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Native-Sheets.xcresult) ·
  [iPhone SE sheet scenario](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Native-Sheets-SE-Reduce-Motion.xcresult) ·
  [Invitation with Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Native-Invitation-124.xcresult) ·
  [Sheet screenshots](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Sheet-Review).
- No physical iPhone was connected. Haptic strength, perceived timing and
  vibration-setting suppression still need device verification.
- The signed Apple Distribution archive and exported IPA passed signature
  and bundle validation. Apple accepted the upload at 10:08:40 p.m. ET on
  December 29, 2026.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Kebab-1.0-124.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/ipa-sha256.txt) ·
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/upload.log).
- App Store Connect showed the upload as **Complete** and `1.0 (124)`
  as **Testing** in both `kebab-beta` and `kebab-beta-ext` by 10:12 p.m.
  ET. Internal assignment was automatic. The external group became
  available after TestFlight Beta App Review.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7) ·
  [Internal status screenshot](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-124-Evidence.0KwTRl/Build-124-Internal.jpg).

## Client 123

Build 123 is the composer and Activity Center alignment pass from
`d121af359997063b6c98ec6dbf944091789d6a4a`. The signed source is
`7efa18aa605229aa9548db681ed38d7605e9836a` on `codex/polish-123`.

- The shared compact composer moves the Inter Medium placeholder down and
  the TextKit Inter Regular line up by a Dynamic Type-scaled half point at
  the default size. The top and bottom text insets still have the same
  combined height. The compact capsule and controls keep their measured
  height and bottom anchors through wrapping, keyboard movement, and
  attachment previews. The full-screen editor keeps its own insets.
- Activity Center uses the Entry and Comment `DetailHeaderBar` and the same
  top safe-area treatment. The previous Activity title center was 84 pt
  from the top of the display and the detail title center was 72 pt.
  Build 123 measured 72 pt for both. The chevron hit frame was
  `(16, 50, 24, 44)` in both screens. The sampled chevron and divider
  pixels matched Entry and Comment. Scroll position and Back were exercised
  across repeated pushes and interactive swipe-back.
- Reviewed iPhone 17 light and iPhone SE dark screenshots for empty,
  focused, one-line, wrapped, keyboard-visible, photo and full-screen
  editor states. The sampled text centers were within half a point of the
  capsule center. The Activity screenshots use the rendered Entry and
  Comment screens as the reference and include Accessibility Large.
  [Composer comparison](</Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Visual/Review/Composer optical alignment.png>) ·
  [Header comparison in light mode](</Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Visual/Review/Header comparison light.png>) ·
  [Header comparison in dark mode and Accessibility Large](</Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Visual/Review/Header comparison dark.png>) ·
  [Pixel measurements](</Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Visual/Composer pixel measurements.txt>) ·
  [Full screenshots](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Visual/Review).
- Debug passed 312 tests and Release passed 311 tests across 26 suites each.
  Nine targeted native runs passed, including photo picker and editor
  handoff, Reduce Motion, Accessibility Large, Activity restoration and
  the full-height feed with Show Less.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Debug.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Release.xcresult) ·
  [iPhone 17](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Verified-Composer-17.xcresult) ·
  [iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Verified-Composer-SE.xcresult) ·
  [Show Less regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Feed-Regression.xcresult) ·
  [Activity navigation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Activity-Navigation-Regression.xcresult).
- The legacy contextual-sheet probe timed out waiting for Edit entry at
  the same step on the Build 122 baseline and Build 123.
  [Build 122 result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Sheet-Build-122-Baseline.xcresult) ·
  [Build 123 result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Sheet-Owned-Entry.xcresult).
- [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Kebab-1.0-123.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/ipa-sha256.txt).
- Apple accepted the signed upload on December 29, 2026 at 8:21:04 p.m. ET.
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/upload.log).
- App Store Connect showed `1.0 (123)` as **Testing** in both
  `kebab-beta` and `kebab-beta-ext` by 8:25 p.m. ET. Internal assignment
  was automatic. External testers were enabled through TestFlight Beta
  App Review.
  [Internal confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Build-123-Internal.jpg) ·
  [External confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-123-Evidence.JpjngX/Build-123-External.jpg).

## Client 122

Build 122 corrects the Show Less presentation from Build 121. The expanded
feed previously applied bottom padding outside a clipped scroll view, which
ended the viewport above the floating controls. That clearance now scrolls
after the last row. The feed viewport extends through the bottom safe area
to the display edge, and the composer continues to avoid the keyboard in
its own layer.

- Show Less sits 12 points above the existing composer. It fades out when
  the expanded row leaves the viewport and reappears when 12 points of the
  row are visible again. The small return threshold prevents edge flicker.
  Navigation hides the pill and measures the same expanded row when the
  feed comes back onscreen. Tapping Show Less collapses its row. When
  several rows are expanded, the pill targets the most recently expanded
  visible row.
- Native recordings show text and separators moving behind and around the
  two controls, through the gap, and below the composer on iPhone 17.
  At rest and while expanded, the viewport bottom measured 874 pt on iPhone
  17 and 667 pt on iPhone SE, matching the bottom of each display.
  The final collection row and its comment action were reachable above
  both controls. The keyboard scenario kept the full-height feed viewport.
  [iPhone 17 light recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/iPhone17-Light-Scrolling.mp4) ·
  [iPhone SE dark recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/iPhoneSE-Dark-Scrolling.mp4) ·
  [Light frames](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/Light-Review.png) ·
  [Dark frames](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/Dark-Review.png) ·
  [Last entry and keyboard](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/Last-Entry-Verified-Frames).
- Debug passed 312 tests and Release passed 311 tests across 26 suites
  each. Eight native checks passed across light mode, dark mode, Reduce
  Motion, Accessibility Large, both quick-top scenarios, the last entry
  with the keyboard, and the compact composer’s paste and Send behavior.
  The light scenario verified that the pill stays past the former timer,
  hides on leaving, returns on scrolling or navigating back, and collapses
  only on activation. The last-row check uses the fixture’s loopback
  `--extended-activity --client-122` option.
  [Debug results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Debug-Final.xcresult) ·
  [Release results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Release-Final.xcresult) ·
  [Light native results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/Acceptance-Light.xcresult) ·
  [Dark native results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/Acceptance-Dark.xcresult) ·
  [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Visual/Reduce-Motion.xcresult) ·
  [Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Accessibility-Large.xcresult) ·
  [Quick top](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Quick-Top-Final.xcresult) ·
  [Composer regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Composer-Regression.xcresult) ·
  [Last-entry native results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Last-Entry-Geometry.xcresult).
- Signed source `963abe448c9637910f4bf915a8f496692fe866ef` on
  `codex/polish-122`. The Release package was validated for version
  `1.0 (122)`, bundle `com.sean.kebab`, team `CPAS7LJ7Q5`, and internal
  and external TestFlight eligibility. This was a client-only correction.
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/Kebab-1.0-122.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/ipa-sha256.txt).
- Apple accepted the upload on December 29, 2026 at 7:00:57 p.m. ET.
  At 7:03:49 p.m. ET, TestFlight notified an existing tester that Build
  122 was available. App Store Connect requires fresh Apple authentication.
  The group dashboards remain unverified, and assignment to
  `kebab-beta-ext` is pending.
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-122-Evidence.olcyeh/upload.log) ·
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).

## Client 121

Client-only follow-up to Build 120 source
`7ba3a4893fc437bf1f48ce3a7af48106e2753b92`. The
[Build 121 audit](BUILD-121-AUDIT.md) records the original clipboard behavior,
the existing preview and metadata paths, and the missing entry points.

- Removed the composer layer's bottom gradient and safe-area extension. Feed
  glass is clipped to the existing composer capsule so its optical shadow
  never doubles as a background. The Show Less capsule remains independent,
  with its visible edge 12 points above the composer.
- Show Less starts its 15-second inactivity timer after the expansion
  animation completes and the pill is mounted. Its visibility is independent
  of feed refreshes and of the post's expanded content. Tap, scroll, quick-top,
  composer interaction, and navigation can dismiss it immediately.
- Compact and full-screen editors share link and file draft state and preview
  components. Pasted links in comments, replies, and edits persist as ordinary
  URL paragraphs through the existing authorized body write. Edited roots reuse
  the existing link card fallback for standalone URLs. New-root capture keeps
  the established link attachment and title/image enrichment behavior.
- Native paste accepts standalone photos, provider-backed clipboard images
  and files, bare web URLs, and supported bold, italic and strike in the
  rich editor. The same attachment draft, outbox, and access rules handle
  removal, offline recovery, and retry. The Storage simulator fixture now
  supports owned test PDFs and JPEG thumbnails. No hosted migration was needed.

### Verification and release

- Signed source `a0c86635839fcf747f1e28c8817a3e1c4ef388c4` on `codex/polish-121`.
- Debug passed 310 tests and Release passed 309 tests, in 26 suites each.
- Fourteen targeted native runs passed across iPhone 17 and iPhone SE. They
  verified the 15-second pill in standard and Reduce Motion modes, the
  12-point composer gap, explicit dismissal and collapse, cold relaunch,
  staged links across capture and thread editors, URL metadata and fallback,
  keyboard and edit-menu paste, bold, italic and strikethrough through native
  RTF paste and posting, attachment removal and posting, and recovery from an
  offline relaunch and a failed PDF upload. Captures include
  Accessibility Large with the keyboard shown and hidden, light mode and
  dark mode. Sampled pixels beside and below the composer matched the feed
  background in the resting, expanded, timed-out, and keyboard-visible
  comparisons.
  [iPhone 17](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Final-iPhone17.xcresult) ·
  [iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Final-SE.xcresult) ·
  [Dismissal](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/SE-Interaction-Retry.log) ·
  [Edited entry](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Root-Edit-Final.xcresult) ·
  [Plain-text paste](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Plain-Paste-Final.xcresult) ·
  [Rich-text paste](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Rich-Paste-Final.xcresult) ·
  [Photo and file](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Media-Final.xcresult) ·
  [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Reduce-Motion-Final.xcresult) ·
  [Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Accessibility-Large-Final.xcresult).
- Apple accepted the signed `1.0 (121)` upload on December 29, 2026 at
  5:22:34 PM ET. At 5:28:23 PM ET, TestFlight notified an existing tester
  that Build 121 was ready to test. App Store Connect requires fresh Apple
  authentication. **Testing** in `kebab-beta` and `kebab-beta-ext` remains
  unverified in the group dashboards, and external assignment is pending.
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/upload.log) ·
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).
- [Visual evidence](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Visual/Review) ·
  [Composer pixel samples](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Visual/composer-pixel-samples-final.txt) ·
  [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/Kebab-1.0-121.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-121-Evidence.AdY6nb/ipa-sha256.txt).

## Client 120

Build 120 is a client-only polish pass from Build 119 source
`d71205c06151222c9f948d5d1975952264d89e06`. The hosted backend and migration
history carry forward from Build 119.

- Contextual sheets use the shared 8-point leading, trailing, and bottom
  gutter, including above the keyboard. The Build 119 Plus glass and
  22-point upper corners carry forward. The lower corners are concentric
  with the device contour and use the same continuous 22-point minimum
  on the square-cornered iPhone SE. Fill and clipping share one visible
  outline, with the glass's optical rim outside that outline.
- The presenter mounts one sheet, waits for its geometry and any outgoing
  keyboard, and holds the measured height while translating the whole surface.
  It uses the same 250 ms motion on exit and a 120 ms fade with Reduce Motion.
  The single presenter retains replacement, canceled drag, outside dismissal
  and accessibility escape behavior. The native legal readers and system
  pickers retain their platform presentation.
- Show Less keeps its independent capsule and 44-point minimum hit area.
  Its visible bottom is 12 points above the composer, with the feed visible
  in the gap. Scrolling, Jump to newest, a feed tap, composer interaction,
  navigation, or 10 seconds dismiss the pill while keeping the post expanded.
  Activating the pill collapses the post and preserves the feed anchor.

### Verification

- Debug passed 307 tests and Release passed 306 tests across 26 suites in
  each configuration. Thirteen targeted native scenarios passed, covering
  cold and repeat presentation, replacement, outside tap, canceled and
  committed drag, invitation and signed media preview, share by email,
  reminder editing and keyboard, collection and profile actions, unsynced
  edit discard, Accessibility Large, and Reduce Motion. Feed checks exercised
  direct collapse, viewport anchoring, Jump to newest, entry and outside taps,
  navigation to Activity Center, composer focus and options, scrolling, and
  inactivity. After passive dismissal the same posts stayed expanded.
- The iPhone 17 (3×) captured 24-pixel gutters in light mode at rest and
  above the keyboard. The iPhone SE (2×) captured 16-pixel gutters in
  dark mode at rest and above the keyboard. The top and bottom edges have
  one material transition. Video frame samples tracked the grabber and
  first action icon at steady offsets from the glass edge during slides
  and interactive drag. Native accessibility frames measured the 12-point
  Show Less gap.
- [Visual evidence](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/Visual/Review) ·
  [Gutter pixel samples](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/Visual/gutter-pixel-samples.txt) ·
  [Motion frame comparison](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/Visual/Review/iPhone17-sheet-motion.png) ·
  [Sheet motion recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/iPhone17-Sheets.mp4).

### Release

- Signed source commit `7ba3a4893fc437bf1f48ce3a7af48106e2753b92` on `codex/polish-120`.
- [Signed 1.0 (120) archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/Kebab-1.0-120.xcarchive) ·
  [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/ipa-sha256.txt).
- Xcode completed the TestFlight upload at 4:36:58 p.m. ET on December 29,
  2026. Apple's upload response was `Uploaded package is processing`.
  The App Store Connect browser session requires sign-in before confirming
  internal assignment, adding the external group, and verifying Testing.
  [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-120-Evidence.nZdQGp/upload.log).

## Client 119

Build 119 uses one edge-to-edge contextual sheet for entry and comment
actions, Share, Invitation, reminders, collection and profile actions,
and discard confirmation. It reuses the Plus menu’s Liquid Glass and
Reduce Transparency treatment. The material extends past the clipped
contour to keep the optical rim outside the sheet. The upper corners are
22 points. UIKit resolves the physical lower corners from the window
independently of the keyboard. Titleless action sheets retain the
accessible grabber. Sheets enter and exit by translation, reduce to a
short fade with Reduce Motion, and retain the single presentation slot.
[Investigation and design decisions](BUILD-119-INVESTIGATION.md).

- Copy Link success and failure use the same capsule, position, animation,
  and VoiceOver announcement. Retry remains available in the sheet.
- Show More animates the layout below the tapped entry with scroll offset
  adjustment disabled. The feed reserves space for Show Less above the
  composer. Entry Detail starts expanded. Jump to newest resolves the
  permanent feed edge in one geometry transaction, including the first
  return after a cold start. Management actions remain in the entry menu.
- Search retries a scan invalidated by a concurrent local change and can
  use verified entry pages if the collection-membership fetch fails.
  Random, Lists, Resurfaced, Photos, and Recent activity remain reachable
  on an empty journal. Shared results and lens entry taps recheck access.

### Hosted attachment migration

Applied `20261231200000_multiplayer_legacy_invitation_media_119.sql` to
`bjhyaqjimicxtgulvnrl`. The hosted ledger records `20261229201602` as
`kebab_multiplayer_legacy_invitation_media_119_0cff61ab654d`. The read-only
preflight confirmed 11 active users, 1,797 entries, and the existing
private `entry-files` bucket and authorization policies. The SQL replayed
twice locally. Deployment added functions and grants without copying
objects, migrating entry rows in bulk, or changing bucket policies. The
read-only catalog and aggregate data inventory served as the backup
evidence for this release.

At link creation, legacy owned JPEGs and video thumbnails are copied to
private Storage. The server verifies ownership and copy metadata under
the entry locks and uses the existing invitation transaction, preview,
email, expiration, and recipient signing rules. Retries reuse deterministic
keys. Missing, foreign, and unrecognized media stay protected. The
historical source objects are preserved for existing data and cleanup.

### Verification

| Check | Result |
| --- | --- |
| Complete suites on the signed source | 306 Debug tests and 305 Release tests passed across 26 suites in each configuration. |
| Simulator | iPhone 17 and iPhone SE (3rd generation) on iOS 26.5. Coverage included cold and repeat jumps, one-pixel viewport anchoring on expansion and collapse, fully expanded detail, the shared keyboard edge for the feed and composer, light and dark sheets, short and committed drags, outside dismissal, Reduce Motion, Accessibility Large, and unsynced-edit discard confirmation. Search retrieved old content after an offline relaunch and navigated through all five Explore paths. |
| Sharing | Copy Link retry and toast placement, signup handoff, signed photo viewing, and hosted native acceptance passed. The web landing showed a redacted preview and the beta install link before app handoff. Native acceptance opened the exact hosted entry and wrote one acceptance event. |
| Hosted regression | Four disposable accounts verified legacy root and nested media, ownership checks, failed-copy rollback, raw signed bytes, email, two reusable-link recipients, and outsider denial. The three-account Build 118 regression and the full four-account multiplayer contract passed on the same backend, including Realtime and signed media. The read-only inventory found 11 active users and zero active fixture accounts. The full-contract test verified all four additional fixtures were cleaned up. |
| Visual QA | Pixel sampling verified the bright rim was removed. Captures show display-specific lower corners on both phone sizes, keyboard-visible and keyboard-hidden sheets, success and error toasts, and the expanded feed above the composer. |

A physical-device TestFlight install and spoken VoiceOver playback were
outside simulator verification. The accessible dismissal control, action
labels, and announcement path were exercised or inspected in the app.

[Visual evidence](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Visual/Review) ·
[Sheet edge measurements](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Visual/sheet-edge-pixel-samples.txt) ·
[iPhone 17 motion recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Visual/iPhone17-sheet-feed-motion.mp4) ·
[Debug results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Debug-ReleaseSource-Retry.xcresult) ·
[Release results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Release-ReleaseSource.xcresult)

### Signed archive and TestFlight

- Release source `d71205c06151222c9f948d5d1975952264d89e06` on
  `codex/premium-119`. [Signed 1.0 (119) archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Kebab-1.0-119.xcarchive).
- The exported IPA passed deep signature and entitlement verification for
  `com.sean.kebab`, Apple Distribution team `CPAS7LJ7Q5`, hosted multiplayer,
  and external TestFlight eligibility. [Package verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/ipa-verification.json).
- App Store Connect accepted the signed upload on December 29, 2026, at
  3:44 p.m. ET. [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/upload.log).

- App Store Connect showed 1.0 (119) as **Testing** in both `kebab-beta`
  and `kebab-beta-ext` on December 29, 2026, at 4:01 PM ET. The external build
  was submitted through TestFlight Beta App Review.
  [Internal group](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Build-119-Internal.jpg) ·
  [External group](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-119-Evidence.UR5Apo/Build-119-External.jpg).

## Client 118

Build 118 fixes invitation sharing for supported editor attachments and
restores retrieval of older private and authorized shared entries.
[Build 118 investigation and design decisions](BUILD-118-INVESTIGATION.md).

- Share uses one global capsule for both success and failure. A failed
  attempt keeps the actions available. Unsupported or missing media receives
  a specific reattachment message.
- Contextual sheets use a 24-point contour, a translucent tinted material,
  one inset border, and an opaque fallback for Reduce Transparency. Existing
  dismissal and keyboard behavior use the shared presenter. Reminder presets
  stack at accessibility sizes and author names can wrap in full.
- Long feed entries keep their own scope's reading position on expansion and
  collapse. A glass Show Less pill sits just above capture. Entry Detail
  opens the full entry. After posting, the entry's three-dot menu handles the
  edit, collection and reminder commands.
- Jump to newest has a fixed target above the lazy list. Buffered arrivals
  are applied without animating the row mutation.
- Search uses a keyset-paged corpus independent of feed pagination. It
  indexes old and current entries, nested replies, rendered rich text,
  checklists, filenames and collection names. Recent work and populated
  Random, Lists, Resurfaced, Photos and Files shortcuts are available on the
  landing. The private corpus survives offline relaunch. Shared results are
  revalidated and kept in memory rather than written to the Search cache.

### Hosted change

Applied `20261231190000_multiplayer_invitation_media_118.sql` on
`bjhyaqjimicxtgulvnrl`. The hosted ledger records
`20261229184915` as
`kebab_multiplayer_invitation_media_118_09afdcb3a8fe`.
The migration extends the invitation normalizer and adds a paged read RPC.
It creates no buckets, table rows or object copies at deployment. When an
author shares an eligible thread, the normalizer verifies each existing
owner-bound object and registers its metadata in the same transaction that
grants the share context. Original bytes and thumbnails stay in the private
`entry-files` bucket. Recipients obtain signed URLs through existing
membership policies. Reusable invitations continue to open the root thread,
including its attachments and attached replies.

The release used a read-only hosted inventory followed by two local migration
replays. No full database dump was taken in this release. The hosted test
used three disposable accounts and verified their cleanup. It covered
single and multiple photos, video original and thumbnail authorization,
email acceptance by the provider, duplicate link claims, exact entry/reply
projection, outsider denial, hidden contexts, deleted entries and cross-account
Search isolation. Expiration was tested locally.

### Verification

| Check | Result |
| --- | --- |
| Full suites | 305 Debug and 304 Release tests passed across 26 suites in each configuration on the archive source. |
| Native feed and Search | 14 distinct native scenarios passed on iPhone 17 and iPhone SE. iPhone 17 repeated the cold jump with slow loads and exercised the jump again after returning from Entry Detail. The expanded row stayed visible. Search opened an old result, preserved its query on Back, handled a rapid edit and empty result, and found the same private entry after an offline relaunch. |
| Native sharing | The failure and success toasts were captured in the same position. Native tests opened an attachment-bearing preview and displayed the signed photo after acceptance. Canonical HTTPS handoff, offline invitation relaunch, Reduce Motion, and Activity Center Back and swipe-back passed. |
| Accessibility and sheets | iPhone SE at Accessibility Large showed a complete long byline and stacked reminder preset dates. Light and dark captures included keyboard-visible and keyboard-hidden sheets, canceled drag, committed dismissal, and outside tap. |

[Error toast](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-error-toast.png) ·
[Success toast](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-success-toast.png) ·
[Glassy Share sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-glass-share.png) ·
[Sheet with keyboard](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/116-reminder-keyboard-dark.png) ·
[Expanded feed](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-expanded-feed.png) ·
[Full Entry Detail](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-expanded-detail.png) ·
[Search landing](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-search-landing.png) ·
[Older Search result offline](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-offline-older-result.png) ·
[Attachment preview](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-attachment-preview.png) ·
[Long byline on iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-long-byline-se.png) ·
[Reminder presets on iPhone SE](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-reminder-presets-se.png) ·
[Cold jump before](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-cold-before-jump.png) ·
[Cold jump after](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Visual/Review/118-cold-after-jump.png).

Legacy public-bucket images and external attachment descriptors require
reattachment through the current editor before sharing. This keeps older
public object references outside the private signing path. The hosted video
test checked exact signed fixture bytes and permission boundaries. Physical
TestFlight installation and on-device video playback remain unverified.
The Robinhood and Search screenshots mentioned in the brief were unavailable.
The investigation records the written direction, Kebab reference, and
Refero screens used.

### Signed archive and TestFlight

- Branch `codex/premium-118`. Release source
  `22a8dc3b24b200386266474d586f9de2ff5127b0`.
- [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Kebab-1.0-118.xcarchive) and
  [validated IPA](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/export/kebab.ipa).
  Verified `com.sean.kebab` 1.0 (118), Apple Distribution team
  `CPAS7LJ7Q5`, TestFlight beta reports, hosted multiplayer and the existing
  associated domain. IPA SHA-256
  `853448beeb5cd23d3fee87bb2659f30ddcc87a25ecc45d6e036ee07719d98284`.
  [IPA verification record](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/ipa-verification.json).
- App Store Connect accepted the existing signed Build 118 archive at
  19:26 UTC on December 29, 2026. Build 118 passed TestFlight Beta App
  Review and is **Testing** in both `kebab-beta` and `kebab-beta-ext`.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).
  [Internal confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Build-118-Internal.jpg) ·
  [External confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/Build-118-External.jpg) ·
  [Successful upload log](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-118-Evidence.IebIzY/upload-unlocked.log).

## Client 117

Build 117 applies the [premium audit](PREMIUM-AUDIT.md) to the existing Kebab
interface. The audit records the Build 116 inventory, Product Vault and
Refero research, decision ledger, measured baseline contrast, and priorities
with release and regression risks.

- Centralized SwiftUI and UIKit color roles for text, actions, reminders,
  resurface counts, elevated surfaces, selection, disabled controls, and
  media. Light resurface text rose from 2.64:1 to 5.35:1, and light success
  text rose from 4.41:1 to 5.37:1. Reduce Transparency gives the composer
  opaque surfaces. Accessibility sizes let bylines and sheet headings wrap.
- Reused the common motion system for sheets, editor and collection
  handoffs, and transient feedback. Transition completion and cancellable
  focus tasks keep dismissed editors from taking over the keyboard.
  Search returns to the live query. Native Activity Center Back and
  edge-swipe preserve the list position.
- Activity Center shows a Retry action after a failed first fetch and
  preserves current rows when a refresh fails. A posted photo shows
  loading, retryable failure, or unavailable status. Retry uses the existing
  signed-media loader. Both recoveries have accessible controls.

The hosted backend, migrations, invitation rules, photo and gallery
geometry, and durable outbox contracts remain at the Build 116 baseline.
Native scenarios used local two-account fixtures. The public invitation
link used the existing HTTPS and association host.

### Verification

| Check | Result |
| --- | --- |
| Complete Debug and Release suites | 303 Debug and 302 Release tests passed across 25 suites in each configuration on the archive source commit. |
| Native iPhone 17 and iPhone SE | 25 distinct scenarios passed. Coverage included capture and editing, rich text and checklists, media drafts and posted photos, offline relaunch, nested replies and initials fallback, Search, Activity Center, reminders, invitations, and contextual sheets in light and dark appearances, Accessibility Large, and Reduce Motion. Long bylines, reminders, and single-photo and multi-photo shared posts were also checked on iPhone SE at Accessibility Large. |
| Native recovery and navigation | Slow, missing, and failed photos, successful signed retry, accessible Close, visible Activity Retry, repeated Back and interactive edge-swipe, and no stale collection keyboard focus after dismissal. |
| Pixel verification | Entry Actions, Reminder and Share measured on iPhone 17 in light mode and iPhone SE in dark mode at Accessibility Large. The straight border was one point on every side. Reflected corners differed by at most one physical pixel. The curved-border medians were 3.00 px on iPhone 17 and 1.94 px on iPhone SE. |

[Photo-state captures](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/Photo-Recovery.png) ·
[Activity recovery](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Activity/117-activity-retry-dark.png) ·
[Accessibility Large reminder](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/116-reminder-keyboard-dark.png) ·
[Activity edge-swipe sequence](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/Activity-Back-Sequence.png) ·
[Reminder drag and keyboard sequence](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/Sheet-Drag-Sequence.png) ·
[Long byline and reminder](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/Long-Byline-Reminder-SE.png) ·
[Shared gallery at Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/Shared-Gallery-SE.png) ·
[iPhone 17 pixel audit](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Sheet-Pixels-Light.json) ·
[iPhone SE pixel audit](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Sheet-Pixels-SE.json).

The Product Vault's iOS audit was included in the Engineering Handoff. The
standalone Visual Polish Backlog was unavailable. Published Emil Kowalski
skill files supplied the craft references. The simulator checks cover
accessibility labels, hit areas and type sizes. Physical-device TestFlight
installation, full hardware VoiceOver and Switch Control traversal, IME,
and instrumented performance remain open. Notification cadence, reactions,
export, and cross-platform work remain outside this release.
At Accessibility Large on iPhone SE, the reminder preset rows still
truncate some labels and dates. The optional note field still uses the
system's faint placeholder. Long bylines can truncate visually after
two lines while retaining the complete name in their accessibility label.

### Signed archive and TestFlight

- Branch `codex/premium-117`. Signed Release source
  `8d7e84cb23051cf0b01a51acd27c6332cb4349a7`.
- [Signed Release archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Kebab-1.0-117.xcarchive).
  Validated `com.sean.kebab` 1.0 (117), Apple team `CPAS7LJ7Q5`,
  hosted multiplayer, Apple beta entitlements, and the signed
  `applinks:guser4579.github.io` association. Exported IPA SHA-256
  `2bf9597c175b5493fe02b30e1a27a3b6c1c60aec87ac90185a2fea079b43d187`.
- App Store Connect accepted the upload at 17:59 UTC on December 29, 2026.
  Build 117 passed TestFlight Beta App Review and is **Testing** in both
  `kebab-beta` and `kebab-beta-ext`.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).
  [Internal confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Build-117-Internal.jpg) ·
  [External confirmation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Build-117-External.jpg).

## Client 116

Build 115 gave the top and bottom separate corner rules, then applied them
independently to its fill, centered stroke, and mask. Pixel sampling on
iPhone 17 found that the straight border was three pixels, but the Reminder
sheet's lower curves grew to about six pixels with the keyboard visible.
The system keyboard's own rim is a separate surface below the existing gutter.

Build 116 resolves the display's resting inset corner radius at the
sheet host and uses it for all four corners. It keeps the app's 8-point
side and bottom gutter and uses a 32-point minimum on displays with
squarer edges. The keyboard and drag translate the sheet without
recalculating the radius. One continuous path clips the opaque fill and
centered stroke together, leaving a single 1-point inner border. The shared
layout rounds its height to the display's pixel grid, including at scaled
text sizes. The sheet has no separate shadow, material outline, or
screen-specific shape override.

Entry and comment actions, Share, Reminder and Edit Reminder, invitations
and private-reference requests, collection actions, profile photo, and
unsynced-edit confirmation use this same surface and presenter.
The existing delete action lives in the Entry Actions sheet. Native
pickers and full-page legal readers retain their system presentation.
Build 116 preserves the existing invitation contract, navigation, type,
and hosted deployment.

### Verification

| Check | Result |
| --- | --- |
| Complete Debug and Release | 301 Debug and 300 Release tests passed across 24 suites each. |
| Focused native scenarios | Twelve native scenarios passed on iPhone 17 and iPhone SE. Coverage includes share by email and link, Entry Actions and delete, collection and profile photo, discard confirmation, reminder edits, invitation replacement, signup, HTTPS handoff, Reduce Motion, and Activity Center navigation. |
| Pixel audit on iPhone 17 | In Reminder with its keyboard visible, measured curve medians were 3.00 px on all four corners. Share before and after keyboard, Entry Actions, Edit Reminder, Invitation, and Reduce Motion captures were compared at native 3× resolution. |
| Pixel audit on iPhone SE | At Accessibility Large, dark Reminder curve medians were 1.94 px on all four corners with or without the keyboard. Share and Entry Actions were also checked at native 2× resolution. |
| Gesture and keyboard review | The short drag returned the sheet to its starting position. A committed drag dismissed the sheet and keyboard together. After Share's keyboard closed, the sheet returned to its original gutter. |

The [pixel audit](kebab/verification/measure_sheet_perimeter.py)
compares the four reflected outlines and samples the border directly in
the original simulator PNGs. Across the measured states, reflected corners matched within one physical
pixel and the straight border measured one point. The sample bands sit
outside the system home indicator's rendering. Physical-device TestFlight installation remains
unverified.

[Build 115 and 116 Reminder corner comparison](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-116-Evidence.YoIDby/Visual/Build116/Reminder-Corners-Before-After.png) ·
[iPhone 17 pixel measurements](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-116-Evidence.YoIDby/Pixels-Light17-Build116.json) ·
[iPhone SE pixel measurements](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-116-Evidence.YoIDby/Pixels-DarkSE-Build116.json) ·
[Gesture and keyboard sequence](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-116-Evidence.YoIDby/Visual/Build116/Sheet-Gesture-Sequence.png) ·
[Invitation and Reduce Motion captures](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-116-Evidence.YoIDby/Visual/Build116/Invitation).

### Signed archive and TestFlight

- Signed Release archive
  `/Users/seanforquer/Documents/Codex/Kebab-TestFlight-116-Evidence.YoIDby/Kebab-1.0-116.xcarchive`,
  built from `9a7a326b25eafe111ad16eef09570bb7b5c15c01` on `codex/polish-116`.
  Verified `com.sean.kebab` version `1.0 (116)`, Apple team `CPAS7LJ7Q5`,
  hosted multiplayer, and the signed `applinks:guser4579.github.io` entitlement.
  IPA SHA-256 `ef45374691642f0c6a53083c7bd71b7bd8b438b5cfec339973526d71d9ec4df3`.
- App Store Connect accepted the upload at 17:27 UTC on December 29, 2026.
  Build 116 passed TestFlight Beta App Review and is **Testing** in both
  `kebab-beta` and `kebab-beta-ext`.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).
  Both group screenshots are in the evidence directory.

## Client 115

Entry and comment actions, Share, invitations and private-reference
requests, Reminder, collection actions, profile photo actions, and the
unsynced-edit confirmation now use one contextual sheet presenter. It uses
the same enter and exit timing, outside-tap and swipe dismissal, spring-back
for a canceled drag, and the system Reduce Motion setting. A replacement
waits for the outgoing sheet to finish. The sheet uses symmetric, concentric
lower corners and one inset border. The sheet follows its keyboard while
the underlying composer stays in place and keeps its draft. Platform
pickers, full-page legal readers, and system alerts remain native.

Feed and Activity Center timestamps use Build 113’s Inter Regular 14-point
secondary style, vertically centered beside the author. Activity Center
and its entry detail share one native navigation path. Back and swipe-back
return to the existing Activity Center scroll position. Entry detail
opened from All still returns to All.

Build 115 uses the existing hosted schema, invitation rules, seven-day
links, preview, authentication, and link hosting. Verification used local fixtures and read-only checks of the hosted landing
and Apple association. The app continues to use the Build 114 deployment. The public landing returned HTTP 200
and Apple’s association CDN returned the signed Kebab app identifier.

### Verification

| Check | Result |
| --- | --- |
| Complete Debug and Release | 301 Debug and 300 Release tests passed across 24 suites each. |
| Native Activity Center | Three push/pop cycles, one using an interactive edge swipe. The same row returned within 3 points of its original position. All → entry → All also passed. |
| Native sheets and visual QA | Eleven distinct native scenarios passed across iPhone 17 and iPhone SE. Visual review covered light and dark mode, Accessibility Large, Reduce Motion, and keyboard alignment. Gestures covered canceled and committed drags, outside taps, an unsynced edit kept on dismissal and then explicitly discarded, collection and profile actions, and reminder save, cancel and clear. |
| Native invitation regression | Share by email and copy, invitation replacement, account creation with pending invitation preserved through relaunch, offline acceptance recovery, and canonical HTTPS handoff on the simulator passed. |
| Local backend and web | The reusable invitation SQL contract and seven web and Edge tests passed locally. |

Simulator evidence is in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-115-Evidence.TELm8c/Visual/Final`.
The review set includes Share with and without its keyboard, Activity
Center before push and after pop, the expired invitation with Reduce Motion,
the invitation on iPhone SE at Accessibility Large, profile photo actions,
and the unsynced-edit confirmation.
Native behavior was exercised on simulators with local test accounts.
Physical-device TestFlight installation was unavailable during verification.

### Signed archive and TestFlight

- App source commit `96e098ecd3f7c2f7f9c03820f134d14fd84e53de` on
  `codex/polish-115`.
- Signed Release archive
  `/Users/seanforquer/Documents/Codex/Kebab-TestFlight-115-Evidence.TELm8c/Kebab-1.0-115.xcarchive`.
  The exported and archived signatures passed verification for
  `com.sean.kebab` version `1.0 (115)`, Apple team `CPAS7LJ7Q5`, hosted
  multiplayer, and the signed `applinks:guser4579.github.io` entitlement.
  IPA SHA-256 `a3e9eb309a4f8fec0a5df7374162c6c4095c1f551c05c21008a2b618e2846f3d`.
- App Store Connect accepted the upload at 17:02 UTC on December 29, 2026.
  Build 115 is processed and **Testing** in both `kebab-beta` and
  `kebab-beta-ext`. The external build passed TestFlight Beta App Review.
  This release was for TestFlight only.
  [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
  [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).
  The evidence directory contains `Build-115-Internal.jpg` and
  `Build-115-External.jpg`.

## Client 114

Build 114 supersedes the original invitation contract. Share by email and Copy Link
use the same reusable seven-day invitation for an entry on the sending device.
Email delivers the link and does not determine who can accept it. The sender
sees “Invitation sent” or “Link copied.” Sharing no longer includes link
management. Expiry blocks new claims and preserves existing membership.

A link opens one invitation preview with the inviter’s name and avatar, a
four-line teaser and a safe attachment indicator. The server bounds the
teaser to 280 characters plus an ellipsis and removes URLs. The preview
excludes replies, entry identifiers, original attachments and storage paths.
Accept reauthorizes and opens the exact canonical thread. Not Now saves the
offer for reopening. A new invitation replaces the visible sharing overlay
without stacking it. Auth uses the original screens and resumes a saved
intent behind them. For installation during beta, reopen the original
link after installing from the landing page.

The shared floating-sheet surface uses a 32-point radius at each corner,
with one inset border on the same contour when the keyboard moves the
sheet. Feed and Activity Center share a body-size byline, with a stronger
author name and a secondary timestamp directly beside it. The feed omits
the separate shared-by row. Activity Center omits the trailing chevron
and keeps its route beneath a detail opened from an activity row.

### Hosted release

- Project `bjhyaqjimicxtgulvnrl` on Supabase Free received
  `20261231180000_multiplayer_invitation_114.sql`, ledger version
  `20261229152755` / `kebab_multiplayer_invitation_114_5be3a7306431`.
  SQL SHA-256 `da953e07e7e1dc10f627fcc4c852cb183a1a9835710623fa0d938a4d8cc64324`.
  Bundle SHA-256 `5be3a7306431031103e8cf9a0b6c8ddab08b3324705f3821dc50aa7fbd26d220`.
- Three RLS-enabled private tables hold hashed capabilities, per-account
  acceptances, and email delivery receipts with hashed addresses. Acceptance
  uses canonical membership and existing permissions. The compatible
  Build 113 endpoints can accept new links, while legacy links and
  private-reference requests retain their original authorization.
- `multiplayer-share-email` v3 is active at bundle SHA-256
  `05cca3229993513eb8d90432b2e081a0377b5c495d602def0165b952f7bda9de`.
  `multiplayer-invitation-preview` v1 is active at bundle SHA-256
  `d6cb21d8bf8a8b84af64e7a427b713dad70d3eda024e8bbe63518adfab81b6dc`.
  The public Edge preview authorizes by the link, proxies the current profile
  photo, excludes storage identifiers, and uses no-store responses. Anonymous
  clients cannot call the preview SQL or acceptance RPC directly.
- GitHub Pages deployed `4e26965d3f214bdb9711242d61979c4e87d90c34`.
  The existing hostname and Apple association remain in use.
  [Hosted landing](https://guser4579.github.io/kebab/) ·
  [Apple association](https://guser4579.github.io/.well-known/apple-app-site-association)
- Before and after validation there were 11 active accounts, 98 collections,
  and 69 storage objects. The entry count includes the synthetic fixtures’
  tombstones. Hosted fixture cleanup was verified.

### Verification

| Check | Result |
| --- | --- |
| Complete Debug and Release | 299 Debug and 298 Release tests passed across 23 suites each. |
| Web and Edge contracts | Seven tests passed, covering the landing, email routes, and bounded read-only preview. |
| Local database | Repeatable migration, concurrent acceptance by different people, duplicate taps, same copied/emailed token, seven-day expiry, existing-member access after expiry, and Build 113 compatibility passed. |
| Hosted invitation | Four synthetic accounts exercised a live reusable link, Resend delivery to an unregistered synthetic address, invitation teaser, scoped avatar, signed media after acceptance, and outsider denial. All four were cleaned up. |
| Hosted multiplayer regression | Three synthetic accounts passed attachment-only replies, signed originals and thumbnails, Realtime isolation, activity, revisions, and tombstones. All three were cleaned up. |
| Native app against hosted Supabase | The simulator opened a real HTTPS invitation for a hosted test account, displayed its teaser, and accepted into the exact entry. The hosted project recorded one acceptance event. Both fixtures were retired. |
| Native | Light and dark iPhone 17 runs checked the sender’s two actions, uniform sheet corners with and without the keyboard, Not Now, overlapping invitations, dismissal before canonical arrival, and Activity Center Back. iPhone SE at Accessibility Large verified unchanged auth, signup after relaunch, preview reading order, and 44-point action targets. Offline acceptance recovery, the Reduce Motion expired state, canonical HTTPS handoff, and the existing reminder editor regression passed. |

A Safari preflight snapshot included a previously open Build 113 link.
A digest-only check established it had already been consumed. Its
single-redemption contract prevents a new grant, and the release evidence
omits the link.

### Signed archive and TestFlight

- App source commit `5e45f0596b12f67cbd028c7bc744f9bc97d20219` on
  `codex/invitation-114`. Subsequent changes are native and hosted test
  coverage and release documentation.
- Signed Release archive
  `/Users/seanforquer/Documents/Codex/Kebab-TestFlight-114-Evidence.qShe2t/Kebab-1.0-114.xcarchive`.
  Validated `com.sean.kebab` version `1.0 (114)`, Apple team `CPAS7LJ7Q5`,
  hosted multiplayer and the signed `applinks:guser4579.github.io` entitlement.
  IPA SHA-256 `987dc7fcf12e83cfd49d8a7fdc7ea4595252ecc3cf206f50cf85c4223ce05feb`.
- App Store Connect accepted the upload at 15:34 UTC on December 29, 2026.
  App Store Connect marked the upload complete and shows **Testing** in
  both `kebab-beta` and `kebab-beta-ext`. The external assignment used
  TestFlight Beta App Review. No App Store release submission was made.
  [Build 114 in App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/9d1b680d-2803-4bdc-a82c-c63de43b606e)
- Evidence lives alongside the archive. `Visual/` contains native captures
  and `Invitation-Landing.jpg` shows the hosted preview.
  `Build-114-Internal.jpg` and `Build-114-External.jpg` show each group’s build
  list. A physical
  TestFlight installation and spoken VoiceOver pass remain unverified.

## Client 113

The sender can email or copy a seven-day invitation from the entry’s Share
sheet. A signed-in recipient sees a redacted preview with the inviter’s name
and photo or initials. Accept opens the exact canonical thread and refreshes
All and Activity Center. Not Now retains the pending offer. Recipient access
uses the existing collaboration and ownership rules. An invitation can be
revoked from Share, and a separately granted membership survives revocation.
Build 112 retains its original sharing contract.
[Discovery and decision ledger](INVITATION-DISCOVERY.md)

### Hosted release

- Project `bjhyaqjimicxtgulvnrl` on Supabase Free received repository migration
  `20261231170000_multiplayer_invitation_113.sql`, recorded in the hosted
  ledger as `20261229142305` / `kebab_multiplayer_invitation_113_e1b4a9488904`.
  SQL SHA-256 `f342bfd3148a7c0f63d222e9667915b481e690ea88b0ae99834a67f8376c11b7`.
  Applied bundle SHA-256 `e1b4a9488904b4131536f5c9589c70f38064d9a1f799432ccc3e9c4d27cb3283`.
  Two local migration replays and the hosted ledger verification passed.
- `multiplayer-share-email` v2 is active. It supports the versioned invitation
  and scoped profile-photo routes alongside the existing email flow.
  Bundle SHA-256 `35daf98ecac48b593c6f8cedad8eb310e36f3d83620567c9c5c261632961474a`.
- Post-test inventory found 11 active accounts, 98 collections and 68 storage
  objects, matching the pre-release counts for those resources. The entries
  count includes synthetic test tombstones. Invitation RLS is enabled.
  Anonymous and authenticated roles cannot select the private table, and
  the anonymous role has execute privileges on zero Build 113 invitation RPCs.
- The generic landing and association file return HTTP 200 at the existing
  hostname. Apple returned matching association JSON for the signed app on
  a fresh CDN request. Pages source commits are
  `48e0ddfd8d4231932ccd5e1b643bc9a86a1c7849` (landing) and
  `e6439751ed23029d8221ad495e6b191dd9e5dca2` (owner-root association).
  [Landing page](https://guser4579.github.io/kebab/) ·
  [Association file](https://guser4579.github.io/.well-known/apple-app-site-association)

### Verification

| Check | Result |
| --- | --- |
| Complete Debug | 299 tests passed across 23 suites. |
| Complete Release | 298 tests passed across 23 suites. |
| Web and email contracts | Landing test and all three Edge handler tests passed. |
| Hosted invitation contract | Four synthetic accounts exercised verified signup recovery, actual email provider delivery to a synthetic sink, redacted previews, scoped avatar bytes, existing and new recipients, simultaneous accepts, canonical thread, replies and activity, Resurface, permissions and revocation. Cleanup verified for all four. |
| Hosted multiplayer regression | Three accounts passed signed-original and thumbnail handling, attachment-only replies, Realtime isolation, activity, ordering, idempotency, author edits and tombstones. Cleanup verified for all three. |
| Native sender and recipient | iPhone 17 light and dark passed send/copy/revoke, Not Now, canonical entry arrival, open-thread revocation, expiry and queued acceptance through process termination and reconnect. |
| Native signup and accessibility | iPhone SE at Accessibility Large passed signed-out save, process restart, email OTP and arrival at the intended invitation and entry. XCTest verified action labels, accessibility traversal order and hittable controls. The expiration sheet rendered and dismissed with system Reduce Motion enabled. |
| Installed universal link | Safari followed the canonical HTTPS URL from a distinct origin into the installed app. The app showed the redacted preview and Accept opened the exact synthetic entry. The plain endpoint also had a cached 404 on the Mac’s CDN route while a fresh Apple CDN request returned the correct JSON. |
| Web fallback | The landing showed generic context, the existing beta install link, Open in Kebab and Copy invitation link in a browser without Kebab installed. |

The device test used iOS Simulator. A physical TestFlight installation and a
spoken VoiceOver pass remain unverified. One simulator run that switched
invitations while a prior status sheet was still open saved the acceptance on
the server and stayed on the retry sheet. The isolated rerun opened the exact
entry. Retest that overlapping-sheet sequence in the next client pass.

### Signed archive and TestFlight

- App source commit `329cdeb69ba884a2225b94e3e2a6a9ff790405da` on
  `codex/invitation-113`. The following release commit updates the repository
  documentation and external UI test harness only.
- Signed Release archive at
  `/Users/seanforquer/Documents/Codex/Kebab-TestFlight-113-Evidence.ThyVsR/Kebab-1.0-113.xcarchive`.
  The exported `com.sean.kebab` build is version `1.0 (113)`, team
  `CPAS7LJ7Q5`, with hosted multiplayer enabled and the signed
  `applinks:guser4579.github.io` entitlement. IPA SHA-256
  `432132dd15d35f8fdff0fc3f06fd33457f675165237ebbc5c5235e3e8ce6850d`.
- App Store Connect accepted the upload at 14:36 UTC on December 29, 2026
  and marked it **Complete**. Build `1.0 (113)` shows **Testing** in
  both `kebab-beta` and `kebab-beta-ext`. The external assignment used
  TestFlight Beta App Review. No App Store release submission was made.
  [Build 113 in App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/5853e1a6-bafb-4f7b-b66e-08d0b0afc6de)
- Verification evidence is in
  `/Users/seanforquer/Documents/Codex/Kebab-TestFlight-113-Evidence.ThyVsR`.
  `Visual/` includes the author share sheet and confirmation, the recipient
  preview in light and dark, the canonical entry after acceptance, the
  expiry and revocation states, and saved offline acceptance.
  `Invitation-Landing.jpg` shows the live landing. `Build-113-Internal.jpg`
  and `Build-113-External.jpg` show both build lists.

## Client 108

The entry and reply composers use the same bottom-anchored capture
layout, four-option menu, and full-screen formatting capsule. The
existing hosted attachment and checklist contracts passed the
three-account regression. TestFlight marks `1.0 (108)` as **Testing** in
both beta groups. [Composer release evidence](COMPOSER-STATUS.md).

## Client 107

The shared full-screen composer adds attachment-capable replies and
author-owned edits. Hosted migration `20261229013508` uses the private
`entry-files` bucket and preserves the existing multiplayer transfer
contract. The three-account hosted verification passed. TestFlight shows
`1.0 (107)` as Testing in `kebab-beta` and `kebab-beta-ext`.
[Composer implementation and release evidence](COMPOSER-STATUS.md).

## Client 105

Branch `codex/multiplayer-105` starts at
`375554de22c511f3ede2471ee40908e196fa40f9`.

- Entry and comment detail share the thread surface, including arrivals
  from Search and Activity. The focus card and temporary row tint are
  removed. The title, landing scroll, reply composer, and separate Replies
  section still identify the selected post.
- The muted avatar rail uses a 1.5-point stroke and leaves a 3-point gap
  at each avatar edge, measured to the rounded cap. It still uses the
  measured avatar centers and stops at the focused comment. Avatar size,
  lane alignment, reading width, and reply spacing are unchanged.
- Geometry tests cover the painted stroke, its clearance at both ends,
  and a rail that skips a segment when there is too little room.

The written brief and Kebab's own entry reference supplied visual direction.
The Threads images were unavailable to this workspace. This release has
no backend changes.

### Client 105 verification

All 287 Debug and 286 Release tests passed across 21 suites in each
configuration. Simulator checks covered root and direct replies, focus
through five levels, Back and scroll restoration, photo and initials
avatars, checklist updates, and a reply that survived offline relaunch
and appeared once after reconnect. The iPhone SE at Accessibility Large
covered the scheduled reminder date, long text, and media with the focus
and Replies heading visible together. A cold-cache avatar run verified
initials on a failed photo load and the same focus position when the
photos loaded.

Light and dark captures show the same background beside and behind the
focused row, with the composer and media surfaces preserved. Pixel
samples confirmed the avatar-edge gap on both screen scales. The rail
kept its lane through variable-height history and ended above the
reply separator.

### Client 105 release artifact

Xcode archived and signed Release source
`bc49f22263e510dc574a240961c923adf67520cc`. The distribution export is
`com.sean.kebab`, version `1.0 (105)`, signed by Apple Distribution team
`CPAS7LJ7Q5`, with hosted multiplayer and beta reports enabled. The
signed IPA SHA-256 is
`d34655001312e2e78ccfec9a783b800a8b156e7efab15c36fc5fbf8d5e6d404f`.
Apple accepted the upload at 23:37:23 UTC on December 28, 2026.
App Store Connect marks the upload **Complete** and shows
[build 1.0 (105)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/012de571-d320-4637-95c1-86ed2f4a4e6a)
as **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. The external group received it through
TestFlight Beta App Review with the What to Test notes saved.

The archive, test results, visual captures, and App Store Connect screenshots are in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-105-Evidence.4aYZth`.
The native verification used simulators. Physical installation through
TestFlight remains unverified.

## Client 104

Branch `codex/multiplayer-104` starts at
`a7d14267bf325b9725e2cc43156aa5ea3193dfd4`.

- Opening an entry shows the root and a separate list of its direct
  replies. Opening a comment shows the root, that comment's ancestor path,
  and the focused comment. A divider and Replies heading introduce only
  the focused comment's direct children. Deeper replies open another
  focus with the standard back navigation.
- The history draws muted vertical segments from the measured bottom of
  one avatar to the measured top of the next. The rail ends at the
  focused avatar and stays within the history section. All authors use
  the same avatar size, padding, and alignment, including pending replies.
  The focus surface sits behind the text and controls, with the avatar lane
  on the conversation background.
- A new focus starts from the previous screen's authorized snapshot where
  available. Short history stays visible on arrival. Tall history gets
  an initial reveal of the focus, and subsequent updates retain the
  reader's scroll position. A missing ancestor leaves a break in the rail.
- The Realtime subscription stays active across navigation pushes.
  Signals still lead to authorized reads. A returned reply
  merges into the matching thread by ID and revision. That patch is
  visible immediately, with a fresh snapshot to reconcile the thread.
  The outbox keeps the original parent and still deduplicates on confirmation.

The written Threads anatomy brief and Kebab's checked-in design guides
supplied the visual direction. The attachment contained the brief only.
This pass required no hosted schema, function, or configuration changes.

### Client 104 verification

The full suites passed with 286 Debug and 285 Release tests across 21
suites each. Five native simulator scenarios covered root and sibling
replies, navigating to a fifth-level reply, and going back to the previous
focus at the same scroll position. The focused comment and Replies section
landed together on iPhone SE at Accessibility Large. Light and dark
captures include long content, media, reminder metadata, initials and
photos. A delayed checklist confirmation kept the focus in place.
A reply saved offline restored under its selected parent after reconnect
and appeared once.

A hosted native run verified a second account's reply in the focused
Replies section before the polling interval. The intended recipient
received the Postgres Changes signal and the outsider received none.
All three synthetic hosted accounts were retired after the run. The
existing local invitation, checklist, resurface, and avatar contracts
also passed.

### Client 104 release artifact

Xcode archived and signed Release source
`fb24cbfb1f1efd2e72cfca140b86b2a8d57b039a`. The distribution export is
`com.sean.kebab`, version `1.0 (104)`, signed by Apple Distribution team
`CPAS7LJ7Q5`, with hosted multiplayer and beta reports enabled. The
signed IPA SHA-256 is
`a7613fceff90bada8eef6b565f64f6b25f77364bb282a2021ce8424d30bf5273`.
Apple accepted the upload at 23:18:48 UTC on December 28, 2026.
App Store Connect marks the upload **Complete** and shows
[build 1.0 (104)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/31e007b5-da3c-4f7f-b767-39f1e8c88d35)
as **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. The external group received it through
TestFlight Beta App Review with the What to Test notes saved.

The archive, test results, simulator captures, and App Store Connect
screenshots are in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-104-Evidence.JWwZxY`.
The native verification used simulators. Installation through TestFlight
on a physical device remains unverified. Apple Associated Domains,
post-install invitation handoff, and scheduled orphan cleanup remain
follow-ups.

## Client 103

Branch `codex/multiplayer-103` starts at
`0a1f28374ae8a12270ee82a2bbb5effcda24e810`.

- Comment actions use the same inline glyph and number layout as Resurface,
  with neutral text and a spoken comment count. Zero still displays the
  bubble alone. Feed and reply links open their thread, and the focal
  comment action focuses the existing composer.
- The scheduled reminder is a blue text action aligned beneath the author
  and relative age. The editor dismisses through the existing sheet
  gestures. The opening choices let users edit the saved timing and note,
  choose a new preset, or remove the reminder.
- The scroll content measures the actual author avatar for each visible
  entry and reply. One connector layer draws between their edges, using
  the same rail for siblings and rounding the turns between depths.
  Indentation stops after three nested steps to preserve reading width.
  The outbox uses the same reply row and avatar anchor before and after
  confirmation, including after relaunch.

The reference screenshots and the named Product Vault were unavailable
in this workspace. The written brief and Kebab's checked-in design
guides supplied the layout direction. This pass required no backend
migrations or hosted changes.

### Client 103 verification

The full suites passed with 283 Debug tests and 282 Release tests across
21 suites each. The local Supabase checks also passed for concurrent and
idempotent checklist writes, viewer-specific resurface counts, signed
profile photos, and recipient-only invitation delivery.

Four native simulator scenarios covered inline counts, both reminder
sheet gestures, fast scrolling and feed pagination, mixed avatar states,
five reply levels, and a shared reply queued offline and delivered once
after relaunch. During a delayed checklist acknowledgment the inline
comment count and the next avatar's position stayed fixed, and the
client recorded no entry read. Visual captures include light and dark
appearances and media and reminders on iPhone SE at Accessibility Large.

### Client 103 release artifact

Xcode archived and signed Release source
`73cd8efb1ab5c6f2ba71f032b4b419a875f33d2b`. The distribution export is
`com.sean.kebab`, version `1.0 (103)`, signed by Apple Distribution team
`CPAS7LJ7Q5`, with hosted multiplayer and beta reports enabled. The
signed IPA SHA-256 is
`72241808da5d882c69bf6c0af8144c339893adf5aed6c6798c453d7da75edfa3`.
Apple accepted the upload at 22:37:20 UTC on December 28, 2026.
App Store Connect marks the upload **Complete** and shows
[build 1.0 (103)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/21d03004-1c76-411b-996f-1b6663c62617)
as **Testing** in both `kebab-beta` and `kebab-beta-ext`. The internal
group received it automatically. External distribution went through
TestFlight Beta App Review with the What to Test notes saved.

The release evidence is in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-103-Evidence.UA1mI9`.
The native verification used simulators. Physical TestFlight installation
remains unverified. Apple Associated Domains, automatic post-install
invitation handoff, and scheduled orphan cleanup remain follow-ups.

## Client 102

Branch `codex/multiplayer-102` starts at
`2824f4d70c6487cf84ef3517f875424cf09ac684`.

- Checklist taps update the visible item immediately. The durable queue
  retains the mutation UUID across retries and relaunches. An atomic
  acknowledgment returns the entry revision, checklist shape, and item
  versions. Cloud acknowledgments and checklist-only Realtime signals patch
  matching rows without fetching the entry or replacing the feed. Comment
  counts, identity, attachments, order, and other metadata stay on the row.
  Structural edits continue through the existing content refresh path.
- The action row shows an orange Resurface icon and count after the viewer
  resurfaces the entry. The count appears before the request returns. A
  viewer-scoped durable queue reuses the mutation UUID on retry. The server
  preserves existing feed ordering and grants and returns only that viewer’s
  count in the new projection.
- Feed, thread, and Activity Center use versioned profile identity and the
  signed image loader. Established profile photo URLs resolve to canonical
  storage keys. A delayed empty response preserves the known image. A newer
  removal clears it. Initials cover an absent photo or a definitive failure;
  temporary failures retry without discarding a cached image.
- The feed’s author and relative age sit on one line, with reminders beneath.
  The rail uses a 40-point avatar at the default text size and grows to 52
  points. One thread spine resolves each node from the center of its actual
  author avatar, including nested contextual rows.

The repository’s `PRODUCT-PHILOSOPHY.md`, `FOUNDATION.md`, and
`VISUAL-WORLD.md` supplied the design guidance. The named Product Vault
and referenced X screenshot were unavailable to this workspace.

### Client 102 hosted verification

Hosted migration ledger `20261228214224` applied
`20261231150000_multiplayer_client_102.sql` under
`kebab_multiplayer_client_102_fb309601183b`. Bundle SHA-256
`fb309601183b505ba2bd8a2532f35bf7bcae8b5a974c1f66ef89098013d0ba17`.
Migration file SHA-256
`0882acfd9c93a63e2a10ad62bd3306cf6518820d42ccbc6fad2b76dd5eed15fd`.
The additive migration replayed twice locally. The immediate hosted
inventory matched the prior 11 accounts, 1,718 entries, 98 collections,
and 68 storage objects, with the same legacy feed signature and anonymous
grant count. All three existing uploaded profiles used legacy full URLs
and mapped to their existing objects. The migration retained those
stored references.

Five isolated hosted accounts passed the cumulative client 99–102
contract, including concurrent checklist changes, stale-write rejection,
scoped Realtime delivery, viewer-only resurface counts, legacy signed
avatars, an unauthorized signing attempt, avatar removal, private media,
and recipient-bound invitation delivery. Cleanup removed all five
disposable accounts and their test media. The active-account and storage
inventories still match the initial state. The database retains fixture
tombstones and retired sharing records by design.

### Client 102 iOS verification

The full suites passed with 283 Debug and 282 Release tests across 20
suites each. Release excludes the Debug-only synthetic sign-in test.
On iPhone 17, the checklist changed before a deliberately delayed server
reply. The comment count and row position remained stable, with zero
entry reads during the toggle. Native tests covered a resurface queued
offline and restored on relaunch, rapid scrolling into the next history
page, and a collaborator’s offline checklist retry after relaunch. Light
and dark captures covered the legacy uploaded photo, absent and failed
photos, sharer attribution, a long name, nested thread anchors, Activity
Center, and the scheduled reminder date on its secondary line.
The iPhone SE at Accessibility Large kept the truncated byline and age
on one line, with the reminder below it. Captures of a private media
entry and its reply show the spine dots centered on both avatars.

### Client 102 release artifact

Xcode archived Release source `ae3cdaf745af381cf8e66c8d0fb3bd9fd4191b16`
and signed the standard TestFlight export with Apple Distribution team
`CPAS7LJ7Q5`. The signed IPA SHA-256 is
`3ecfbee83d987f4849a87a1951d5ff0a14075bc363652a1e202e78dc34a5316a`.
The exported bundle is `com.sean.kebab`, version `1.0 (102)`, with
hosted multiplayer enabled, beta reports enabled, and Release
entitlements. Native scenarios used the simulator build of the same
application source. The TestFlight IPA has yet to be installed on a
physical device in this pass.
Apple accepted the upload at 22:01:35 UTC on December 28, 2026.
App Store Connect shows
[build 1.0 (102)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/60a5aedb-586a-4840-8a73-3a7dbfc2b3c0)
as **Testing** in the internal `kebab-beta` group and the external
`kebab-beta-ext` group. Internal assignment was automatic. External
assignment used TestFlight Beta App Review with the What to Test notes
saved and automatic tester notification enabled.

The local release evidence is in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-102-Evidence.RIEbJ2`.
Apple Associated Domains, post-install invitation handoff, and scheduled
orphan cleanup remain follow-ups.

## Client 101

Branch `codex/multiplayer-101` starts at
`a15cb1c924117b659dd94b7b4c7ce253c175bf87`.

- The leading profile rail uses a 36-point shared circle at the default
  text size. An uploaded avatar, loading placeholder and initials share
  its footprint. Separate sharer and author rows preserve their roles.
  Posts, details, comments, nested replies and Activity Center use the
  same avatar sizing and Kebab type styles.
- The server returns scoped attribution with the feed page, thread and
  entry detail. The history visibility check refreshes already loaded
  authors without reordering their entries. Profile media uses the shared
  signed-image cache and in-flight coalescing, with initials on failure.
  Only owned private entries are cached across cold launch. The app
  reauthorizes shared content on reconnect.
- The Share, Reminder, entry, collection and profile-photo menus use
  continuous action rows. Sheet boundaries and destructive roles remain
  in place. Sharing by email plays the same announced, transient
  “Entry shared” confirmation for both delivery paths.
- Existing accounts receive immediate access. The new Edge Function
  sends a recipient-bound invitation for an unregistered address using
  Resend and records the provider acceptance. A replay keeps the same
  provider idempotency key. Delivery failures show a retryable share error.
  The email and landing show generic entry context. Supabase verifies the
  matching recipient before exposing the entry.

### Client 101 hosted delivery and verification

Hosted migration ledger `20261228204157` applied
`20261231140000_multiplayer_client_101_identity.sql` and
`20261231141500_multiplayer_client_101_email.sql` under
`kebab_multiplayer_client_101_e2c6a911e37d`. The additive bundle SHA-256 is
`e2c6a911e37d7d44f1d96e29216adbc4a6b8faa8ad0d0d8ad5ea1810b7866ed0`.
Both migrations replayed locally. The immediate live inventory matched
11 active accounts, 1,689 entries, 98 collections and 68 Storage objects.
The build 100 feed signature and anonymous grant count stayed the same.

Edge Function `multiplayer-share-email` v1 is active with SHA-256
`6bc67d81c442ec6a08239396f6bbfd4386b39c25a9c8a60c2fd70a0e273cf6d5`.
It uses a dedicated sending-only key restricted to Kebab’s verified
`auth.kebabapp.xyz` domain. The checked-in
[invite landing](https://guser4579.github.io/kebab/) is deployed from
`multiplayer-invite-pages` at commit `3e87d72`. Its fragment carries the
opaque token outside the static host’s request URL. The existing external
TestFlight public invitation is the beta install destination.

Five disposable hosted accounts exercised identity projection and refresh,
signed photo access, direct sharing, provider-accepted email, replay and
recipient-only claim. The prior checklist, Realtime, stale-write, private
reference, signed-media, retirement and mixed-attachment tests passed.
All five accounts and their test storage were cleaned up. Local Mailpit
also delivered exactly one invite across retries, and the Node tests
verified the landing and sender-neutral response.

### Client 101 iOS verification

279 Debug and 278 Release tests passed across 19 suites per configuration.
Six focused iPhone 17 simulator scenarios covered the photo rail and
initials fallback, pagination without per-row identity requests, failed
avatar recovery, offline checklist relaunch, replies, email sharing
and transient confirmation, Copy Link and revoke, the action menus,
composer keyboard states, Reduce Motion, and Activity Center at an
accessibility text size. Light and dark captures are in the local
`Kebab-TestFlight-101-Evidence.3B9oQi` directory.

Apple Associated Domains and automatic post-install handoff remain
follow-ups. Recipients reopen the invitation after installing the beta.
Scheduled orphan cleanup remains a separate follow-up.

### Client 101 TestFlight distribution

The Release archive source is `59f74f18cfba7d8cb7595e4d8242d092eea13526`.
Xcode signed the standard TestFlight export with the existing Apple
Distribution identity for team `CPAS7LJ7Q5`. The signed local IPA SHA-256
is `011a1ff0c0513f45c4f6c3b2b339653bf11824c448defbfe925952e101423ddb`.
Apple accepted build `1.0 (101)` at 21:02:01 UTC on December 28, 2026.
App Store Connect shows the upload as Complete and
[build 101](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/bbf5b584-df7d-4318-a14b-b1f18a00c599)
as Testing in both groups.

- `kebab-beta` automatically received build 101. Build 100 still shows
  Testing in this group.
- `kebab-beta-ext` received build 101 through TestFlight Beta App Review
  with What to Test notes saved and automatic tester notification enabled.
  The submission was limited to TestFlight.

The native tests used the simulator build of the archive source. This
release pass did not install the distributed IPA on a physical device.

## Client 100

Branch `codex/multiplayer-100` starts at status commit
`2d5e4edeb1697663e47a136e3e7f137da7360be4`. TestFlight build 99
remains available for internal testing.

- Feed entries, detail views, comments, nested replies and activity items
  share a compact avatar, name and metadata treatment. Shared roots distinguish
  the author from the sharer. The identity API scopes lookups to readable
  content and visible activity, and preserves the deleted-account labels.
  Avatar paths are limited to current profile objects. The legacy image bucket
  serves objects by known public URL. Shared entry files use the existing
  signed media delivery.
- A checklist toggle addresses the stable item ID, expected item revision,
  desired state and mutation ID. The server atomically updates the canonical
  text and emits authorized invalidation signals. Private checklists retain
  author-only editing. An outbox stores pending mutation IDs and desired states
  across relaunch. On a conflict the client reloads the current item and lets
  the collaborator retry. Unique items keep their IDs through reordering.
  Ambiguous duplicates on structural edits receive new IDs so a stale write
  cannot update the wrong item.
- The composer panel springs in and dismisses smoothly. Reduce Motion selects
  a fade. The panel follows the composer's width and 12-point gap. Share and
  Reminder retain the same presentation. Share shows an announced transient
  Copy Link toast and exposes Revoke Link when a live link exists.
- Share, both bell states and the four composer option glyphs share the icon
  grid. Entry actions and header controls use the common 44-point hit target.
  The unread bell art aligns its measured vertical center to the read bell.
  The written identity layout reference was available for this pass.

### Client 100 hosted migration and tests

Management API migration `20261228193049`
(`kebab_multiplayer_client_100_4aea05736e9b`) applied
`20261231130000_multiplayer_client_100.sql` to `bjhyaqjimicxtgulvnrl`.

- File SHA-256 `e1613fdbc9a30e33efeacb88721eb330991b67be8e940cd4d6c7a82ec575d13c`
- Bundle SHA-256 `4aea05736e9b18124522264f2f697f6275be6cd3cfee8834aea4373a4b2876bb`

The additive migration adds private checklist metadata, an authenticated
checklist mutation contract, scoped identity and activity projections, an
avatar-read policy and an owner-only link status query. It replayed twice
against the hosted-schema restore. The live pre/post inventory matched all
11 active account IDs, 1,648 entries, 98 collections and 68 Storage objects.
The existing feed signature remained compatible.

The four-account hosted test verified the checklist contract, recipient and
owner Realtime signals with zero outsider events, stale edit and delete
conflicts, link creation and revocation, private references, signed shared
media and account retirement. A mixed private post kept the exact JPEG and
MP4 bytes after a partial transfer failure and retry. All four synthetic
fixtures were cleaned up. Generate synthetic media with
`swift supabase/tests/multiplayer_client_100_media_fixture.swift <empty-directory>`,
then set `KEBAB_CLIENT100_MEDIA_DIRECTORY` to that directory when running
`node supabase/tests/multiplayer_hosted_test.mjs bjhyaqjimicxtgulvnrl --create-and-clean-up-fixtures --client-100`.

### Client 100 iOS verification

275 Release tests and 276 Debug tests passed across 18 suites per build.
The native Avery and Blake runs covered author, sharer and reply identity,
checklists across two accounts, offline recovery after relaunch, locked
private references, Share/Reminder parity, link toast and revocation, read
and unread bells, both keyboard states and the system Reduce Motion setting.
Evidence is in the local `Kebab-TestFlight-100-Evidence.LymtEZ` directory.

A final private-reference smoke test confirmed that an authorized reader
can view a private list while the checkbox control stays read-only.

### Client 100 TestFlight distribution

The Release archive source is `6228b7ccf291ab7638f1c212af8196d0e5184190`.
Xcode signed the standard TestFlight export with the existing Apple
Distribution identity for team `CPAS7LJ7Q5`. The local signed IPA SHA-256
is `c3690704b1bc130ce305206403866337697c1cdec0f79ad62c539863a92e7fa0`.

Apple accepted `1.0 (100)` at 19:44:58 UTC on December 28, 2026.
App Store Connect shows the upload as Complete and
[build 100](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/4d9da59a-60b8-4c70-aa86-e57b4f8b90d4)
as Testing in both groups.

- `kebab-beta` automatically picked up build 100. Build 99 still shows Testing
  in this internal group.
- `kebab-beta-ext` received build 100 through the TestFlight Beta App Review
  submission with What to Test notes and automatic notification enabled.
  App Store Connect shows Testing in the external group. The submission was
  limited to TestFlight.

The iOS checks ran on an iPhone simulator using the archived source commit.
This pass did not install the distributed IPA on a physical device.

## Client 99

Client branch `codex/multiplayer-99` starts from the build 98 release branch.
Build 98 remains available in the `kebab-beta` internal TestFlight group.
App Store Connect app `6760504777`, Apple signing team `CPAS7LJ7Q5`.

- Recipient Resurface writes an idempotent timestamp and count on a private
  per-viewer row. All projects that viewer's order and count with the existing
  cursor and row shape. A recipient's action leaves the entry, owner, revision
  and other viewers' feeds intact. A pinned shared entry retains its pin.
- Share uses the same partial-sheet host, surface, grabber, rows, dividers,
  buttons and dismissal as Reminder. The supplied share glyph uses the
  comment and resurface assets' 2-unit stroke on the shared 24-unit grid.
- Shared roots identify author and sharer. Comments, nested replies and
  tombstones use server-authorized display names or deleted-account labels.
- Copy Link uses the registered `kebab-multiplayer://entry/` route.
  The author can rotate a revoked token, approve or decline pending requests,
  and separately manage existing members. Locked links expose only access
  state. A private reference still requires its own grant.
- The notification bell uses the supplied standard and unread glyphs.
  The composer options use the supplied Rich text, Files, Photos and Camera
  glyphs. The panel follows the composer frame with a 12-point gap.
- The X reference screenshot was unavailable in the task attachment. The
  composer follows the written layout reference and Kebab's existing styling.

### Client 99 hosted migration

Applied Management API migration `20261228181557`
(`kebab_multiplayer_client_99_f9a330707246`) on project
`bjhyaqjimicxtgulvnrl`. It contains
`20261231120000_multiplayer_client_99.sql`
with file SHA-256
`2ba4fe95d5a51eebf62d419ce5bab6bb033e27780917904b031ea9560af6fd41`.
Bundle SHA-256
`f9a330707246e66aee5b5022975653ec009c3b97264f5f9e002b29a916ed8704`.

The migration adds the viewer-only Resurface table and two private
link/request tables. It adds narrow authenticated RPCs and updates the
existing feed projection without changing its signature. Replayed twice
against the private restored hosted schema and the local HTTP test database.
The immediate live inventory preserved all 11 active account IDs, 1,639
entries, 98 collections, 68 Storage objects, 11 share contexts, 22 members
and the existing anonymous RPC grants.

The four-account hosted test passed with 2 recipient Realtime inserts and
0 outsider inserts. It confirmed legacy private CRUD, the Client 99 sharing,
link, attribution and Resurface contracts, stale edit and delete HTTP 409
responses, exact signed media bytes, retirement, and fixture cleanup for
all four accounts. The active account IDs, 98 collections and 68 Storage
objects matched the pre-test inventory after cleanup. The retirement
contract retains the synthetic authored tombstones and share context history.
Reproduce the hosted contract with
`node supabase/tests/multiplayer_hosted_test.mjs bjhyaqjimicxtgulvnrl --create-and-clean-up-fixtures --client-99`.
Run `node supabase/operations/hosted_multiplayer_release.mjs --client-99-plan`
to inspect the migration digest.

### Client 99 verification

- The iOS suites on an iPhone 17 simulator running iOS 26.5 passed 269
  Release tests and 270 Debug tests across 17 suites in each configuration.
  Six new tests cover copied links, shared attribution, notification icons
  and composer options.
- The native Avery and Blake checks exercised Share and Reminder together,
  the standard and unread bell and their accessibility labels, scope-local
  Resurface, author and sharer labels, comments, retired and deleted
  attribution, and locked private references. The composer options matched
  their label order, width, alignment, 44-point minimum row targets and
  12-point gap with the keyboard hidden and visible. An outside tap
  dismissed the menu without hiding the focused keyboard.
- The copied app URL opened the original entry on the author's simulator.
  Blake opened the same link while viewing a nested reply. The access
  prompt appeared without entry content and accepted the access request.
  Avery approved it in Activity Center and Blake's link reached the entry.
  With the REST transport disconnected, a reply survived termination,
  replayed on relaunch after connectivity returned, and reached the
  database exactly once. The hosted API contract covered nested replies
  and denied private-reference access during the same verification run.
- All seven changed SVGs use the shared 21-point glyph and 24-point box.
  The source geometry is retained, including the share paths with the
  normalized 2-unit stroke. Side-by-side simulator captures are in
  `Kebab-TestFlight-99-Evidence.qVab4T` under the local Codex workspace.

The native test source lives in `kebab/verification`. Start the existing
disposable GoTrue/PostgREST/Mailpit harness with
`KEBAB_LOCAL_GATEWAY_PORT=55540`, apply the migrations locally, then run
`node supabase/tests/multiplayer_client_99_test.mjs --seed-visual` with the
same gateway port. Install the Debug app on fresh Avery and Blake simulators
and run the corresponding methods in the standalone `KebabNativeUITests`
scheme. The offline method additionally uses
`node supabase/tests/multiplayer_visual_proxy.mjs` over loopback.

### Client 99 TestFlight distribution

Archive source commit `85d5510b253e39242f5c278a51b3815d17072605`.
Xcode built the Release archive and signed its export with the existing
Apple Distribution identity for team `CPAS7LJ7Q5`. Package checks verified
`com.sean.kebab`, version `1.0 (99)`, hosted multiplayer, the registered
app URL scheme and the internal-only TestFlight export setting. The local
signed IPA SHA-256 is
`c059cc49e23505c022b4bb95d4b122a6fb6e02bc16462eef47c6a53fb4e79f25`.

Apple accepted the upload at 18:35:31 UTC on December 28, 2026.
Verified at 2026-12-28 18:50:35 UTC. App Store Connect lists build
`1.0 (99)` as **Internal · Testing** in `kebab-beta` with one tester.
Build 98 is also **Internal · Testing** in the same group.
[Build 99](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/ceff2f30-5fd0-4c90-a79e-a6b73eefa387)
[Build 98](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/1e0542b8-e0d1-41bf-8d2c-1f9a3958e94e)

HTTPS universal-link hosting and scheduled orphan cleanup remain follow-ups.

## Hosted deployment

Management API migration `20261228155535`
(`kebab_multiplayer_v1_hosted_134c996b868b`) applied six components in one
transaction. Bundle SHA-256
`134c996b868b3cf69e9d413b48c3b2cec94a9f0e36caa4ba5f266f14aa70af4c`.

| Component | SHA-256 |
| --- | --- |
| `20261228_multiplayer_v1.sql` | `4be87fe5e6964bf569559705a1daf7baad47f55211e46bd98d86bd7da31de49e` |
| `20261229_multiplayer_direct_share.sql` | `fbdf950992c17e770d47721f5509a149ebe65da9f6d9a5b9001b3b1a1e9f49f7` |
| `20261230090000_multiplayer_v1_hosted_compat.sql` | `966edeec2e2ee044362405fdb7cc7cf5ddcee650fde775edb09452aab9662a22` |
| `20261231090000_multiplayer_v1_security_hardening.sql` | `320873411cf1fb33d55c99f4dc5da93dccf06df545a99b74150783c5fa0aa2ab` |
| `20261231101500_multiplayer_v1_account_retirement.sql` | `2ad64b451392170d77d22db93a512b14c26fe9732ba597e939ded33acd678e7b` |
| `20261231103000_multiplayer_v1_read_projections.sql` | `be0031b89b0b03c7604989bfbc27a2805bda127159a07c8bcc3919156ccef4c7` |

Management API migration `20261228161110`
(`kebab_multiplayer_v1_http_conflicts_c9fbac8bf552`) applied
`20261231110000_multiplayer_v1_http_conflicts.sql`. File SHA-256
`1bb1e79f9bd4d45d497f7115f18e172a4ab911ec91092cf028ba692206f573bb`.
Bundle SHA-256
`c9fbac8bf5525537faad03f266ec3e1c4df03892140b18b6f803620d151fd1d5`.
Hosted requests with stale revisions previously timed out with SQLSTATE
`40001`. The two mutation RPCs now return `PT409` without committing the write.

Edge Function `multiplayer-media` version 3 is active with JWT verification
enabled. Bundle SHA-256
`4f1b536416b9ccf4cad623d1f0806bee243b2c43182c027e15c28a508280fd1a`.
The function revalidates the user, checks media authorization in the
database, and uses a 60-second signed download URL on the public API origin.
The private multiplayer bucket denies direct client delivery. Legacy bucket
settings remain as they were. Entries with legacy media URLs or legacy
attachments stay outside shared content until a private transfer is available.
The final catalog audit found 15 multiplayer tables with RLS and 54
`SECURITY DEFINER` functions with fixed empty search paths. The `anon`
role can execute none of the 61 multiplayer functions.

Reproduce release payloads from the worktree root with
`node supabase/operations/hosted_multiplayer_release.mjs --plan`,
`--patch-plan`, and `--edge-plan`. The corresponding apply modes take the
exact project ref and reviewed SHA-256. The operation reads a local Supabase
credential in memory. Production secrets and logical backups are excluded
from Git.

## Backup and reconciliation

- The read-only hosted baseline showed PostgreSQL 17.6, 14 legacy entry
  columns, owner-only entry policies, the existing feed RPC, three storage
  buckets and an empty migration ledger. The first migration adds six
  entry fields. The multiplayer tables have RLS enabled and authenticated
  callers cannot execute internal or service-only helpers.
- A five-minute Supabase CLI read-only login over a TLS-verified session
  pooler produced a 633,706-byte native `pg_dump --format=custom` archive
  at 15:30 UTC. It contains 531 catalog entries. SHA-256
  `94fb86e32f98f7b199669aa5c129a48b0e6e149300fcff0ff06c595e8015cd17`.
  A last-minute repeat hit pooler authentication failure. The verified
  original archive remained usable, and the pre-deploy inventory was refreshed.
- The private UNIX-socket restore recovered 11 users, 1,608 entries,
  98 collections and 68 object metadata records. The restore used the
  application and supported managed schemas while omitting local Vault and
  managed event triggers. It restored database data and Storage metadata.
  Storage object bytes remain in Storage. The original six-file release
  replayed twice with identical legacy fingerprints.
- At 15:51 UTC the pre-deploy inventory showed 11 active accounts, 1,609
  entries, 98 collections and 68 objects. Storage inventory SHA-256
  `e4196b813bda8e2ea426f6c23d4e82f1c6f2e91916b1cd5017a26e45b15d8882`.
  The original 11 account IDs, 1,608 entry IDs, 98 collection IDs and 68
  object IDs were still present after deployment. Collection and Storage
  metadata fingerprints matched the original snapshot. Private evidence
  is stored in `/Users/seanforquer/Documents/Codex/Kebab-Hosted-Multiplayer-Evidence.RxfpLJ`.
  Final production counts returned to 11 active accounts, 98 collections and
  68 Storage objects. The active account IDs match the backup. The hosted
  tests retained 25 disabled synthetic Auth identities and 29 authored
  synthetic tombstones through the account-retirement design.

## Verification

- The complete local iOS suite passed 263 tests in 16 suites. The local
  SQL authorization matrix, hosted compatibility and retirement/security
  fixtures, four-account GoTrue/PostgREST contract, invite web tests, and
  five Edge handler tests passed.
- Native XCUITest on two signed iPhone 17 simulators used the hosted
  project with synthetic accounts. Avery shared using the supplied
  entry-row Share asset beside Resurface. Blake saw the entry in All and
  a generic Activity item, then posted a reply from the thread. Avery
  subsequently saw the reply. The flame remained hidden. The native
  test result and attachments are in `/tmp/kebab-native-ui-evidence`.
  The private evidence folder also holds selected simulator screenshots.
- The final hosted four-account contract passed and verified cleanup of all
  four fixtures. It covered direct sharing, generic activity, threaded
  replies, revision conflicts, private-reference approval, duplicate
  requests, hide, leave, onboarding claims, legacy private-entry CRUD,
  and preservation of a collaborator's reply after account retirement.
  Hosted Realtime delivered two recipient invalidations and zero outsider
  payload. The test waits for Postgres Changes readiness before writing.
  The app refetches authorized data after signals and retains foreground
  polling as a fallback. The hosted media probe returned the exact
  synthetic bytes through a signed URL while direct Storage delivery stayed
  private. The run log is `hosted-contract-final.log` in the private evidence
  folder.
- The on-disk outbox and relaunch recovery were exercised in the local
  two-simulator GoTrue/PostgREST verification. Hosted duplicate sends and
  revision conflicts are covered by the hosted HTTP contract.
- The server tombstones authored shared content, preserves collaborator
  descendants, disables access from issued tokens, and performs supported
  Auth soft deletion. Tombstones retain a minimal identity for immutable
  attribution. The Edge cleanup worker removes authorized orphan objects and
  resumes finalization of interrupted retirements. The hosted audit confirmed
  25 finalized retirements, eight completed cleanup items and zero pending
  cleanup items or in-flight media transfers. Account retirement invokes the
  worker. Periodic scheduling for abandoned uploads is a follow-up.
  Operators can drain a bounded batch with
  `node supabase/operations/hosted_multiplayer_release.mjs --maintenance bjhyaqjimicxtgulvnrl`.
  Version 3 verifies the invoking database role and returned zero queued
  items in the final operator check.

## TestFlight and invite routing

On December 28 the refreshed build and upload lists for Kebab app
`6760504777` ended at build 97. Xcode then uploaded the Apple
Distribution-signed iOS Release build 1.0 (98) to team `CPAS7LJ7Q5`
as TestFlight Internal Only. App Store Connect reports the upload
**Complete** and the build **Ready to Test**, assigned to the existing
`kebab-beta` internal group. [Build 1.0 (98)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/1e0542b8-e0d1-41bf-8d2c-1f9a3958e94e)

The archive source is client-only commit
`fe814de0d73ab79e234344270e32ff2137987a3e` in
`codex/multiplayer-testflight-98`, based on verified backend commit
`c1009747a5db697fbaa659df8c3dcea2a4b7c82b`. The packaged Release app
enables hosted multiplayer and Realtime with normal sign-in. The signed
IPA contains no synthetic QA sign-in bootstrap. The hosted backend
received no configuration, migration, or function changes.

All 263 Release tests passed, including the packaged multiplayer enablement
check. The local iPhone 17 simulator build launched to normal sign-in.
Installing the TestFlight-delivered binary from this session requires
Mac App Store authentication to download TestFlight or an eligible
connected Apple device. The App Store sign-in prompt remains open.
Release evidence is in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-98-Evidence.pGc8FyMi`.
The upload did not enter App Store Review.

Invite links remain a follow-up for new-recipient onboarding. The current
web landing passes its local tests. A compatible authenticated free host with
privacy-preserving routing and a matching iOS Associated Domains entitlement
was unavailable. GitHub Pages project routing and the existing Supabase
function prefix cannot provide that root association for this release.
Direct sharing and activity between authenticated Kebab users work on the
hosted backend independently of the invite page.

## Run and verify from the worktree

Internal testers can select Kebab 1.0 (98) in TestFlight and sign in to two
existing Kebab accounts. For source-level QA, open `kebab/kebab.xcodeproj`
using the `kebab` Debug scheme. For an explicitly
authorized hosted QA session, set `KEBAB_MULTIPLAYER_SUPABASE_URL` to
`https://bjhyaqjimicxtgulvnrl.supabase.co` and set
`KEBAB_MULTIPLAYER_SUPABASE_KEY` to that project's publishable key. Use launch
arguments `-multiplayer_v1 YES`, `-multiplayer_production_qa YES`, and
`-multiplayer_realtime_v1 YES`. Sign in as two distinct Kebab accounts.
From a standalone entry, tap Share next to Resurface and enter the other
user's email. The recipient can open it from All or Activity Center,
reply in the thread, or use the entry menu to hide or leave.

For disposable loopback verification, start PostgreSQL with auth roles,
GoTrue, PostgREST and Mailpit using
`supabase/tests/multiplayer_local_services.mjs`. The default gateway is
`http://127.0.0.1:55440` with Mailpit at port 55443. Use
`KEBAB_LOCAL_GATEWAY_PORT` to start a second fixture set. Initialize legacy
tables using `multiplayer_local_baseline.sql`, `20260815_feed_pagination.sql`
and `20260819_entry_reminders.sql`. The original authorization fixture runs
after 20261228 and before the direct-share change. Apply the full release and
conflict patch using the `--sql` and `--patch-sql` output through
`psql --single-transaction`, then reload PostgREST and run
`node supabase/tests/multiplayer_live_test.mjs --verify-projections`. These
fixtures require the explicit disposable opt-in settings in each SQL file.

## Recovery

To pause new shares, revoke authenticated execution of
`multiplayer_share_with_email(uuid,text,text,uuid)` and
`multiplayer_prepare_email_share(uuid,text,text,uuid)`. To pause claims,
revoke authenticated execution of `multiplayer_claim_onboarding(text,uuid)`.
Pause new media access by
revoking authenticated execution of
`multiplayer_begin_media_upload(uuid,uuid,text,bigint,uuid)` and service-role
execution of `multiplayer_authorize_media_download(uuid,uuid)`. Issued
media URLs expire in at most 60 seconds. Restore the reviewed grants once
the issue is resolved. Preserve canonical rows, memberships and legacy
storage objects while paused. Rehearse any restore in an isolated database
before changing hosted data.
