# Bottom sheets and Search · Build 144 verification

[Pre-implementation audit](SHEETS-SEARCH-144-AUDIT.md) · [Release status](MULTIPLAYER-STATUS.md)

## Shared sheet motion

Recorded the same entry-action-bar interaction on the same iPhone 17
simulator using signed-source Build 143's simulator app and the Build 144
candidate. Each recording contains three consecutive Share opens with an
outside-tap dismissal between them. OCR tracked the vertical center of
“Share by email” on rendered frames. The final center was 693.6pt across
all six opens.

| Build | Upward overshoot from the settled row | Evidence |
| --- | --- | --- |
| 143 | 547.0pt, 550.7pt, 557.7pt | [Before frames](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Share-Before.png) · [Recording](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Share-Baseline/Interaction.mp4) |
| 144 | 0pt, 0pt, 0pt in the sampled frames | [After frames](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Share-After.png) · [Recording](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Share-Candidate/Interaction.mp4) |

Comparing the frames showed that the earlier scroll viewport began at the
available screen height before shrinking. The measured viewport now
reports readiness with its content, and the shared panel transitions once
window and panel dimensions stabilize. The lower curvature, 8pt edge
gutter, content positions and settled height match the prior compact menu.
All contextual sheets use the same measurement gate. The Reduce Motion
role, focus and keyboard ownership, outside tap, header drag, deferred
handoffs and one entrance feedback trigger stay with the original owners.
The native hierarchy also exposed an early candidate where Apply had the
579pt height of the entire filter sheet as its accessibility frame. Giving
Escape a containing accessibility group restored the primary button's own
activation frame. The native regression checks its actual bounds.

The OCR logs and source are preserved beside the recordings. The logs
describe rendered simulator samples and their visible row position.
[Baseline sample](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Share-Baseline-frames.json)
· [Candidate sample](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Share-Candidate-frames.json)

## Search behavior and evidence

- Idle Search presents Recent images, Recent links, Recent files, Random
  entry and Collections in order. The divider appears with actual history.
  Random has 16pt row spacing on both sides. The input is positioned from
  the visible chevron, with a 16pt leading gutter and 24pt glyph-to-field
  gap. Collection rows retain the normal minimum target.
- The canonical folder and shuffle SVGs match the two supplied files
  byte-for-byte. Old folder shapes and dice are absent from the iOS catalog.
  The lead glyphs for Random and Collections use white on a contrasting
  square. The Random detail control and history removal use the optical
  trailing gutter. [Asset hashes](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/asset-sha256.txt)
- Filter chips expose scope, content, results, access, people, dates and
  sort. Each opens the existing filter sheet at its section. A selected
  chip keeps its value and selection trait. The chip strip and result list
  scroll independently, with the query and result anchor preserved on Back.
- Recents browse the existing authorized corpus. Each row shows a reserved
  thumbnail, favicon or file-kind tile and the real entry text. Photo tap
  opens the existing gallery; text tap opens the canonical entry or reply.
  A directional swipe uses the order of the originating view and does a
  fresh shared access check before replacing the destination. The screen
  edge, vertical scroll, carousel, zoom and composer retain their gestures.
  Previous and Next are also exposed as named accessibility actions.

No Supabase migrations, function deploys or production configuration
changes. The synthetic attachment fixture uses the existing local gateway
and owner authorization. It serves only its own synthetic image objects.

## Regression runs

Debug passed **383 tests** and Release passed **382 tests**, each across
37 suites. Seven distinct native scenarios passed in nine device/scenario
runs. The signed source is `9b36f0fbfc9d400a2b9dce01582b472f7cf055c7`.
[Debug result](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Debug-Signed.xcresult)
· [Release result](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Release-Signed.xcresult)

| Device and environment | Native scenarios and evidence |
| --- | --- |
| iPhone 17, light and dark | Landing, ordered rows and targets, history divider, horizontally scrolling chips, filter application/restoration, Random, repeated Share, recents, photo paging, media gesture priority, neighboring entry navigation and list restoration. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Large-Optical-Final/Interaction.mp4) · [Rendered states](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Search-Final-Review.png) |
| iPhone SE, Accessibility Large, light and dark | Landing, chips, Random, photo and entry paging, long list restoration, repeated Share, real software keyboard and drag dismissal. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Compact-Optical-Final/Interaction.mp4) · [Compact visual review](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Search-Compact-Final-Review.png) |
| iPhone 17, system Reduce Motion | Three Share cycles, entry actions, Add to collection and its return, reminders, collection actions and outside-tap dismissal. Add to collection retains its existing full-screen route. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Contexts-Final/Interaction.mp4) · [Contextual surface review](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Contextual-Sheets-Review.png) |
| iPhone 17, offline relaunch and authorized collection scope | Scoped results, exact child collection, opening the same personal file after relaunch with synchronization unavailable. [Recording](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Scope-And-Offline/Interaction.mp4) · [Rendered states](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Scope-And-Offline-Review.png) |

The Reduce Motion and offline recordings use runtime `af4c513`. The final
source differs from that runtime only in the drawing-grid sizes of the
Search history remove and Random-header shuffle glyphs. Foreground pixel
sampling of the final source confirmed a 16pt leading chevron gutter, a
24pt chevron-to-input gap and 16pt trailing gutters for both shuffle and
history remove on both devices. The compact evidence runner expected a
different label for the keyboard attachment. All three XCTest cases
passed, and the visible keyboard screen was confirmed at its recorded
name, `144-share-keyboard`.
[Optical measurements](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Search-Optical-Measurements.txt)
· [Compact XCTest result](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Compact-Optical-Final/Tests.xcresult)

## Signed artifact

Version **1.0 (144)**, bundle `com.sean.kebab`, signed source
`9b36f0fbfc9d400a2b9dce01582b472f7cf055c7` on `codex/sheets-search-144`.
Xcode signed and exported the Release archive. Strict signature
validation passed on the exported app. It has production APNs
entitlements, hosted multiplayer and activity push enabled, and
debugger entitlement disabled.
[Archive](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/Kebab-1.0-144.xcarchive)
· [Distribution export](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/export/kebab.ipa)
· [Signed identity and SHA-256](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/signed-build.json)

## App Store Connect

Xcode confirmed the exact archive upload at **19:22:41 ET on December 31,
2026**. App Store Connect subsequently showed **Complete** for iOS
1.0 (144) and **Testing** for that exact version on both group Builds tabs.
The internal assignment already existed. The exact build was added to
the external group and submitted for TestFlight beta review.
[Upload log](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/upload.log)
· [App Store Connect verification](/Users/seanforquer/Documents/Codex/Kebab-Sheets-Search-144-Evidence/Delivery/testflight-verification.json)
· [Release status](MULTIPLAYER-STATUS.md#client-144-rollout--shared-sheets-and-search)

## Verification limits

The design audit records which current standards could be consulted and
the approved 143 reference used to fill the live-Vault access gap. Native
checks use synthetic entries and test accounts. Simulator accessibility
and motion evidence do not establish spoken VoiceOver, physical haptics,
device playback feel, or installation on a physical iPhone.
