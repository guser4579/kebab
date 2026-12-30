# Build 129 Activity and collection polish

The baseline is the clean Build 128 release branch at
`c14b65f2a0b8598d6da26922c02447189520b0c6`, including signed source
`9a0392ffffe4e7ae89700b5001f32b025a4c5b4f`.

## Design and implementation decisions

The current Kebab components and native Build 128 captures are the primary
reference. The pass retains the typography, surfaces, action glyph, and
notification navigation. The Habit and Humane Product Design Brief,
Multiplayer Technical Brief and Decision Ledger, Notification Center
Discovery, Build 127 reaction audit, Build 128 Activity audit, and release
status establish the prior behavior. The live Refero connector is unavailable.
The bundled Refero craft guidance supports a visible interaction surface
and an independently sized touch target.

| Area | Decision | Basis |
| --- | --- | --- |
| Reaction chips | Use one balanced group inset and one 6-point visual pill inset, independent of the 44-point interaction target. | Build 128 uses Kebab's shared wrapping layout and the user requires more space inside the capsule. |
| Activity loading | Keep Build 128's stable scroll container and bounded requests. Pull-to-refresh recovers from failure. Existing rows stay visible during revalidation. | Build 128's native reproduction showed a valid page can be lost by an unstable empty scroll viewport. |
| Notification rows | Center the reminder clock next to the complete content column. Tap opens the original target and acknowledges it. Hide receipt-history and overflow affordances. | The product brief for this build keeps existing grouping, read semantics, and receipt storage. |
| Collection membership | Merge the current collection projection into direct entry reads before publishing an edit or shared update. | Direct reads have content and revision fields. Feed and search projections separately resolve collection IDs, labels, and parent relationships. |

The technical scope is the iOS app and its verification fixtures. Existing
hosted receipt, reaction, privacy, and collection contracts continue to apply.

## Native and functional verification

The full suites passed 329 Debug tests and 328 Release tests. The new
regressions cover parent and subcollection data through edits, saved
attachments, serialized snapshots, explicit membership changes, and stale
content projections. No migration or hosted configuration change was needed.

- **Reaction layout.** The same component places a symmetric vertical inset
  around the group and uses a six-point capsule inset on all four sides.
  A separate minimum 44-point target retains tap and long-press interaction.
  The single, wrapped, and multiline comment captures show the same capsule
  height within one pixel at a 950-pixel preview size. The original reaction
  action asset matches Build 128 byte for byte.
  [Single pill](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/single-reaction.png) ·
  [Wrapped entry with attachment](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/wrapped-entry.png) ·
  [Multiline comment](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/multiline-comment.png) ·
  [Pixel measurements](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/visual-measurements.log).
- **Activity refresh and actions.** Native malformed-page testing showed an
  error and recovered with a pull. Opening a due reminder still marked the
  receipt read. The offline relaunch retained the list and recovered on a
  later pull. The empty fixture showed a confirmed empty state without
  refresh chrome. Native checks found no receipt menus or snooze, dismiss,
  or retry controls. The initial combined large-device run used a simulator
  binary that predated the scroll accessibility identifier. The pull case
  passed when repeated against the final binary.
  [Failure](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/activity-pull-recovery.png) ·
  [Recovered inbox](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/activity-centered-clocks.png) ·
  [Pull and offline relaunch result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Pull-Recovery.xcresult) ·
  [Confirmed empty result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Empty-AX.xcresult).
- **Reminder alignment.** Short and multiline light-mode rows measured clock
  centers within half a preview pixel of their centered unread dots.
  Dark Accessibility Large on iPhone SE showed the clock centered in both
  row heights. The existing note preview, due-date cutoff, and unread
  state were preserved in the native fixture.
  [Dark Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/dark-ax-reminder-clocks.png).
- **Collection continuity.** The parent collection label stayed visible
  while a delayed save was pending and after confirmation. An edit to a
  subcollection entry retained its attachment and label through offline
  relaunch and later server confirmation. Tapping the label opened the
  original parent and subcollection. Entry detail showed the confirmed
  content. The stale response rule is covered by the model test.
  [Saved subcollection provenance](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/collection-retained-after-save.png) ·
  [Native collection result](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Large.xcresult).
- **Other native checks.** Reaction layouts ran in light and dark, on iPhone
  17 Pro Max and iPhone SE, with Accessibility Large and Reduce Motion.
  [SE Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-SE-AX-Verified.xcresult) ·
  [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-129-Evidence.yvpe0X/Native-Reduce-Motion.xcresult).
