# Vertical reveal and conceal

This is Kebab’s standing design contract for inline vertical transitions.
It applies to every new or changed inline disclosure, expansion, collapse,
and contextual insertion or removal.

## Canonical reference

Dismiss a delivered reminder note with the X in entry detail. The entry
body and reading width hold still. The replies close the space above
them in one continuous movement. The note’s dismissal is committed when
tapped, and persistence continues in the reminder store.

The reference lives in [EntryDetailView](kebab/kebab/EntryDetailView.swift)
and [ReminderNoteBannerView](kebab/kebab/ReminderAffordanceView.swift).
[Style.Animation.verticalReveal](kebab/kebab/Style.swift) owns the **200ms
native ease-out** transaction for both directions. It disables automatic
scroll-offset correction during layout. Reduce Motion applies the same
state change immediately with no height animation or added fade.

## Component contract

- Use [VerticalReveal](kebab/kebab/VerticalReveal.swift) for an inline
  disclosure with stable content, such as an Activity Center group or
  additional Search matches. Keep the surrounding row and controls on
  their stable identities. Its layout measures the content at the resolved
  column width with an unconstrained vertical proposal. It consumes only
  the revealed height and clips at that edge while retaining the final
  layout of the children.
- Drive the component from the deliberate toggle. It owns the single
  layout transaction. When the same presentation flag can change during
  hydration or synchronization, pass the user-intent trigger so those
  updates apply directly. Neighboring rows follow the same moving edge. Preserve the initiating control, scroll
  anchor, available width, line breaks and alignment. Rapid reversal
  should continue from the current presentation.
- A concealed control leaves touch and accessibility traversal. Preserve
  the disclosure’s label, state, and exact destination. Keyboard focus,
  notification acknowledgement, persistence, and authorization remain with
  their existing owners. Removed or unauthorized content disappears with
  the authoritative state change, independent of any motion completion.
- Preserve specialized owners when the interaction needs them. The feed
  keeps its anchored Show More/Show Less state and floating controls.
  For measured text previews, the same layout clips the full content
  between its collapsed line cap and natural height. Keep the rendered
  truncated preview in the settled collapsed state. Native navigation, contextual sheet slides, keyboard response,
  media, and system transitions retain their own roles. Record the
  reference comparison when changing any specialized vertical reveal.
- Scope the transaction to the user’s change. Hydration, empty/error
  states, reconciliation and access changes keep their regular handling.
  Use stable geometry for asynchronous content. Keep haptic policy
  independent of the reveal.

## Visual acceptance before release

For every new or changed vertical transition, record the running iOS
reference and the proposed action or use an equivalent verified recording
of the reference. Inspect both directions, a quick reversal, the settled
frames, and the Reduce Motion counterpart at relevant widths and text
sizes. Compare the trigger, the exposed edge, and the first nearby row
or control that moves. Confirm predictable spoken and touch order where
the platform and device allow.

The revealed content must keep one reading width and its final line
breaks. The surrounding rows must move together without a first-frame
jump, delayed correction, spring, overshoot, scaling or overlapping
motion. An accessibility label or a passing XCTest is only part of
acceptance. Retain the rendered evidence and report the verification
limits in the release record.

[Engineering component registry](KEBAB-ENGINEERING-GUIDE.md#ui-and-motion-registry)
· [Native verification runbook](kebab/verification/README.md)
