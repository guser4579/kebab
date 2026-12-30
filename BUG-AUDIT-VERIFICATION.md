# Build 134 audit verification

December 30, 2026. Runtime source for the signed 1.0 (134) archive is
`bc79932d0b9e18a469fadccd14754b57ec1fce5a`. The native manifests reference
the equivalent Debug app source `8c853fac385569ec0c026a7c9b8e5bec011e56ac`.
The differences are verification-only. The hosted deployment remains on the
existing schema. [Findings](BUG-AUDIT.md) · [Open decisions](BUG-AUDIT-DECISIONS.md).

## Automated checks

| Area | Evidence |
| --- | --- |
| Debug and Release | **350 Debug** and **349 Release** tests passed in **33 suites each**. [Debug](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Debug-Verified.xcresult) · [Release](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Release-Verified.xcresult). The first Release run exposed another test racing the initial reminder refresh. Awaiting the startup task made the cold-launch assertion deterministic without changing delivery. [Initial run](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/release-final.log). |
| Counter and deletion regressions | The same tests recorded three failing assertions against the baseline. New coverage separates the visible anchor and arrival interval from chronology, and protects removal and access boundaries. [Baseline tests](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Baseline-Counter.xcresult). |
| Local services | Shared chronology, four-account scope, independent reply receipts, reactions, private reminders and invitation expiry/reuse passed. The 48 scoped local synthetic accounts were retired, with zero active afterward. [Shared activity](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/local-shared_feed_activity_130.log) · [Reactions](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/local-reactions_activity_127.log) · [Reminders](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/local-reminder_activity_128.log) · [Invitations](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/local-invitations-verified.log) · [Cleanup](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/local-fixture-cleanup-verified.log). |
| Hosted services | Authorization and Realtime isolation, reactions, reminders, invitation preview, email, reuse and private signed media passed on tagged fixtures. The current device also lost its open entry and cached inbox on revocation. Each authorized Realtime check observed one delivery and the outsider observed zero. Cleanup was verified for all **20** synthetic accounts across the six successful runs. [Chronology](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/hosted-shared-activity.log) · [Authorization](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/hosted-activity-authorization.log) · [Native revoke](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/hosted-native-revocation.log) · [Reactions](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/hosted-reactions-127.log) · [Reminders](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/hosted-activity-polish-128.log) · [Invitations](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/hosted-invitations-verified.log). |

## Native, rendered and offline evidence

The iPhone 17 and iPhone SE (third generation) cover the requested profiles.
The iPhone 17 Pro Max supplements large-screen workflow coverage. Manifests
capture exact test results, source, device, screenshots and recordings.
**22 distinct native scenarios passed.**

