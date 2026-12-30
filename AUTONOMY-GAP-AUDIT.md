# Kebab autonomy-gap audit

Baseline `codex/infrastructure-133` at `a38085bfa740a1aa9548d4a28953c54faef39cc2`.
The Build 133 archive was signed from `1fa899471d70bdacca6c23e07c23a70dad7ec900`.
Sean reports completed physical-device verification for Build 133. Distribution is a
separate fact. The recorded TestFlight release is Build 132.

This audit records the Build 133 baseline. The [Build 134 audit](BUG-AUDIT.md)
updates the counter, hit-area and export contracts.

## Sources and reconciliation

| Source | Result |
| --- | --- |
| Repository doctrine and decisions | Read [The Foundation](kebab/FOUNDATION.md), [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md), [infrastructure inventory](INFRASTRUCTURE-AUDIT.md), [migration plan](INFRASTRUCTURE-PLAN.md), [Build 133 evidence](BUILD-133-INFRASTRUCTURE-VERIFICATION.md), and relevant [Activity](ACTIVITY-PREVIEWS-132-AUDIT.md), [reaction/reminder](REACTIONS-ACTIVITY-AUDIT.md) and [polish](POLISH-129-AUDIT.md) records. |
| Product Vault | Read Sean's Desktop [Decision Ledger](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Decision-Ledger.md), [Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md), [Habit Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Habit-and-Humane-Product-Design-Brief.md) and [Activity discovery](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/NOTIFICATION-CENTER-AND-SHARED-ENTRY-DISCOVERY.md). Exact Product Vault Index, Design Standards and Visual Polish Backlog were unavailable in the repository, Vault asset directories, project mirror and prior connected search. Record the gap when those sources matter to a decision. |
| Agent instructions | The project-mirror [AGENTS.md](/Users/seanforquer/.codex/.chatgpt-projects/g-p-69a08be724648191ab26ffe41b42a2ad/AGENTS.md) covers the Cursor workflow and declares synced references read-only. The baseline worktree and its ancestors had no repository AGENTS.md. Sean explicitly commissioned direct implementation for this pass. |
| Research | Reviewed the saved Emil [audit](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/References/emil-audit.md) and [design engineering](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/References/emil-design-eng.md) guidance, plus Refero's bundled motion, craft and visual-QA references. Live Refero tools were unavailable. Interruption, reduced alternatives, labels and observed rendering inform evidence requirements. The approved app supplies the visual target and existing timing. |

Historical ledger statements about private attachments and release staging
describe the initial slice. Later deployment records and server policies govern
eligible signed-media access. Generic notification copy describes the persisted
projection. Build 132 previews resolve current authorized text in memory. The
Technical Brief's broad reaction notification caution is qualified by Build 127:
another user's eligible reaction goes to the exact content author in app. Shared
collection membership remains outside the standalone-entry contract. The Build
133 verification record originally treated device verification as outstanding.
Sean's later report supersedes that status, without establishing a specific
spoken VoiceOver result. Code establishes what currently runs. A newer approved
decision establishes intent, including when code diverges and needs review.

## Current system inventory

| Area | Existing owners and intentional variants | Evidence or mechanical check |
| --- | --- | --- |
| Design tokens | `Style` and `Icon` own colors, Inter typography, timestamp roles, spacing, common hit areas, glyph sizes and motion roles. `PartialSheetSurface`, `ProfileRail`, `EntryBodyLayout` and media own local geometry. Photos, picker chrome and system sheets use their own rendering roles. | Build 133 contrast and render evidence, both themes and Accessibility Large. |
| Presentation | `PartialSheetPresenter`, shared surface and `DraggableSheet` own the single contextual slot and gestures. `StickyHeaderView`, `DetailHeaderBar`, `BackChevronButton` and `PopGestureEnabler` cover header and restoration variants. `ContextualSheetStatus` covers roster/attribution lookup. | `PartialSheetPresenterTests`, native sheet keyboard/drag, Activity Back/swipe and new Back metadata pilot. |
| Entry and composer | `EntryRowView`, `CommentRowView`, `FocusedThread`, `ThreadRail`, `EntryIdentity`, `ComposerView`, `ComposerDocumentEditor`, and `ComposerPhotoPreviews`. Compact and full-screen editors share draft staging. Posted galleries and source/link cards have different viewport and storage contracts. | Focused-thread and rail suites, actual feed scrolling and composer/attachment handoff. |
| Activity and feedback | `ActivityCenterStore`, `MultiplayerActivityView`, `ActivityReplyPreview`, `EntryReactionViews`, `TransientNotice` and `SuccessToast`. Grouped parents and exact children, chips, roster, accessible feedback and local/network recovery are distinct roles. | Grouped preview, receipt, access, reaction and reminder tests plus live fixture cases. |
| Canonical content | `Entry`, `EntryRepository`, `EntryMutationQueue`, `CollectionRepository`, `FeedStore`, `ResurfaceStore` and server checks. Author edit/delete, viewer hide, tombstones, shared revision and explicit collection filing. | One root per feed row, chronological keyset, stable order on receipt/reaction, mutation replay and per-user isolation. |
| Authorization, delivery and sync | `MultiplayerRepository`, SQL RLS/RPCs, `MultiplayerRealtimeInvalidator`, `LocalStore`, `SearchCorpusStore`, signed media and draft staging. Exact receipts, active membership, private reminders, access eviction and server-owned projection. | Strong negative contract checks using author, member, outsider and revoked viewer. Offline/relaunch, ID replay, former-member eviction and scoped Realtime evidence. |
| Search, attachments and export | `SearchEngine`, `SearchWorkspace`, `SearchCorpusStore`, `EntryMarkdownExport`, `AttachmentStorage`, `EntryImageStripView`, `SourceCardView`, `LinkCardView`, and `XEnrichmentQueue`. Owner export requires a fresh authorized read. Private URLs are excluded. | Search corpus authorization and cursor rules, gallery assertions, safe export, system Share, copy and offline retry. |
| Verification and release | Shared app scheme, separate native probe scheme, loopback Supabase/Mailpit fixtures, scoped hosted contracts, result bundles and manually indexed videos, signatures and Apple receipts. | App results, recorded simulator interactions, signature checks and per-group App Store Connect status are separate evidence. |

