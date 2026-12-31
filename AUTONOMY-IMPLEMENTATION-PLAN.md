# Kebab autonomy implementation plan

The [audit](AUTONOMY-GAP-AUDIT.md) records the baseline, conflicts and risk for
each change. The current run starts from clean `codex/infrastructure-133`.

## Order and scope

| Order | Deliverable | Acceptance |
| --- | --- | --- |
| 1 | Commit the read-only audit and this plan. | Sources, conflicts, reusable inventory, missing rules, decisions and testable invariants are named before production or test edits. |
| 2 | Add discoverable repository instructions, an engineering owner registry, and a reusable discovery and release workflow. | A future author can find the authority for a token or domain contract and identify the needed approval and test by following the root entry point. Historical evidence stays dated. |
| 3 | Add reproducible native evidence handling in the existing verification directory. | One command records the selected XCTest scenarios on a specified simulator, keeps raw logs and result bundles, exports screenshots, and reports device and exact test results. A required missing screenshot or a failed/skipped selected test makes the evidence check fail. It makes no claim about observed visual quality. |
| 4 | Pilot shared Back evidence in light Activity detail and dark Accessibility Large Activity. | Keep the existing 24 × 44 leading-column contract. Assert one enabled, hittable, labeled Back control. Keep exact reply and restored scroll checks. Produce and inspect named captures and recordings. |
| 5 | Verify, update the ledger and push. | Run both app suites and all requested native categories. Link durable evidence, record reported physical status, and verify whether any app source differs from the signed baseline. Build an archive and use the applicable TestFlight approval only if runtime changes require it. |

## Autonomous feature loop

1. Establish the clean branch, product owner decision, app version, tested
   source and prior distribution status. Read relevant Vault documents, the
   repository design/domain owners and dated release evidence. Record
   unavailable sources and conflicts.
2. State the user job and scope. Reuse the existing visual target. Research a
   genuine design uncertainty with appropriate Refero or primary references
   and approved Emil material. Cite the actionable finding and document
   rejected alternatives. Inspiration supplies evidence for a choice.
3. Set acceptance before implementation. Name testable invariants, component
   owners, normal/edge states and required evidence. Check which decisions
   require Sean. Continue independent work while an external decision is open.
4. Extend the smallest existing surface. Keep verification fixtures distinct
   from production data. Preserve current migration and release boundaries.
5. Run the relevant unit, native, accessibility, authorization, offline and
   release checks. Inspect screenshots and interaction recordings as needed.
   Save the exact source, device, status and limitations with each artifact.
6. Update the relevant owner/decision docs, preserve historical evidence, and
   independently check source, artifacts, authorized TestFlight groups and
   clean upstream state. Record device verification separately.

## Pilot decision and acceptance

The existing shared Back control is already approved and shipped. Its
accessibility label, footprint, geometry and navigation behavior become
native regression evidence. The visual target is Build 133 Activity and
thread captures. Use the existing `BackChevronButton`, `DetailHeaderBar`,
shared Activity fixtures, and XCTest methods. Reuse the light swipe
restoration and dark grouped preview scenarios. Capture the light exact
target before swiping, capture dark Activity with the enabled Back control,
and confirm that tapping Back returns to the feed. Preserve offline and
authorization states as already defined.

The rejected alternatives are another Back primitive, a broad snapshot matrix,
new runtime accessibility geometry, and publishing a build just to carry
verification tooling. The attachment-driven pilot includes native labels and
hit testing. Spoken VoiceOver is distinct evidence. Inspect both rendered
headers and verify the expected artifact names mechanically. Save actual
test outcomes and the signed production source separately from the pilot
verification commit.

## Decisions for Sean

This list records the decisions open during Build 133 foundation work.
The [Build 134 audit](BUG-AUDIT.md) records the subsequently settled counter,
minimum effective touch area, and export scope.

- Meaning, scope and reset behavior of the new-entry counter, including whether
  activity on an existing root should count.
- Which compact Back and floating hit footprints should widen and how that
  affects reading width, adjacent controls and edge gestures.
- How long stale data remains visible after a failed read and when explicit
  retry is appropriate across feeds, Activity, Search and media.
- Markdown round-trip, import conflicts, portable media and export ownership.
- New notification meaning, cross-device feedback and accessibility announcements.
- Any semantic, authorization/privacy, backend migration, major navigation,
  unsupported visual redesign, feed ordering or external/server AI change.

Production behavior for these areas follows the current approved implementation.
Readiness for an app-wide audit does not settle these decisions.

## Hydration and motion acceptance

Trace the first usable frame, the snapshot that provided it, and every later
change in row geometry before proposing a fix. Use the current signed app as
the visual baseline. Exercise warm, cacheless, offline and revoked paths under
small-screen, larger-text and Reduce Motion layouts. Save native recordings and
numeric displacement next to the functional results. Report visible frame time
and accessibility readiness separately. Use synthetic fixtures and log stage,
duration and count without private content or identifiers. Recheck account
boundaries and active scroll anchors before signing a release.
[Smoothness audit](SMOOTHNESS-AUDIT.md)
