# Shared entries and chronological activity

## Build 129 reproduction and scope

Build 129 signed source was `c5ccab188c0e29368c0245a5be0f8c4528493dce`. The clean release head was `a852ae6b92042e3b6a3adbb92e569eea1300c056`. Against the local Supabase stack, two independently authenticated accounts verified that a shared root between two personal roots stayed in its original position after two collaborator replies. Activity Center returned both receipts while the feed RPC collapsed them to one cue. An explicit resurface moved the original root. The current detail uses the ordinary sticky bar, with identities in the thread. Collaboration membership and avatars already have server authorization, but detail has no roster projection.

Reviewed the available Habit and Humane Product Design Brief, Multiplayer Technical Brief, Decision Ledger, Notification Center and Shared Entry Discovery, Engineering Handoff, Build 129 audit and status, and Kebab's repository visual guidance. The standalone Product Vault Index, Design and Interaction Standards, and Visual Polish Backlog were not located in the local sources. The Refero connector was unavailable. The bundled Refero motion guidance on preserving context during layout changes and Build 129's rendered Kebab components guide this pass.

| Seam | Proposed contract |
| --- | --- |
| All feed and keyset cursor | Read the maximum of root creation, the existing resurface clocks and the latest immutable shared-reply event. Break ties by descending root UUID. Keep old RPC contracts available. |
| Refresh and scrolling | Merge by canonical entry ID and keep the newest known server cursor value for each row. Hold movement away from the stable live edge and while scrolling, using the existing unseen-arrival behavior. An outbox reply can promote its root provisionally while awaiting the server clock. |
| Read state | Project each eligible unread reply receipt. Use the existing durable read mutation from both routes and acknowledge feed replies only after visible exposure. Reading does not modify the chronological key. |
| Detail presentation | Extend the sticky detail bar with a leading collaboration group, centered status pill and optional participant stack. Reuse profile avatars and the contextual sheet, with a server-authorized roster and no on-device roster snapshot. |

## Implementation

`20270101010000_shared_feed_activity_130.sql` adds a reply-order index,
a versioned All-feed projection, the exact unread reply receipt projection,
a roster RPC, and narrowly scoped Realtime roster and receipt signals.
The order key uses the newest server timestamp from creation, immutable
reply activity, and the existing resurface clocks. The cursor keeps
PostgreSQL's full precision and uses the root UUID as its second key.
Existing feed RPCs remain callable. Activity Center uses its existing inbox
and read mutation with a reply visibility check for hidden, deleted, and
revoked targets. The roster requires a live root, current viewer access, and
active account membership. The existing signed-avatar authorization also
covers active co-members in that boundary.

All uses the existing entry surface and creation byline. Its overline is
derived from existing notification IDs. Feed-originated thread replies
acknowledge their own IDs after at least 60% of their maximum visible height
has been exposed for 450 ms. An exact Activity Center route continues to
acknowledge the selected item through the same durable write queue.
The shared detail header places the avatar stack to the left of the title
and participant count, between Back and the blue status pill. The stack and
pill center against the complete text block. Up to two participants and an
overflow count use 32-point circles with 12-point overlap and a one-point
surface-colored edge. The stack and text share one 44-point minimum control.
In tight layouts the preview yields space to the title and the sheet still
contains the full roster. Accessibility Large keeps “shared entry” readable
with long names, and the control exposes the full owner name and count.
The roster uses existing avatar fallback and contextual sheet presentation.

The feed merges rows by canonical ID, rejects stale order keys and holds
movement while scrolling or reading history. A queued local reply can
provisionally promote its root before the server confirmation, without using
a device clock in the server cursor. Shared content and roster names remain
out of persistent read caches. The native drag also exposed a lazy-stack
layout loop driven by transient content heights. History prefetch now tracks
viewport proximity and page additions.

## Hosted deployment and contract checks

