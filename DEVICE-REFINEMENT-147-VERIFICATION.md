# Build 147 verification

[Baseline and root causes](DEVICE-REFINEMENT-147-AUDIT.md) · [Component contracts](KEBAB-ENGINEERING-GUIDE.md)

## Rendered release checks

The released Build 146 simulator source reproduced the unsupported Copy
Link sheet for a web preview, the longer short-preview row, and an older
reminder note reappearing after relaunch. The before and after sequences
used real SwiftUI views and the local GoTrue/PostgREST service.
[Activity and Copy Link before](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Baseline-146-Fresh/Interaction.mp4)
· [Legacy reminder before](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Baseline-146-Reminder/Interaction.mp4)

- On iPhone 17 in light mode, the one-line standalone activity row
  changed from 105⅓ to 88⅓ points. The multiline row stayed at 105⅓.
  Measuring the image pixels put the dot and avatar within 2 points of
  the visible text center, compared with about 7 points below it in 146.
  Last text ink to divider changed from 30 to 13 points. The accordion
  and child indentation were inspected collapsed and expanded. The
  compact run used iPhone SE, darkness and Accessibility Large.
  [Light comparison](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/After-Activity-Expanded.png)
  · [Loaded photo and initials](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Activity-Profile-Photos.png)
  · [Dark capture](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Reviewed-Activity-Dark.png)
  · [Geometry measurements](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Activity-Geometry.log)
- With a synthetic 1,800 ms preview delay, the app logged the first
  content callback at 510 ms from opening Activity Center. The protected
  preview update arrived 1,932 ms from the page request. Nine receipts
  appeared independently of the preview request.
  [Timing log](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Activity-147-Timing.log)
- The missing historical image opens a sheet with “Entry can’t be
  shared” and Done. The screenshot shows the existing sheet surface and
  the unavailable attachment context behind it.
  [Failure sheet](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/After-Sharing-Failure.png)
  · [Dark failure sheet](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Unavailable-Dark.png)
- The native recipient run switched from owner to a separate account,
  opened the exact invitation created by Copy Link, accepted it, and
  saw the link's title and destination on the shared entry. The hosted
  contract also verifies the original external image URL in the
  recipient projection. The simulator sample uses an illustrative
  image URL and does not validate third-party thumbnail delivery.
  [Recipient preview](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Recipient-Preview.png)
  · [Native sharing recording](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Native-147-Delivery/Interaction.mp4)
- The older note was dismissed while transport was offline. The same
  entry remained in All with the “Reminded” overline and its normal
  read treatment. The app relaunched offline and then reconnected. Its
  server acknowledgement and note dismissal were both confirmed. A new
  scheduled occurrence on the same entry appeared independently.
  [Reminder recording](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Native-147-Reminder/Interaction.mp4)
  · [Acknowledged overline](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/After-Reminder-Acknowledgement.png)

## Tests and hosted authorization

**390 Debug and 389 Release tests passed**, each across 37 suites.
Six distinct signed-source simulator scenarios passed across the
iPhone 17 and iPhone SE runs.
The two added reminder regressions cover legacy microsecond timestamps
and an adjacent occurrence in the same millisecond. Existing fixtures
exercise the original seven-day boundary. The full local multiplayer
contract passed using four accounts and the older invitation regression
passed with nested uploads and ownership checks.
[Debug result](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Debug-Final.xcresult)
· [Release result](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Release-Final.xcresult)
· [Local multiplayer](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Local-Multiplayer.log)
· [Legacy invitations](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Legacy-119-Regression.log)

The read-only hosted inventory found 11 active users and 1,919 entries,
275 with structured links. Entries and normalized media RLS were active.
The private file bucket was already private. The release runner applied
migration `20270101162020` from
`20270101080000_share_links_and_reminder_ack_147.sql`. Installation
added private preview metadata storage, stored procedures and triggers.
It did not rewrite existing rows or alter storage policies.
[Catalog preflight](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Hosted-Preflight.json)
· [Migration receipt](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Hosted-Migration-Applied.json)

The hosted owner, recipient and outsider exercised plain text, body
URLs, generic previews, external source metadata, photo/file mixtures,
attached links on comments, preview denial before acceptance, successful
recipient reads, and private-reference and file authorization. A fresh
Storage signing request verified denial after a file was removed. The
test also confirmed private reminder state and the corresponding read
receipt. Hosted cleanup verified all three synthetic accounts.
[Hosted checks](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Hosted-147-Signing-Recheck.log)

Kebab still requires authorized, available private uploads before sharing.
Optional preview fields pointing at protected storage are omitted. The
original entry and private reference permission rules continue to apply.

## Signed source

Version 1.0 (147) was signed from
`26f5af66c6ad1cb8e0e38d99997332ef378fdfc5` on `codex/device-refinement-147`.
The distribution export passed strict signature validation. Its
entitlements include production APNs for the existing Kebab app and team.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/Kebab-1.0-147.xcarchive)
· [Export identity](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/signed-build.json)

Apple processed Build 147 and both independent group Builds tabs showed
**Testing**. The external group was submitted through TestFlight Beta
App Review.
[Apple verification](/Users/seanforquer/Documents/Codex/Kebab-Device-Refinement-147-Evidence/Delivery/testflight-verification.json)
· [App Store Connect build](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/aba2be23-13e3-4e13-8abf-1d507cd99cd5)

Physical installation, spoken VoiceOver, haptic quality and actual
notification delivery on hardware remain outside this simulator run.
