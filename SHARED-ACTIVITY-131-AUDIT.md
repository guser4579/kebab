# Build 131 shared activity and export

The baseline is Build 130 at `e2dea1a405a45ab89ee2e00f7e3482a06c1c5407`. The Multiplayer Decision Ledger, Technical Brief, Habit and Humane Product Design Brief, existing visual standards, Build 130 audit, and Refero’s local motion guidance govern this pass. The separately named Product Vault Index, Design Standards and Visual Polish Backlog were unavailable in the accessible workspace. The live Refero connector was unavailable.

| Area | Design and implementation decision |
| --- | --- |
| Feed recency | Present the existing server ordering timestamp above the byline using the supplied trending-up asset. Unread receipts take priority during the seven-day presentation window. |
| Reply read state | Use the existing exact-target receipts. Both feed and Activity Center use the same stable viewport check. An Activity route narrows automatic acknowledgment to its focused reply. |
| Header and notification rows | Reuse the sticky header, avatar stack, contextual sheet and existing colors. Drop the header status pill. Center portrait and reminder icons on the content and derive nested alignment from the parent avatar rail. |
| Export | Add a local Markdown export to the existing owner share sheet. Use fresh authorized root and paged reply reads, verified collection context, and the existing participant RPC. Use the native iOS share sheet for handoff and offer a local copy action. An unavailable connection fails closed. |

## Receipt semantics

Recent unread counts and per-reply dots read the same viewer-scoped receipts
as Activity Center. Exposure requires at least 60% of the smaller of the reply
row and viewport heights for 450 milliseconds. The Activity Center path
restricts automatic acknowledgement to the exact focused reply. Acknowledging
a receipt uses the existing durable outbox. Own activity and unrelated
Activity Center event handling retain their existing rules.

The overline keeps the original byline time visible. It uses New activity
with the current receipt count, then Active through 24 hours or Last active
through seven days. The seven-day deadline applies to the overline only.
Chronology and receipts remain available through existing feed and Activity
Center behavior. The implementation uses the supplied `trending-up.svg`.

## Export boundary

Send to AI appears on the existing owner share surface for personal or shared
entries. The Markdown includes source authors, UTC dates, authorized
collection context and participant names, chronological comments and replies,
and attachment descriptions. It preserves Unicode, line breaks and public
links. Structured attachments contribute metadata only. Recognized private
media and invite links in the original text are omitted.

Fresh authorized requests are required before sharing. The native simulator
covered transport failure, retry, the iOS destination chooser and Copy
Markdown. No installed AI destination was exercised. The user selects the destination in the system handoff. Markdown generation
and the clipboard copy run on-device.

## Backend and governing documents

Build 131 uses the already deployed feed, receipt, participant and entry
contracts. No migration or backend deployment was needed. The hosted contract
verified independent reads, own-activity exclusion, canonical feed movement,
reaction independence, and access revocation. Realtime delivered each
observed insert to the recipient and none to the outsider. The hosted fixture
cleanup verified removal of all four synthetic accounts.

The repository decision ledger and Desktop Multiplayer Decision Ledger and
Technical Brief were updated for recency, exact read exposure, the detail
header, the Activity Center rows and the export boundary.

## Verification

Debug passed **336** tests and Release passed **335** tests across **31** suites
per configuration. The six targeted native scenarios passed on the iPhone 17
Pro Max and iPhone SE. They covered the chronological move during scrolling,
exact exposure with independent viewer receipts, Back and swipe-back restoration,
dark Accessibility Large, Reduce Motion and dated overlines, Markdown sharing
and retry, and offline reply reconciliation on relaunch.

The native captures show the same shared root moving once, the original
byline time beside the author, the reply dot still present during the exact
Activity push, and the neutral bell with a separate red dot. The iPhone SE
captures show centered avatars and reminders on wrapped rows. The nested
avatar begins at the parent text rail while its unread dot stays in the outer
rail. The Bell pixel check confirmed that red pixels are confined to the dot
in light and dark Accessibility Large captures.

- [iPhone 17 Pro Max feed and detail](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Native-Large-Final.mp4) · [Unread during the exact Activity push](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Native-Large-Final-58s.png) · [Feed after reading](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Chronology-Final/130-order-persists-after-read.png).
- [iPhone SE dark Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Native-SE-Final.mp4) · [Nested Activity](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Small-Final/131-dark-accessibility-nested-activity.png) · [Invitation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Small-Final/131-dark-accessibility-invitation.png) · [Reminder](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Small-Final/131-dark-accessibility-reminder.png) · [Bell pixel check](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/bell-pixels.txt).
- [Swipe-back, Reduce Motion, export, and offline relaunch](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Native-Interaction-Final.mp4) · [Native Markdown destinations and copy](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Interaction-Final/131-native-markdown-share.png) · [Offline recovery](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Interaction-Final/131-recovered-reply-once.png).
- [Local chronology and receipt contract](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/local-contract.log) · [Reaction regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/reactions-contract.log) · [Reminder regression](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/reminders-contract.log) · [Hosted contract and cleanup](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/hosted-contract.log).

The native matrix covered simulator UI and accessibility metadata. Physical
devices and the spoken VoiceOver experience remain unverified. The native
share test exercised the system chooser and copy action. Availability and
import behavior for a specific installed destination remain unverified.

## Share icon revision

Send to AI uses the supplied `ai-brain-03.svg` as a vector template in the
share row. The standard icon scales the 24-by-24 SVG to a 21-point glyph
inside the usual 24-point grid. It inherits the row's foreground tint.
The full Debug and Release suites passed again. The native share scenarios
covered light and dark appearances and the existing offline retry and copy flow.

[Light share sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Share/131-share-actions.png) ·
[Dark share sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Share/131-share-actions-dark.png) ·
[Native results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Native-Share-Icon.xcresult) ·
[Measured icon alignment and tint](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Alignment-and-Tint.txt).

## Signed artifact

Build **1.0 (131)** was archived and exported from
`f07cf29480a3fdfd224327e797c1715104815fd9` using Apple Distribution team
`CPAS7LJ7Q5`. The archive and IPA passed strict signature verification.
The IPA uses hosted multiplayer and excludes the debug auth bootstrap.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/Kebab-1.0-131.xcarchive) ·
[Exported IPA](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/export/kebab.ipa) ·
[Verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/ipa-verification.json) ·
[Checksum](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/ipa-sha256.txt).

## TestFlight

Apple accepted the existing signed icon revision at **2:02:07 p.m. ET**
on December 30, 2026. The external group was added through TestFlight Beta
App Review with automatic tester notification enabled. Each group's Builds
page showed **1.0 (131)** as **Testing** at **2:06 p.m. ET**.

[Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
[External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
[Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-131-Evidence/Icon-Revision/Delivery/upload.log).