Management migration ledger version `20261230172447`, applying
`20270101010000_shared_feed_activity_130.sql`. The hosted function bodies
matched the Build 129 definitions before migration. The read-only preflight
recorded 11 active accounts, 1,897 entries and 73 Storage objects. The
migration contains no content rewrite or Edge deployment.

The four-account hosted feature contract verified initial order, reply and
nested-reply movement, a single root across pagination, replay, source-exact
read state, reaction independence, resurface, hide, revocation, tombstones,
and participant authorization. The existing hosted multiplayer contract
passed with private media signing, Realtime isolation, legacy CRUD, and
account retirement. Local reaction and reminder contracts passed.

Supabase Realtime delivered the new reply signal, exact read signal, and roster
change separately to the authorized account. Each check observed one recipient
signal and zero outsider signals. The four temporary hosted accounts were retired
and cleanup was verified.

## Native verification

The native iPhone 17 Pro Max recording shows an ordinary personal entry and
a shared entry before activity. A collaborator replied during a held drag.
The visible order stayed stable, and the existing shared row moved at the
live edge. The same row displayed one and then two unread events. Opening
the nested event from Activity Center acknowledged that event, and viewing
the other reply through the feed cleared the group. The root retained its
new position. The saved Activity Center row restored after Back and a
separate edge-swipe check. An offline reply moved the root provisionally and
reconciled to one root and one reply after relaunch.

The header and roster were inspected in light mode on iPhone 17 Pro Max and
dark mode at Accessibility Large on iPhone SE. The native test checked the
44-point minimum hit area, complete accessibility label, and vertical
midpoint of the status pill. The horizontal preview shows two 32-point
avatars plus the same-size overflow bubble, with photos and initials centered
inside each circle. The screenshot measurement
finds 20-point center spacing, which gives 12 points of overlap. At
Accessibility Large on iPhone SE the roster preview yields to the title and
the sheet still shows the complete names. A separate dark-mode run used the
native Reduce Motion setting. VoiceOver labels were inspected through the
native accessibility tree. Spoken VoiceOver on hardware remains unverified.


## Evidence

- [Chronological feed and shared receipt result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Native-Chronology.xcresult) ·
  [Native chronology recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Feed-Chronology-and-Read.mp4).
- [Final swipe-back and Reduce Motion cases](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Native-Swipe-and-Motion.xcresult).
  The earlier offline probe expected the send button while the composer was
  empty. The corrected native probe passed the offline promotion and relaunch
  scenario. [Offline verification](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Final/Native-Horizontal-and-Offline.xcresult) ·
  [Recovered reply](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Final/large-visuals/130-recovered-reply-once.png).
- [Final horizontal header](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/shared-header.png) ·
  [Participant sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/large/participants.png) ·
  [Native recording](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Shared-header-large.mp4) ·
  [Overlap measurement](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/stack-measurement.txt).
- [iPhone SE dark Accessibility Large header](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/small/header.png) ·
  [iPhone SE participant sheet](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/small/participants.png) ·
  [iPhone SE native results](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Native-SE-Header.xcresult).
- Final source `1cd30236e0a4c92d842ed2a7f322462b5c359ee3` passed 331 Debug and
  330 Release tests across 30 suites.
  [Debug](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Debug.xcresult) ·
  [Release](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Release.xcresult).
- The signed Release IPA is 1.0 (130), bundle `com.sean.kebab`, team
  `CPAS7LJ7Q5`, with hosted multiplayer enabled and external TestFlight
  eligibility. [Archive](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/Kebab-1.0-130.xcarchive) ·
  [Signature and entitlements validation](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/ipa-verification.json) ·
  [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/ipa-sha256.txt).


## TestFlight

Apple accepted 1.0 (130) at 12:54:14 p.m. ET on December 30, 2026.
App Store Connect listed the build as **Processing**. Tester availability
is pending Apple processing. [Upload receipt](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-130-Evidence/Delivery/upload.log) ·
[App Store Connect](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios).
