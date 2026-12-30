# Build 132 notification previews and unread reply dots

Build 132 follows Build 131 at `c478711e2deb1b2617a14ea4174786d92d6c2402`.
The reference is Kebab’s existing Activity Center and thread appearance.
Reviewed the Build 131 audit, the repository and Desktop Multiplayer Decision
Ledgers, the Desktop Multiplayer Technical Brief, the Notification Center and
Shared Entry Discovery, and Refero’s bundled motion guidance. The separately
named Product Vault Index, Design Standards and Visual Polish Backlog were
unavailable through the workspace and connected Drive search.

## Grouped replies

The accordion retains its count, parent entry preview, actor, date,
indentation, avatar positioning, unread rail, and exact navigation. Inside
expanded shared-reply groups, the client batches the exact target IDs through
the existing authorized entries view. It binds each result to its original
receipt and root. The formatter preserves line breaks, flattens Kebab rich
text, redacts links, and applies the current 90-character and two-line preview
limits. Empty and attachment-only replies use short summaries. An absent,
hidden, deleted, or mismatched reply uses a generic unavailable label.

The inbox stores the exact preview only in memory. Collapse, account or
foreground changes, pull-to-refresh, and existing Activity invalidation
govern the preview lifecycle. The Activity row keeps its combined accessible
actor, title, preview, and read-state presentation. The existing route still
opens the receipt’s precise target.

## Unread reply dots

The existing 450 ms stable-visibility check at 60% of the smaller of row
height and viewport height still controls the receipt. The row now holds the
drawn dot for 900 ms from the start of that exposure, computed as twice the
existing delay. A pending unread receipt keeps the dot visible after the
visual hold. The hold never marks a receipt read. The accessible read state
continues to reflect the real per-viewer receipt. The dot uses the same
position, size, and blue color in both appearances and under Reduce Motion.

## Authorization and release scope

The feature uses the existing hosted entries view, Activity page, and receipt
outbox. There are no migrations or hosted configuration changes. The hosted
contract covered exact comment and nested reply targets, outsider denial,
revoked-member denial, and independent receipts for three participants. All
four synthetic hosted accounts were removed after the check.

## Verification

Debug passed **340** tests and Release passed **339** tests across **32**
suites per configuration. Focused tests verified exact targets and root context,
multiple independent previews, truncation, multiline rich text, attachment and
empty fallbacks, deleted or hidden bodies, wrong roots, unauthorized or missing
targets, and the doubled visual duration.

Three native scenarios passed. On the iPhone 17 Pro Max, both child rows opened
their exact targets and the inbox restored its prior scroll position on Back.
Opening the root left both offscreen replies unread. Casey’s dot cleared after
exposure while Blake’s stayed unread. After Avery read both, the feed and
Activity Center reflected the new state while Devon’s receipts remained
unread. Blake and Casey each received only the other author’s reply receipt.
The iPhone SE covered dark mode and Accessibility Large, and the Pro Max
covered the grouped previews with the system’s Reduce Motion setting enabled.

- [Light grouped previews](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Large/132-distinct-grouped-previews.png) ·
  [Dark Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Small/132-dark-accessibility-nested-preview.png) ·
  [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Large/132-reduce-motion-grouped-previews.png).
- [Both dots during the exact Activity push](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Native-Large-45s.png) ·
  [Only the unrelated reply remains unread after exposure](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Native-Large-46s.png) ·
  [Native large recording](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Native-Large.mp4) ·
  [Native SE recording](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Native-SE.mp4).
- [Debug results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Debug.xcresult) ·
  [Release results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Release.xcresult) ·
  [Native large results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Native-Large.xcresult) ·
  [Native SE results](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Native-SE.xcresult) ·
  [Local contract](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/local-contract.log) ·
  [Hosted contract](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/hosted-contract.log).

Native checks covered accessibility labels and reduced-motion behavior.
Spoken VoiceOver and physical-device behavior remain unverified. The precise
900 ms relationship is covered by the timing test. The recording shows the
visible state during and after the navigation.

## Signed artifact

Build **1.0 (132)** was archived and exported from
`b54f01433d47f2fe1528068b46b32bf6eedf1961` using Apple Distribution team
`CPAS7LJ7Q5`. The archive and IPA passed strict signature verification.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Delivery/Kebab-1.0-132.xcarchive) ·
[IPA verification](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Delivery/ipa-verification.json).

## TestFlight

Apple accepted the existing signed archive at **2:32:18 p.m. ET**
on December 30, 2026. App Store Connect listed **1.0 (132)** as
**Testing** on both group pages at **2:51 p.m. ET**. The external group
was added through TestFlight Beta App Review with automatic tester
notification enabled.

[Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds) ·
[External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds) ·
[Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-Activity-Previews-132-Evidence/Delivery/upload.log).
