# Kebab autonomy pilot and verification

Branch `codex/autonomy-foundation` started at
`a38085bfa740a1aa9548d4a28953c54faef39cc2`. Discovery was recorded at
`73b386a`. The native runner and XCTest pilot are at
`fc050279d52e72d8912a7755ef2854563e60fd36`. The application and hosted
backend code match the Build 133 baseline.

## Pilot outcome

The [engineering guide](KEBAB-ENGINEERING-GUIDE.md) led the pilot to the existing
`BackChevronButton` and `DetailHeaderBar`. The approved contract is a 24 × 44
point leading-column Back button with an explicit label. The pilot reused
the light shared-detail swipe case and dark Accessibility Large Activity
case. Each native run found one enabled, hittable Back button at the
expected leading placement. The light case opened Casey's exact reply and
restored the prior Activity row position on swipe-back. The dark case
tapped Back to return to All and left both exact receipts unread.

[Light exact reply and Back](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Light-Back/attachments/99575727-2871-4A99-B17D-302925017A3F.png) ·
[Restored Activity position](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Light-Back/attachments/301A6BA6-CC19-43FD-80B3-EC42B17B538A.png) ·
[Dark Accessibility Large Back](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Dark-Back/attachments/2B8FAA75-FE8A-4B1B-95E6-73625ED24607.png).

Rendered headers, exact reply previews, the restored group, keyboard-visible
Share, and the full-screen composer were inspected. The chevron remains
legible and clear of the title on both devices. XCTest verifies labels,
hittability and navigation. This run did not separately exercise spoken
VoiceOver. Sean reported Build 133's physical-device verification complete.

The runner recorded the installed bundle version from the given app,
the declared build source, verification commit, simulator and exact selected
test outcomes, plus official result bundles, screenshots and video. It
accepted valid native evidence and rejected failed, skipped, absent or
repeated cases and missing or ambiguous screenshots. Codex still had to
identify the correct fixture state, inspect frames, and judge compatibility
against the approved app. The dark Back manifest's dirty flag reflects
guide drafts outside the app and test source. The
[runbook](kebab/verification/README.md) records the fixture dependencies.
[Evidence validation check](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/evidence-validation-check.log).

## Verification

| Coverage | Result |
| --- | --- |
| App Debug | **343 passed in 32 suites** on the full rerun. The first run failed the existing orphaned reminder delivery test with two assertions. It passed on the rerun without app changes. [Final result](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Debug-Verified.xcresult) · [Initial log](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/debug.log) |
| App Release | **342 passed in 32 suites**. [Result](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Release.xcresult) |
| Light-mode exact reply and swipe-back | **1 passed** on iPhone 17 Pro Max. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Light-Back/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Light-Back/evidence.json) |
| Light-mode chronology, Activity receipts, offline relaunch and Send to AI | **3 passed**. They exercised shared-root movement during scrolling, receipt synchronization, durable offline reply promotion and deduplication, offline export retry, native Markdown Share and Copy. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Light-Core/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Light-Core/evidence.json) |
| Dark Activity at Accessibility Large | **1 passed** on iPhone SE 3rd generation. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Dark-Back/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Dark-Back/evidence.json) |
| Sheets, keyboard and composer | **2 passed**, including short-drag return, interactive and outside-tap dismissal, attachment handoff, text preservation, and Reduce Motion. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Sheets-Composer/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Sheets-Composer/evidence.json) |
| Dark collections and subcollections | **1 passed** with Reduce Motion, including long breadcrumb and collection metadata routing. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Dark-Collections-Verified/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Dark-Collections-Verified/evidence.json) |
| Dark reactions and reminders | **1 passed** at Accessibility Large, including picker keyboard, selection, attribution and due reminder. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Reactions/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Reactions/evidence.json) |
| Explicit resurface, checklist and rapid history | **1 passed**, including offline relaunch, reconnect, avatar hydration and history pagination. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Resurface/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/Resurface/evidence.json) |
| Local multi-account backend | **Three contracts passed** for exact shared targets, independent account receipts, revocation, reactions and private reminder occurrences. [Activity](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/local-shared-activity.log) · [Reactions](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/local-reactions.log) · [Reminders](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/local-reminders.log) |
| Hosted authorization and Realtime | **Passed** against the existing deployment. Recipient/outside observations were **1/0** on each of three checks. All **four** tagged synthetic accounts were cleaned up. [Hosted log](/Users/seanforquer/Documents/Codex/Kebab-Autonomy-Evidence/hosted-shared-activity.log) |

Initial native runs found fixture prerequisites that were absent from the
repository instructions. Chronology must populate the two replies before
the light swipe test, and the dark preview case needs explicit reply seeding.
The collection simulator also retained an unrelated synthetic session. The
final runs used the matching fixtures or fresh simulator app state. Initial
logs remain in the evidence directory.

## Source, release and audit readiness

Build **1.0 (133)** retains signed source
`1fa899471d70bdacca6c23e07c23a70dad7ec900`. The existing archive signature
and exported IPA checksum were reverified. This pass changed repository
guidance and verification tooling. No build bump, additional archive, Apple
upload or hosted deployment was needed. The recorded TestFlight release
remains **1.0 (132)** in both groups.
[Signed Build 133 archive](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133-Evidence/Delivery/Kebab-1.0-133.xcarchive) ·
[Recorded distribution](MULTIPLAYER-STATUS.md).

Kebab is ready to start the comprehensive app-wide bug audit using Build 133
as its verified baseline. Keep the first audit phase read-only and use the
new workflow to freeze scope, capture reproducible cases and prioritize
findings. Count semantics, compact hit geometry, stale content policy,
Markdown import and new feedback rules remain decisions for Sean.
The intermittent counter and the observed Debug reminder test flake belong
in the audit inventory. The
[autonomy audit](AUTONOMY-GAP-AUDIT.md) records remaining source and
automation gaps.
