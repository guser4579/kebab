# Build 136 shared activity and larger text

Build 135 signed source `b13edf233378b10151913b437dc45acb7fd06bad`
and release head `275667a50858ec972aa36b0f0e20f0c8a98df75e` establish
the starting behavior. The current Kebab layout, engineering registry, and
Build 134/135 native captures are the reference lock. The Refero typography
and control guidance informed flexible row heights with unchanged default
layout targets. Live Refero was unavailable. Apple’s typography guidance
informed growing type and meaningful glyphs while retaining the same
layout hierarchy. [Apple Dynamic Type guidance](https://developer.apple.com/design/human-interface-guidelines/typography)
· [Build 135 verification](NOTIFICATION-DELIVERY-135-VERIFICATION.md)
· [Build 134 native baseline](BUG-AUDIT-VERIFICATION.md).

The repository engineering guide supplies the component design standards and
domain contracts for this pass. A separately maintained Product Vault Index
or Design Standards document was unavailable in the accessible local sources.
[Design standards and domain contracts](KEBAB-ENGINEERING-GUIDE.md)
· [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md).

## Changes

- The All-feed cursor and the overline now use separate timestamps. Creation
  and manual resurfacing still determine order where applicable. Their
  timestamps carry no shared-activity meaning. Creating an invitation may
  establish an authorization context and retain its internal audit record.
  Copying, creating, replacing and revoking links produce no Activity Center
  receipt or notification. A genuine membership transition, including a
  reusable-link acceptance, moves the canonical root through the same keyset
  order. The existing per-recipient join receipt still excludes the joiner.
  Feed unread counts remain scoped to unread replies.
- Existing legacy direct-share conversations retain their eligible reply
  overlines. The compatibility check returns only a boolean to an active
  viewer authorized for that root. Existing entry and share policies still
  authorize the feed.
- The unread reply dot’s visual hold is 2,700 ms, triple the previous
  900 ms. The same exact-content exposure predicate and 450 ms receipt delay
  control read state. Position, styling, and the feed’s per-user receipt
  projection have their existing behavior.
- The composer’s action rail follows actual growth of a text line. TextKit
  uses the view’s content-size trait. Single-line controls share a center,
  and multiline controls stay anchored to the bottom. Compact and expanded
  editors, headers and action rows retain their default layout footprints
  while giving scaled text more room. Meaningful glyph growth is bounded
  by the existing icon grid. Enlarged bylines can wrap with an aligned
  timestamp. Sheet rows can expand and keep their glyph centered.

## Verification and release

The signed application source is `b9739319473a6aeeff886cec5d61c7700244d976`
on `codex/activity-accessibility-136`. Debug passed **358** tests and
Release passed **357**, each across **34** suites. The native fixture
requires a fresh sign-in code from each request. After the fixture retry,
all **nine** native scenarios passed against Build 136.
[Debug results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Debug-final.xcresult)
· [Release results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Release-final.xcresult)
· [Seven targeted Activity and timing tests](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Dot-Timing.xcresult).

### Native evidence

Each manifest links the original screenshots and simulator recording. The
visual review included feed and detail changes after the join, nested reply
dots, keyboard and attachment transitions, centered control rails, expanded
headers, grouped previews and sheet action layouts. The default compact
composer measured 48 points in the native run. It measured 50 at XL and
51 at XXL. XCTest checked 44 × 44 point control targets. The compact editor
scrolls its text once it reaches its height limit with the keyboard up,
and keeps the bottom control row visible.

| Scenario | Simulator and settings | Native manifest |
| --- | --- | --- |
| Link creation and confirmed join | iPhone 17 Pro Max · default, light | [Before, after and unread join](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Link-Activity/evidence.json) |
| Default compact and expanded composer | iPhone 17 · default, light | [Default controls](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Composer-Default-Final/evidence.json) |
| Composer at the first size above default | iPhone SE · XL, light | [XL controls](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Composer-XL-Final/evidence.json) |
| Composer at the second size above default | iPhone 17 · XXL, dark | [XXL controls](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Composer-XXL/evidence.json) |
| Compact and expanded composer, keyboard and photo transitions | iPhone SE · Accessibility Large, dark | [Accessibility Large recording](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Composer-Accessibility/Interaction.mp4) · [Manifest](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Composer-Accessibility/evidence.json) |
| Grouped Activity previews and Back | iPhone SE · Accessibility Large, dark | [Activity Center](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Dark-Accessibility/evidence.json) |
| Exact nested targets, independent receipts and cross-surface synchronization | iPhone 17 Pro Max · default, light | [Nested replies](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Exact-Replies/evidence.json) |
| Entry Actions, Reminder, Share and collection sheets | iPhone 17 Pro Max · XXL, light | [Contextual sheets](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Sheets-XXL/evidence.json) |
| Reaction chips, picker and attribution | iPhone 17 Pro Max · XXL, dark, Reduce Motion | [Reactions](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Native-Reactions-Reduce/evidence.json) |

### Hosted verification

Applied `20270101030000_shared_activity_136.sql` to Supabase project
`bjhyaqjimicxtgulvnrl`. Its hosted ledger entry is
`kebab_share_link_activity_136_d074094ce632`, version `20261231004352`.
The additive migration retains the existing feed cursor and old RPC
fields, adds the meaningful activity projection, and leaves historical
rows intact. The 135 notification dispatch configuration was untouched.
[Migration](supabase/migrations/20270101030000_shared_activity_136.sql)
· [Hosted ledger and checksums](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/migration-hosted.json).

Local contracts passed for unopened links, regenerated and revoked links,
retry-safe joins, feed keyset stability and three independent reply receipts.
Hosted tests verified the authorized and denied feed, roster and receipt
cases. Recipient/outsider Realtime observations were **3/0** for both join
scenarios and **1/0** in the separate authorization scenario. Previously
delivered activity and content signals were unavailable after revocation.
Both hosted runs verified removal of all **seven** synthetic accounts.
[Link contract](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/local-link-final.log)
· [Feed and receipts contract](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/local-shared-regression.log)
· [Hosted join results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/hosted-136.log)
· [Hosted authorization results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/hosted-authorization.log).

### Signed archive and TestFlight

Apple Distribution signing and strict local verification passed for
`com.sean.kebab`, **1.0 (136)**. The archive contains the production APNs
entitlement with Activity push enabled. The test-only branch changes do
not affect the signed application. Spoken VoiceOver traversal and physical
iPhone push delivery were outside the simulator verification. The native
assertions exercised accessibility metadata and target geometry.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/Kebab-1.0-136.xcarchive)
· [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/ipa-verification.json).

Apple accepted the archive at **7:51:50 p.m. ET** on December 30, 2026.
By **8:02 p.m. ET**, the Builds pages for both groups showed
**1.0 (136)** as **Testing**. Internal distribution was automatic.
External distribution completed through TestFlight Beta App Review with
automatic tester notification enabled.
[Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/upload.log)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Activity-Accessibility-136-Evidence/Delivery/testflight-verification.json).
