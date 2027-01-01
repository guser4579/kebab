# Search and vertical motion audit

## Baseline and reference

Start from the released 1.0 (144) record on `codex/sheets-search-144`
at `e85c9eaca18d1147908481334be646e426255c47`. Its signed runtime is
`9b36f0fbfc9d400a2b9dce01582b472f7cf055c7`. Use a separate worktree.

Read the [engineering guide](KEBAB-ENGINEERING-GUIDE.md), the
[component inventory](INFRASTRUCTURE-AUDIT.md), [motion rules](INFRASTRUCTURE-PLAN.md#motion-and-haptic-rules),
[decision ledger](MULTIPLAYER-DECISION-LEDGER.md),
[Retrieval PRD](/Users/seanforquer/Desktop/kebab-assets/Kebab-Retrieval-and-Search-PRD.md),
[Retrieval visual direction](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md),
[Build 140 smoothness audit](SMOOTHNESS-AUDIT.md) and Build 144
[audit](SHEETS-SEARCH-144-AUDIT.md) and [verification](SHEETS-SEARCH-144-VERIFICATION.md).
The repository and approved 143 Vault readback provide the working design
standards for this pass. The live private Vault contents were unavailable
in the authenticated App Store Connect session.

Build 144 owns the still frames, row typography, adaptable paper and ink,
white landing marks, measured optical alignment and sheet presentation.
The delivered reminder note in entry detail owns the vertical motion
reference. Bear and Readwise reinforce the separation of breathing room
and compact content. Dropbox's mobile Search shows independent facet
triggers. Their typography, colors and component geometry stay with their
own products.
[Bear reference](https://refero.design/styles/6fba537b-b43f-4312-92ef-e87f4f638033)
· [Readwise reference](https://refero.design/styles/9ac1d116-0743-490c-acae-0feb6c3d2785)
· [Dropbox mobile Search](https://refero.design/screens/8234e9c5-e717-4c01-968a-204c8b630ee1)

## Search findings

| Area | Root cause | Correction |
| --- | --- | --- |
| Collection shortcut and history | The spacing stack has 16pt above Random and between the two shortcuts, but its bottom touches the conditional history divider. The nominal compact row still has internal whitespace. | Measure from the row boundary and optical mark. Reserve the same 16pt stack spacing between the Collections row and the history divider. |
| Collection browser | Direct siblings inside a ScrollView let default inter-view spacing participate independently of the compact row and section separators. The first visible glyph is very close to the header border. | Give every parent and child one symmetric internal row inset. Use an explicit zero-spacing row stack and keep the group separators. Retain the child indent and 44pt target floor. |
| Facet controls | The chip passes an initial scroll anchor to a form containing every filter. Applying commits a snapshot of the entire form. | Use one shared sheet and a category-specific body. Commit only that category's fields into the current Search filters. Provide visible default choices and a date reset. Keep existing query evaluation, case options and authorization. |
| Lifecycle | MainAppView copies its selected feed collection into SearchWorkspace on every push. Entering Random also clears the current query and some facets, despite Random already reading the independent corpus. | A new workspace starts from the default authorized archive. Keep it suspended through sheets and child routes. Dispose it only on Search exit. Random and attachment browse read the authorized corpus independently. The existing Random shortcut from empty results returns to the landing screen on Back. An explicit collection navigation still opens the chosen feed. |

## Vertical motion findings

The reference is the X on the delivered private reminder note in entry
detail. The note is at the entry's resolved reading width and the replies
share its enclosing vertical stack. The synchronous dismiss intent uses
a 200ms ease-out. As the reminder leaves, the following content closes
the gap in the same transaction. Persistence happens asynchronously in
ReminderStore. The existing path lacks an explicit Reduce Motion check.

| Surface | Motion diagnosis and plan |
| --- | --- |
| Grouped Activity Center | The user action mutates expansion state and immediately inserts/removes child buttons. A stable group ID and flat row are already available. Use a clipped, height-only reveal in the existing group, preserving exact targets, disclosure state, separators, unread receipts and the scroll anchor. |
| Grouped Search matches | The same conditional insertion moves the toggler and divider in one layout update. Reuse the same reveal and keep the control reachable. |
| Delivered reminder and comparable contextual edits | Preserve the 200ms ease-out and stable width. Name the role in Style. Explicitly suppress animation for Reduce Motion and keep scheduled, delivered and acknowledged state authoritative. |
| Feed Show More and Show Less | Existing anchored transactions deliberately disable automatic offset compensation. The floating pill is separately governed by viewport visibility. Retain that specialized ownership and inspect plain and long-form expansion evidence before considering any changes to body layout. |
| Collection-specific content, reactions, media and sheets | Collection browser is a route and collection selectors use the contextual presenter. Reactions, previews, authorization, keyboard, Loading and reconciliation have their own established owners. Keep those transitions and apply inline reveal only to confirmed user intent. |
| Cross-screen guardrails | Native pushes/pops, sheets, keyboards, feed hydration, access loss, pending targets and independent network events remain outside the vertical reveal transaction. Avoid broad animations attached to a feed, NavigationStack, or observed data source. |

The component must measure its children at their final width and reveal
only the vertical extent. Adjacent content moves in one 200ms ease-out
transaction with a top anchor and no spring, scale, width animation or
delayed layout correction. Hidden controls leave hit testing and the
accessibility tree. A reduced-motion toggle resolves directly to the end
state. Keep user-initiated interruption and data revocation independent.

Record the durable role and reference in the design standards, engineering
component registry, decision ledger, verification runbook and AGENTS.md.
Native QA compares rendered reference, before and after motion, exercises
both known phone widths, modes and larger type, then gates the signed
TestFlight release on the exact archive and both group statuses.


## Findings from rendered verification

Build 144’s reminder reference moved the replies heading through
intermediate positions from about 389pt to 249pt. The Activity Center
accordion moved a following row approximately 250pt in one rendered
sample. The new disclosure clips to its animated height and unmounts
concealed controls at zero, after native accessibility exposed hidden
buttons in the first candidate.

The existing feed anchor stayed fixed on the long-entry replay. The
crossfade between capped and full text briefly painted full text over the
next row. Use the same height clip with the measured collapsed preview
as its minimum while retaining the feed’s offset policy and floating
controls. The delivered reminder uses the same clip to keep outgoing
text from overlapping the replies it makes room for.

Compact native verification found an unintended tall facet panel in an
early candidate. A flexible frame outside the measured scroll viewport
offered the full cap even when only three options were present, reducing
the tappable area above the sheet. Apply the cap to the measured viewport
itself so the shared presenter receives the correct resting height.



Verify the simulator’s actual Reduce Motion setting before comparing
recordings. A native Settings helper left it enabled after a reduced
motion run, producing the expected immediate transition during a
nominal standard-motion replay. The harness now verifies restoration.
The release retains the native 200ms transaction rather than a
separate frame clock.
