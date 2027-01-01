# Bottom sheets and Search · implementation audit

## Integrated baseline

The clean remote `codex/first-experience-refinement` at
`556f51b907255d3511b2858b6dab5433b015bea6` contains the published Retrieval 141
record `26a3a34` as an ancestor. Its runtime matches signed Build 143 source
`31520de7fa388281bd0a85642d983494dca37d64`. Started an independent worktree
from the integrated commit. The older branches and the main worktree, which
has local untracked files, are retained.

Reviewed the [Kebab engineering rules](KEBAB-ENGINEERING-GUIDE.md), [motion and haptics](INFRASTRUCTURE-PLAN.md#motion-and-haptic-rules),
[decision ledger](MULTIPLAYER-DECISION-LEDGER.md), [Retrieval PRD](/Users/seanforquer/Desktop/kebab-assets/Kebab-Retrieval-and-Search-PRD.md),
[Retrieval visual direction](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md), [First Experience direction](FIRST-EXPERIENCE-VISUAL-DIRECTION.md),
[143 decisions](FIRST-EXPERIENCE-REFINEMENT.md) and [143 release evidence](FIRST-EXPERIENCE-REFINEMENT-VERIFICATION.md).
The direct Design and Interaction Standards link required a separate ChatGPT
sign-in. This pass uses the prior verified readback, the 143 amendments
and the repository design and motion owners.
[Canonical Vault reference](/Users/seanforquer/Documents/Codex/Kebab-First-Experience-Evidence/Research/Vault.md)

## Presentation diagnosis

Share's owned-content scroll view proposes an unlimited height until its
scroll content publishes a measurement. The common presenter accepts the
first positive outer height after keyboard and window checks. That can
capture the full-height proposal before the compact content is measured.
It then constrains the layout with that height during the entrance,
releases it at completion and makes the sheet shrink. The outer
translation also derives its hidden distance from geometry that is live
during the transition. The prior 143 capture establishes the compact
final state. The before/after replay measures the path into it.

| Route family | Layout and preservation |
| --- | --- |
| Share, profile offer, email and copy confirmation | Same compact menu and invitation continuation. Use an intrinsic scrolling viewport with explicit readiness. Keep the editor mounted when the keyboard changes and when inputs resize. |
| Entry/comment actions, collection actions, subcollection and filing selectors, delete and reminder-launch menus | One content-fit shell with a scrolling fallback. Keep each route's existing height, drag region, and dismissal actions. |
| Reminder editor, emoji picker, attribution, roster, profile-photo actions and Search filters | Existing explicit bounds, forms and loading state. Capture the measured entrance shape before moving it and allow these controls to continue their established resize behavior after the entrance. |
| System legal, Photos, camera, share/export and media viewer | Keep system or full-screen presentation semantics. These surfaces use distinct platform transitions and have no contextual entrance haptic. |

The shared entrance will keep the panel invisible until its intrinsic
viewport, window and keyboard geometry settle. It will slide one measured
surface at fixed height and use the existing Reduce Motion, Material,
contour, 8pt gutter, one haptic, drag, scrim and dismissal paths.
Native replay reproduced the tall first frame and validated the corrected
motion. It also exposed an accessibility merge where the sheet's Escape
action gave the filter footer an activation frame spanning the whole
panel. The common host now gives Escape its own containing element.
[Frame measurements and QA](SHEETS-SEARCH-144-VERIFICATION.md)

## Search reference lock

Build 143 supplies the typography, adaptive paper/ink surface, flat rows and
native content navigation. The supplied optical measurements and SVGs
are authoritative. Slack's filter-row pattern in the brief supplies the
one-line sequence of focused controls; the original screenshot was not
available in the current attachment. The connected Dropbox screen supplies
a compact preview and source hierarchy. Bear and Readwise reinforce a
quiet canvas and restrained mark emphasis. The proposed chip row keeps
Kebab's neutral surface, selected foreground, caption typography and
single shared sheet. The archive rows reserve square previews and use real
source text. Decorative artwork, brand colors and redundant controls are
outside the design direction.
[Dropbox mobile search](https://refero.design/screens/8234e9c5-e717-4c01-968a-204c8b630ee1)
· [Bear](https://bear.app) · [Readwise](https://readwise.io)

| Decision | Owner and verification |
| --- | --- |
| One collection glyph and one Search shuffle | Import the supplied SVG using the existing catalog. The existing `folder-01` is already byte-identical to the approved file. Replace old alternatives and validate the asset and references. Keep white glyphs legible on the two landing shortcuts. |
| Exact header and rows | Use a fixed-width visible chevron inside the standard hit target. Derive the field start from its edge and the specified 24pt gap. Use 16pt outer optical gutters and an even 16pt gap above and after Random. Include the three recent-content destinations before Random, plus the Divider and real history. |
| Progressive filters | Horizontal, independently scrolling chips show actual state. Existing selectors, scope, filters, apply/clear behavior and result navigation remain the data owners. Keep the chip scroll and the result anchor. |
| Compressed recents | Sort authorized content by time and canonical ID, one row per matching entry or reply. Reuse signed photo previews, safe favicons and file-kind glyphs. Reserve dimensions while loading. Preview taps open the normal image pager and row taps use canonical exact detail. |
| Neighbor paging | Keep an ordered list of IDs and one destination with normal content and per-entry drafts. A directional horizontal pan yields to the screen edge, media sliders, zoom and composer. Give assistive technology named Previous/Next actions. Stay on the displayed item through preflight and check the current account and authorization for every candidate. Back retains the same originating list and anchor. |

Recent attachments use the same authorized local corpus, which preserves
the owned personal offline projection and clears withdrawn shared content.
The change needs no schema, RPC, storage policy or other hosted changes.
Gate distribution on frame inspection, two native simulator sizes, Debug
and Release suites, and the signed artifact's exact TestFlight group status.
