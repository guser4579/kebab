# Build 118 investigation and design decisions

Baseline `c46affc14df157944d8c43dc8f754b3819b0155b`. Production code was
unchanged when this note was written.

## Reproduced and traced

- **Share Link.** A rolled-back local call to `multiplayer_create_invitation_114`
  on an existing private photo entry returned SQLSTATE `22023` with “Only text
  and private Kebab references can be shared in this version.” The invitation
  calls the pre-editor `multiplayer_normalize_references` before turning a private
  root and its replies into one share context. It rejects all photo and file
  descriptors. Already-shared editor media uses the private `entry-files`
  bucket, the editor media table and membership-gated signing. The fix should
  register validated files there transactionally during conversion, preserve
  each entry and its attachment order, and keep public legacy media separate.
  Reusable invitations address the root thread. Individual comment invitations
  have no separate product contract.
- **Search.** The corpus pages through the account's UUID-ordered raw entries,
  then the state store filters the same ownership boundary again. In multiplayer
  mode both layers deliberately exclude entries with a share context. Making
  an old entry shared can remove it from the index, along with its searchable
  replies and editor-projected media. The raw query also omits deletion
  metadata. Explore is conditional on corpus data and therefore disappears
  when empty or incomplete. The engine already indexes normalized text, lists,
  filenames, and collection names. The repair belongs in corpus construction,
  access filtering and lifecycle. Exact thread navigation stays in the existing
  Search workspace.
- **Feed return.** Jump to newest sends an animated edge request through a
  SwiftUI transaction over a lazily measured target layout. Reaching the edge
  can simultaneously insert buffered arrivals and promote pending rows.
  The initial jump is most exposed to unmeasured heights. The source establishes
  a coupled scroll and layout transaction. Native video will determine the
  visible effect after separating the two. Place a constant scroll target outside the lazy stack and flush arrivals
  outside the animation while retaining UUID identity.
- **Expansion and publishing.** `EntryRowView` owns ephemeral text expansion;
  the inline button is below the paragraph. Its height changes without
  animation today, but the button leaves reach and row recycling can lose the
  state. Rich content has a second disclosure in `PostedRichBody`. Detail
  renders through `EntryContentView`. Move feed expansion ownership to its
  persistent scope and give collapse a fixed reachable position above the
  composer. MainAppView separately owns the post-capture action strip,
  timer and duplicate editing routes. Retire that state while keeping the
  entry action sheet and its commands.
- **Sheets and accessibility.** The current host derives a single large radius
  from the edge of the phone and imposes a 32-point minimum on smaller devices.
  Its opaque fill and centered stroke are clipped together. The compact Plus
  menu instead uses Kebab's tinted glass with an opaque Reduce Transparency
  fallback. Reminder choices place two single-line labels in a narrow HStack.
  Byline names still cap at two lines at accessibility sizes.

## Design lock

Kebab's neutral writing canvas and existing compact Plus material are the
primary reference. The Robinhood and Search screenshots mentioned in the
brief were not included in the attachment directory. Their written direction
and Kebab's own styling define the target. Refero's Dropbox action sheet,
Any Distance retrieval sheet, Calm Search, and Duolingo transient feedback
provide bounded pattern references. The Build 117 iA Writer style and Linear
contextual reminder flow still govern type and navigation. Published Emil
Kowalski gesture and animation guidance supplies finger tracking, release
behavior, and separate animation transactions. No local Emil skill install was
available.

| Decision | Reference and rule |
| --- | --- |
| Shallower shared sheet with a glass face | Use the compact Plus material family with a 24-point continuous contour, 8-point existing gutter, a 72% elevated tint over system material, one 1-point inset hairline, a 14-point soft shadow and a 26% black scrim. The same contour clips the fill and stroke. Reduce Transparency is opaque. Keyboard travel changes position only. The [Dropbox sheet](https://refero.design/screens/69f7453f-eb9d-4288-a7c1-36ac0f2a54a1) informs bounded corners and short vertical actions. [Any Distance](https://refero.design/screens/d94d0b8a-45bb-40b4-ada6-c29ee58f8e2e) informs predictable body width. |
| One feedback capsule | Extend the Kebab “Link copied” geometry and timing to destructive feedback, using semantic color and a matching filled alert symbol. Layer the toast above the sheet without changing its measurement. [Transient feedback reference](https://refero.design/screens/2d8c0c03-227e-4777-9e97-4379f7982d48) |
| Retrieval shortcuts | Search keeps the field and result hierarchy. Put populated Random, Lists, Resurfaced and Photos/Media lenses first and keep recent activity on the landing. Adapt quick category access from [Calm](https://refero.design/screens/1ad499a4-8823-4601-b2b3-af2d560b709a) and recent-first hierarchy from [Any Distance](https://refero.design/screens/d94d0b8a-45bb-40b4-ada6-c29ee58f8e2e). |
| Stable reading and dismissal | Scope-owned feed expansion uses an immediate height change and a single glass collapse affordance. Detail always shows the full body. Keep the existing shared sheet presenter, drag tracking, spring release and Reduce Motion behavior. [Gesture guidance](https://github.com/emilkowalski/skills/blob/main/skills/gestures/SKILL.md) |
| Accessible wrap | Keep type sizes. At accessibility sizes stack reminder date beneath its label and let author names and timestamps wrap. Preserve single-line bylines at standard sizes. |


The first visual pass exposed a lazy-stack correction during expansion:
the collapse pill remained in place while the viewport drifted into older
rows. Build 118 now anchors the affected row during both height changes and
the native test checks the expanded row itself. After returning from Search
detail, Clear restores keyboard focus for the next query.

A direct native offset command was tested first. A repeat cold-launch test
caught it fighting the lazy scroll position, so the release path targets a
permanent feed header with SwiftUI's scroll reader instead.