| Area | Verified behavior and evidence |
| --- | --- |
| Counter and reconciliation | A shared reply and nested reply from two collaborators moved the existing root with no new-entry badge. Another device's new root counted once. Deleting that unseen root cleared the count before the user returned to the top. Warm background/foreground refresh and a real jump preserved canonical ordering. [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Counter-Final/evidence.json) · [Recording](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Counter-Final/Interaction.mp4) · [Existing-root screenshot](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Counter-Final/134-moved-shared-root-no-new-entry.png) · [One new row](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Counter-Final/134-one-genuine-new-entry.png). |
| Chronology, resurfacing and exact navigation | Shared activity waited for stable scroll, exact nested replies used independent viewer receipts, and swipe-back restored the selected Activity row. Explicit resurface survived offline relaunch and rapid history loaded the next page. The fixture observed signed avatar hydration and zero per-row identity lookups. [Shared flows](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Shared-Core/evidence.json) · [Swipe](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Shared-Swipe/Interaction.mp4) · [Resurface](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Resurface/Interaction.mp4). |
| Activity and accessibility | Dark Accessibility Large retained exact reply previews and a labeled 44 × 44 Back target. Malformed load recovered on pull, and offline relaunch retained authorized rows. Confirmed revoke cleared the open destination and inbox. [Dark Activity](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Dark-Activity/Interaction.mp4) · [Recovery](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Activity-Recovery/Interaction.mp4) · [Legacy recovery rerun](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Activity-Legacy-Final/evidence.json) · [Hosted device revoke](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Hosted-Revocation/Interaction.mp4). |
| Invitations | The native recipient dismissed, reopened and replaced a preview, then accepted and returned through Activity. Offline acceptance persisted through relaunch and opened the shared entry after reconnecting. Hosted checks separately verified delivery, reuse, expiry and supported media. [Invitation scenarios](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Invitations-Verified/evidence.json) · [Recording](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Invitations-Verified/Interaction.mp4). |
| Sheets, composer, Search and Markdown | Light contextual sheet cancellation, outside tap and keyboard, rich-text paste, the Reduce Motion composer, old Search content and offline relaunch passed. Explore reopened its field after both regular and shared destinations. Send to AI preserved the connectivity retry and authorized Share/Copy. [Native group](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Sheets-Search-Composer/evidence.json) · [Explore](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Explore-Final/Interaction.mp4) · [Markdown and offline reply](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Shared-Core/Interaction.mp4). |
| Dark collections, reactions and reminder | Verified long breadcrumbs and subcollection selector under Reduce Motion. The SE exercised reaction-picker search, selected chips, contributors and due reminders at Accessibility Large. [Collections](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Collections/Interaction.mp4) · [Reactions and reminders](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Reactions-Reminders/Interaction.mp4). |
| Media draft | On iPhone 17, pasted media in compact and full-screen editors survived offline relaunch. The upload failure recovered with a retry and one posted entry. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Media/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Media/evidence.json). |
| Feed and floating controls | The long-entry scenario preserves the 12-point gap, full-height feed viewport, visible text behind both controls and restoration of the expanded entry after scrolling back. [Dark Accessibility Large recording](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Show-Less-Verified/Interaction.mp4) · [Pill visible](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Show-Less-Verified/122-scrolling-with-pill-dark.png) · [After scrolling away](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Show-Less-Verified/122-scrolling-without-pill-dark.png) · [Light-mode scenario](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Explore-Verified/evidence.json). The legacy Explore assertion in that shared result bundle was replaced and passed separately. |

The first counter simulator run exposed the offset issue. An older Activity
probe originally intercepted a retired endpoint and later encountered the
synthetic OTP gate. Both failure/recovery probes passed on isolated fixtures.
Invitation retry fixtures were aligned with the current shared header,
and an isolated rerun passed both cases. A viewport probe needed to scroll
farther through Accessibility Large wrapping before sampling the dismissal
boundary. Its rerun confirmed the viewport and control behavior.
Pause and scroll evidence distinguishes
the SwiftUI labels and effective hit geometry from physical and spoken
assistive-technology checks. Sean's Build 133 physical-device verification is
complete. Voice input review was limited to permissions and capture routing.
This pass did not establish end-to-end microphone capture or device-wide
memory and frame-time budgets.

## Signed release

The archive and exported IPA validated as `com.sean.kebab` **1.0 (134)** under
Apple Distribution team `CPAS7LJ7Q5`. The archive enables hosted multiplayer
with no Debug QA bootstrap or debugging entitlement.
[Archive](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/Kebab-1.0-134.xcarchive) ·
[IPA verification](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/ipa-verification.json) ·
[IPA checksum](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/ipa-sha256.txt).

Apple confirmed the upload at **4:58:12 p.m. ET** on December 30, 2026.
App Store Connect showed **Testing** for 1.0 (134) in both groups at
approximately **5:02 p.m. ET**. The internal group picked up the build
automatically. The external group passed TestFlight Beta App Review with
automatic tester notification enabled. [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Delivery/upload.log) ·
[kebab-beta Builds](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) · [kebab-beta-ext Builds](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds).