## Prioritized gaps

| Priority and gap | Current state and cost | Change and affected owners | Risk and verification |
| --- | --- | --- | --- |
| P0 · A1 · Discoverable authority | Historical audits, the Desktop Vault and implementation disagree on status or omit later changes. The repo has no task entry point. Agents must reconstruct precedence. | Add root agent guidance and a current owner registry. Reconcile the ledger, keep dated history, name missing sources and record the owner and change provenance. | Low, documentation only. Check links and reconcile against code and Build 133 evidence. |
| P0 · A2 · Semantic and approval boundaries | Domain invariants exist across SQL, Swift and briefs. Changes can accidentally outrun their intended authorization or affect counters and notifications. | Index invariants, negative cases and decision triggers beside their code/test owners. Cover CRUD/collections, order, receipts, reaction eligibility, reminders, invites, Realtime, cache, Search, media and export. | Low for documentation. Any later behavior change is high-risk and needs explicit authority and the relevant server/client cases. |
| P1 · A3 · Discover-to-implement handoff | Source review and rejection reasons depend on each prompt. Evidence is sometimes mistaken for approval. | Use one short decision record with affected contract, alternatives, acceptance and verification. Apply the same protocol to maintenance. | Low. A pilot record should let an agent reproduce discovery, scope and check results. |
| P1 · A4 · Native evidence provenance | Build 133 shell and screenshot helpers live outside the repo. Tests return useful artifacts, but visual evidence is manually matched to outcomes, device and source. | Extend `kebab/verification` with a scenario runner and evidence report. Save actual selected results, named screenshot requirements, device and source. Keep the official Xcode bundles and disclose failures and skips. | Low, tooling only. Run an existing real scenario and intentionally request a missing artifact to exercise failure. |
| P1 · A5 · Accessibility metadata coverage | The shared Back primitive has an explicit label. Common Activity routes assert navigation but lack a paired labeled-control and render evidence check in both themes. | Pilot XCTest assertions within existing light and dark Activity cases. Verify one enabled Back button, approved position and actual return, with named screenshots. | Low, tests only. Check light large-phone swipe restoration and dark Accessibility Large tap, alongside the exact-target receipts. |
| P1 · A6 · Release provenance | Signed source, documentation head, local artifacts and TestFlight status have separate lifecycles. A green archive or owner verification can be mistaken for distribution. | Add a runbook for the app scheme, fixture inputs, archive/signature, explicit upload authorization and group-level evidence. Tie results to source and separately record physical evidence. | Low, documentation/tooling. Compare source/runtime diff, signature and release record. No build increment for workflow-only work. |
| P2 · A7 · Variant boundaries | Some local chrome, system modal, compact header and message states have valid differences. Labels, touch footprints and rendering assumptions can drift. | Document variants and region owners. Require evidence before normalizing `DetailHeaderBar`, composer, sheets, media, reaction pills, status rows or floating affordances. | Medium/high if consolidated. Wide/narrow, XL accessibility, keyboard, dark, reduce motion and interruption. Current geometry avoids further changes. |
| P2 · A8 · Predictable fixtures and repeatability | Legacy device names and ports are embedded in tests, local sessions can age out, older result paths can point to the wrong source, and real Realtime coverage requires a supported environment. | Document fixture choices and cold-start criteria. Keep explicit test selection and a versioned report schema. Consider bench/CI automation after reproducibility is demonstrated. | Medium for unattended infrastructure. Serial fallback where shared services contend. Preserve raw failure evidence and independent reruns. |
| P2 · A9 · Scroll-to-top new-entry counter | Intermittent mismatch remains reported. The event set, scope and reset meaning have open product questions. | Track against the later bug audit. Establish deterministic scenarios only after the intended meaning is explicit. Relevant owners are `FeedStore`, `ScopeFeedView` and `InvertedFeedScrollView`. | High for behavior change. Observe held arrivals, creation versus existing-root movement, scope switches and live-edge settlement. |
| P2 · A10 · Wider behavioral decisions | Cross-device feedback, stale/error retention, expanded touch targets and import have incomplete policies. | Keep the established policy per surface. Revisit with Sean and named acceptance before widening a reusable contract. | High if user perception, access or data portability changes. Require permissions, cold/offline, cancellation and native checks. |

## Readiness

Kebab can autonomously inventory affected code, follow established design and
state contracts, implement scoped maintenance, run deterministic fixtures,
capture native evidence and prepare a release candidate. It can already
start a comprehensive bug **audit** after this pilot, using a frozen baseline
and classifying findings against the existing invariants. An audit remains
distinct from authorizing fixes that change product meaning.

Automation can report native state and artifacts. Codex still judges visual
quality, timing, reproduction, and source conflicts. Sean owns unsettled
product, privacy, backend, major navigation/design and external AI decisions.
Device verification for Build 133 was reported complete. Spoken accessibility
coverage should be recorded explicitly whenever it is measured. See the
[implementation plan](AUTONOMY-IMPLEMENTATION-PLAN.md).
