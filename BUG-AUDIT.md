# Kebab app-wide bug and consistency audit

The audit starts from clean `codex/autonomy-foundation` at
`1a421546dd4ec34d23fff4df3bfe78f54a4c9350`. Build 133 was signed from
`1fa899471d70bdacca6c23e07c23a70dad7ec900`. Sean confirmed its
physical-device verification. Build 134 is the corrective runtime candidate.

## Sources and scope

The audit uses the [engineering guide and contract registry](KEBAB-ENGINEERING-GUIDE.md),
[Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md), [repository guidance](AGENTS.md),
[Infrastructure Audit](INFRASTRUCTURE-AUDIT.md), [Infrastructure Plan](INFRASTRUCTURE-PLAN.md),
[Autonomy Gap Audit](AUTONOMY-GAP-AUDIT.md), [Autonomy Implementation Plan](AUTONOMY-IMPLEMENTATION-PLAN.md)
and the Build 133 evidence. The Desktop [Habit Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Habit-and-Humane-Product-Design-Brief.md),
[Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md)
and [Decision Ledger](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Decision-Ledger.md)
describe product intent. This brief settles the counter meaning and effective
hit targets. It supersedes earlier notes that list them as open decisions.

The separately named Product Vault Index, Design Standards and Visual Polish
Backlog were unavailable in the checked repository, Vault asset directories
and project mirror. Build 133 and the existing primitives served as the
visual reference. The fixes did not require external design comparison.
Hosted checks used tagged synthetic accounts. There are no schema, policy
or provider configuration changes in this pass.

## Confirmed findings

| ID and severity | Reproduction, expected and observed | Root cause and corrective contract | Regression and evidence |
| --- | --- | --- | --- |
| F01 · P1 · New-entry counter | Scroll into history. Have two collaborators add a reply and nested reply on a shared root. Compare a real new root arriving above the anchor. Existing activity should keep one canonical root and leave the counter clear. The baseline counted an existing staged move. Membership reconciliation could also look like a create. | The buffer served both chronology and badge accounting. Track eligible new IDs separately, tie their creation to the current off-edge interval and visible anchor, skip known or authorized-existing rows and history backfill, and retain the outbox's single-count behavior. Prune discarded held sends. | Baseline reproduced a count of one for a moved root. Deterministic tests cover repeated snapshots, older accepted items, authorization reconciliation, below-anchor arrivals, deletes and outbox confirmation. Native tests cover a shared move and a new remote arrival. [Baseline log](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/baseline-counter.log) · [Verification](BUG-AUDIT-VERIFICATION.md). No approval needed. |
| F02 · P1 · Optimistic deletion and stale placement | While away, stage a move for an existing root. Delete the root, then return to the live edge. Both displayed and staged copies should disappear. The baseline left the buffered copy eligible to reappear. | Removal deleted the first copy only. Remove both together and restore their distinct positions only when intervening authorization still permits the snapshot. Continue using server-authorized tombstones where the thread requires them. | Baseline reproduced lookup and live-edge reappearance. Added tests for both copies and a denied rollback after intervening removal. [Baseline log](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/baseline-counter.log). No approval needed. |
| F03 · P1 · Timestamp and chronological order | Create a root through the local backend and view it from the phone. It should be current in every time zone. A newly created entry returned with a numeric offset appeared five hours old, and the counter discarded it. Two instants in the repeated fall-back hour can also sort incorrectly as text. | The installed database decoder treated local timestamp components as UTC. Use offset-aware database decoding and explicit UTC writes. Compare parsed feed instants while forwarding the verbatim server keyset. Preserve legacy zone-free UTC reads and cache keys. | Tests cover UTC, numeric offsets, fractional seconds, legacy input, the repeated hour and adjacent microseconds. The native counter fixture uses actual numeric offsets. [Initial native run](/Users/seanforquer/Documents/Codex/Kebab-Bug-Audit-134-Evidence/Counter/evidence.json) · [Verification](BUG-AUDIT-VERIFICATION.md). No approval needed. |
| F04 · P2 · Compact touch targets | Inspect compact Back, the icon-only jump, short collection tabs, Search refinements and emoji Clear. Their effective targets should be at least 44 × 44 points. Several registered smaller dimensions. Adjacent header controls could overlap. | Keep glyph or capsule geometry with separate hit frames. Widen compact Back's button inside its existing slot, expand the jump hit region, give short tabs and refinements a minimum width, and give emoji Clear the existing action size. Space the bell and Search targets apart. | Native Back dimensions, label and navigation on both profiles, jump hit dimensions, collection selection, Search and picker scenarios. [Verification](BUG-AUDIT-VERIFICATION.md). No new visual decision required. |
| F05 · P2 · Reminder regression repeatability | Schedule a synthetic orphan and request refresh after configuring the test account. The assertion should run after startup and explicit reconciliation complete. Earlier Debug runs sometimes reached the assertion while startup was superseding its refresh. | The harness raced asynchronous configuration. Expose its existing task to the regression test and await it before the explicit orphan scenario. Scheduling and delivery retain their behavior. | Full suite and orphan-cancellation regression. [Prior rerun record](AUTONOMY-PILOT-VERIFICATION.md) · [Verification](BUG-AUDIT-VERIFICATION.md). No product approval needed. |

Totals are **P0 0, P1 3, P2 2, P3 0** confirmed findings. F01–F04 are
runtime defects and F05 is a verification defect. The
[decision log](BUG-AUDIT-DECISIONS.md) distinguishes unsettled behavior from
these findings.

## Coverage and boundaries

| Area | Review and scenario |
| --- | --- |
| Feed and entries | Traced warm/cold cache, refresh, keyset history, jump, scroll anchor, own sends and edits, delete/hide, collection reconciliation and access changes. The scenario matrix distinguishes historical loading, movement of an existing root, and genuinely new content. |
| Shared entries and access | Reviewed invite create/copy/delivery, preview, accept/defer and reuse, revocation/surrender, RLS projections, tombstones, membership, signed media, roster and exact receipt isolation. Hosted contracts and local fixture tests use separate test users. |
| Activity Center | Reviewed first load, refresh, retry, entry context versus child preview, unread controls, reminders, invitations, stale-row withdrawal and exact navigation. Native evidence distinguishes grouped previews, Back/swipe and independent receipts. |
| Reactions, reminders and comments | Reviewed author eligibility, deduplication, delivery and reminder cancellation, private occurrence state, reply receipt visibility and nesting. The suite checks that reaction writes preserve feed order and self actions produce no unread activity. |
| Composer and content | Reviewed compact and full-screen layout, keyboard, paste, link scanning, upload/signing, photo and file staging, draft cancellation, send/retry, voice permissions, and owner-authorized Markdown/Send to AI. Physical microphone audio was outside this simulator run. |
| Search and browsing | Reviewed corpus scope and expiry, token/snippet ordering, collection filters, Recent, Explore, navigation, cache and empty state. Native tests exercise archival content, query restoration, offline cache and the existing routes. Future retrieval opportunities are separate from bugs. |
| Shared UI, accessibility and reliability | Reviewed sheets, headers, motion/haptics ownership, icon and hit geometry, status/retry roles, theme tokens and image caching. Native evidence covers keyboard, small/large profiles and motion states. XCTest validates accessibility labels and bounds. Build 133 device verification is complete. |

The [verification record](BUG-AUDIT-VERIFICATION.md) gives actual outcomes,
gaps, fixtures, release and evidence. Source review is separate from a
completed native scenario or a performance measurement.
