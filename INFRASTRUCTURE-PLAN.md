# Kebab infrastructure foundation plan

The signed Build 132 app supplies the visual and interaction reference.
See the [audit and component inventory](INFRASTRUCTURE-AUDIT.md) for
the findings, risk, and test requirements.

## Prioritized migration

| Order | Scope | Acceptance |
| --- | --- | --- |
| 1 | Centralize existing Activity color roles, standard page top offset, and the three existing back-chevron footprints. | Same foregrounds, coordinates, sizes and screen navigation. Auth/settings/feedback/account back controls have the explicit Back label. |
| 2 | Reuse visual loading, empty and retry for roster and reaction attribution. Centralize contextual sheet presentation motion/haptics and reaction mutation motion. | Protected lookup still works. One sheet and one entrance trigger. Same Reduce Motion and gesture behavior. |
| 3 | Define the exact shared reply target for preview matching, comment exposure and receipt lookup. Consolidate optimistic suppression. | Same per-viewer reads, exact root and reply checks, grouped previews, visual hold, retry and revocation. |
| 4 | Bind shared-activity native fixtures to their ports and account namespaces. Decode synthetic receipt rows and use the current polling approach. | Existing fixture defaults and test coverage remain reproducible. Report signed source and evidence independently. |
| Later | Audit the intermittent scroll-to-top counter, broader hit targets, remaining local motion, cross-screen status, and import/export boundaries. | Resolve the product and visual decisions first. |

## Motion and haptic rules

- PartialSheetPresenter owns the entrance and exit. DraggableSheetModifier
  owns finger-driven translation and cancelled return. Retain 250 ms
  ease-in-out for standard presentation, 120 ms reduced opacity, and the
  existing 300 ms return spring. The foreground sheet owns the keyboard
  response and keeps the established composer geometry behind it.
- The measured contextual-sheet entrance sequence owns one soft 0.80 impact.
  UIKit/SwiftUI defer delivery to iOS settings. Resize, keyboard, re-render,
  drag, cancellation and dismissal produce no extra sheet impact. The
  existing auth and resurface feedback retain their independent roles.
- Inline disclosure uses the permanent [vertical reveal and conceal standard](VERTICAL-MOTION-STANDARD.md).
  Compare motion with dismissing the delivered reminder note in entry
  detail. One 200ms ease-out changes the visible height at stable width.
  Reduce Motion applies the end state directly.
- Style.Animation holds role-based values. Feed expansion preserves the
  anchored scroll transaction. Actual viewport exposure controls Show Less
  and reply acknowledgement, with independent visual hold for the reply
  dot. Reaction counter/toggle motion remains short and uses Reduce Motion.
- Native navigation owns push, pop and interactive swipe-back. The composer
  and Show Less are separate floating surfaces over the full feed. Collection
  tabs reuse their current scroll visibility management. Toasts support visual
  and spoken feedback with existing interruption and duration.
- New motion should document its reduced counterpart, interruption and state
  timing. Keyboard layout, load truth and durable state stay independent of
  animation completion.

## Decisions requiring human approval

This table records the open decisions at the start of Build 133. The
[Build 134 audit brief and decision record](BUG-AUDIT.md) settle the
new-entry counter, minimum hit area and current Markdown/export scope.

| Later decision | Reason |
| --- | --- |
| Scroll-to-top count semantics | Decide whether a moved existing root belongs alongside newly created entries, when the count resets, and whether it is scope-specific before repairing the intermittent counter. |
| Header and floating action hit geometry | Expanding a 24-point compact back slot or a 36-point floating surface can alter adjacent controls and line length. Choose which families can accommodate 44 points. |
| Stale, empty and retry policy across surfaces | Pick how much stale content to retain offline and when recovery should be explicit in feed, inbox, Search, media and sharing. |
| Markdown import and larger export scope | Decide round-trip guarantees, conflicts, collection structure, ownership and which attachments may leave the device. |
| New cross-device notification or feedback behavior | Decide notification preferences, automation, and spoken announcements before introducing delivery or movement. |
| Wider token, typography and geometry migration | Confirm unavailable governing design sources and require small/large device evidence before changing approved variants. |

## Verification and release gates

Run complete Debug and Release suites. On isolated native simulator
fixtures verify light/dark, Accessibility Large, Reduce Motion, keyboard,
interactive sheet dismissal, chronology and resurface, Activity navigation
and synchronized reads, offline relaunch, collection children, rich editing,
Markdown and Send to AI. Review rendered evidence against Build 132.
Accessibility metadata, spoken VoiceOver and physical feedback are
separate results.

Run the existing local contracts and hosted multi-account auth contract
with synthetic cleanup. Keep the hosted schema and configuration fixed.
Archive and validate the signed Release candidate. Record the verified
application commit, tests, visual evidence, remaining decisions and physical
limitations. The signed candidate is local unless distribution is requested.
