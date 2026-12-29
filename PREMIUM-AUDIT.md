# Kebab Premium Audit

Baseline `ca30facc1a3b9f721921ffb3116af376e9d1371d`, Build 116. Native SwiftUI and embedded UIKit editors on iOS 26.2 and newer.

Kebab helps people return to their own thinking. The feed is a chronological notebook with a clear path back to context. Sharing, reminders, and activity support that path. Editing and capture keep the user's work present, including during synchronization or failure.

## Sources and reference lock

Read the local Habit and Humane Product Design Brief and Multiplayer Technical Brief, Desktop Engineering Handoff, and the repository's audit queue, composer history, multiplayer notes, and Build 116 captures. The handoff includes the initial iOS 1.0 audit in Appendix A. The standalone Visual Polish Backlog was unavailable in the local vault locations and connected Drive search. Current release decisions govern where the older technical brief describes a superseded invitation contract.

Refero research began with three styles searches, then reviewed four full styles, five native screens, and two flows. The dominant direction is iA Writer's quiet reading hierarchy, adapted to Kebab's existing colors and typography. A readable body leads. Metadata stays visible and secondary. Controls cluster around the action they serve. Color describes a state or available action. Thread, activity, editing, and recovery share the same materials and type hierarchy. [iA Writer style](https://refero.design/styles/4e0fa3a8-dfaf-404b-aa39-a828e3fc74af)

| Decision | Reference and application |
| --- | --- |
| Keep the neutral canvas, Inter reading and UI roles, and JetBrains Mono wordmark | iA Writer emphasizes an undistracted reading surface and matching day/night hierarchy. Kebab keeps its own type and warm neutrals. [iA Writer](https://refero.design/styles/4e0fa3a8-dfaf-404b-aa39-a828e3fc74af) |
| Keep formatting close to editing and attachment state close to the photo | Retain the existing toolbar, picker, draft, and gallery geometry. Borrow Bear's separation between paper and tools, and Voicenotes' return to the same note. The system does not adopt their branding, tool arrangement, or stacked menus. [Bear style](https://refero.design/styles/6fba537b-b43f-4312-92ef-e87f4f638033) · [Bear editor](https://refero.design/screens/743a01c7-1bfc-4831-a59a-b6112bebc1e5) · [Voicenotes attachment flow](https://refero.design/flows/14253/2737cbc5-1397-4de0-b8f7-24483cde8037) |
| Keep the inbox chronological and compact, with clear status and one return destination | Linear uses one unread cue and an inline timestamp, then returns to the source after a contextual action. Preserve the existing native Kebab navigation. Swipe-to-triage, labels, and issue-management mechanics are outside this pass. [Linear style](https://refero.design/styles/3affd07f-e21e-46a4-8aee-26accba689a6) · [Linear inbox](https://refero.design/screens/613f62a4-922b-4b83-8701-d41977254a69) · [Linear reminder flow](https://refero.design/flows/6618/2366f358-56a1-42d1-a3ad-7548100ecf94) |
| Keep quiet, useful status near the affected content | Things uses one accent against a quiet base. Granola puts loading beside the content rather than obscuring the whole workspace. Structured and Superlist show how a keyboard and checklist can coexist, while their saturated task palettes and card hierarchy remain product-specific. [Things](https://refero.design/styles/6d2868f9-17f2-4011-87c6-fc3d60a7a307) · [Granola loading](https://refero.design/screens/94a37c20-cfff-4c16-b350-d33468d02f56) · [Structured](https://refero.design/screens/7bac8864-4bda-461e-b89d-03b9da846344) · [Superlist](https://refero.design/screens/c1f6b311-f14c-49a8-b492-7255ac63ad37) |
| Keep motion purposeful and interruptible | The published Emil Kowalski design-engineering, animation-audit, and gesture skill files served as craft references because local installed copies were unavailable. Frequent typing and navigation stay immediate. Presentations use established duration and direction, honor Reduce Motion, and clean up when their transition completes. [Design engineering](https://github.com/emilkowalski/skills/blob/main/skills/emil-design-eng/SKILL.md) · [Animation audit](https://github.com/emilkowalski/skills/blob/main/skills/improve-animations/AUDIT.md) · [Gestures](https://github.com/emilkowalski/skills/blob/main/skills/gestures/SKILL.md) |

## Build 116 system inventory

| Area | Existing system and audit observation |
| --- | --- |
| Typography and hierarchy | `Style.Typography` owns Inter regular 16-point body, 14-point metadata, medium 14-point selected chips, 16-point action labels and composer guidance, and 22/24-point empty/auth titles. JetBrains Mono NL bold is the wordmark. UIKit editors scale Inter using `UIFontMetrics`. Byline and Activity Center share `IdentityMetadata`; forced single lines can exhaust the author width at accessibility sizes. Some direct sizes are purposeful for formatted content. |
| Palette | Warm greige and near-black app backgrounds, white/lifted charcoal composer surfaces, strong primary ink, muted secondary, blue link/reminder, amber resurface, rose destructive and green success. Thin dividers are structural. Some UIKit colors duplicate SwiftUI values. Some disabled controls dim the label and fill together, and materials may expose variable pixels behind metadata. |
| Rhythm and alignment | Four-point spacing grid, 16-point entry inset, 8-point body-to-photo spacing, stable avatar and rail geometry, 24-point icon grid and generally 44-point hit areas. `EntryCardInsets` aligns galleries with the body and action glyph. Fixed media tiles intentionally reserve layout through loading. |
| Surfaces | Feed and threads use the app surface without row-level cards. Compact composer and controls use Liquid Glass, full-screen editors use an opaque background, and contextual sheets share Build 116's continuous, pixel-aligned perimeter. The lifted surface and fixed-bottom settings furniture have distinct roles. Gallery cards are 12-point rounded media crops. Large content in sheet headings is currently constrained to a 24-point frame. |
| Icons | Original template SVG assets supply core actions, most on a 24-point grid. System symbols cover familiar controls and OS conventions. Existing share, resurface, and comment glyphs are part of product language. Some visual glyphs are smaller than their hit areas by design. |
| Sheet and composer motion | `PartialSheetPresenter` serializes requests, one 250 ms transition and one interactive spring. The keyboard moves the panel while the underlying composer stays mounted. Compact options anchor to the capture control, and full-screen editors share a bottom-origin movement. Several sibling full-screen flows clear their payload via fixed 250 ms callbacks. |
| Navigation | Feed links and focused thread hops use native stack navigation. Activity Center owns a typed path and preserves the previous list on Back and swipe-back. Settings owns an existing drawer and nested route. Search scopes retain selection and history. Push notifications and invitation resolution target the canonical entry. |
| State language | Feed distinguishes loading, empty, stale cache, and retry. Search guards query provenance. Activity Center uses text for initial/load errors and currently asks users to pull to retry. Posted media reduces every outcome to an optional image, leaving failed viewer pages spinning. The photo draft already handles preparing, unavailable, remove, and retry. |
| Optimistic and offline state | Outbox uses owner-scoped IDs and durable drafts, bounded retry, revisions, and explicit pending/failed state. Shared checklist writes project local intent. Signed image delivery and caches use account or permission fences; an explicit UI retry should call the existing loader. Preserve these authorities. |
| Accessibility and keyboard | Existing identifiers, modal gating, 44-point targets, Dynamic Type, Reduce Motion sheet alternatives and keyboard safe-area separation are valuable baselines. Verify long names, centered sheet titles, media actions, accessible recovery, keyboard/picker round-trips, avatar fallbacks, and accessibility-type widths. Liquid Glass needs an opaque fallback when Reduce Transparency is on. |

## Baseline contrast

Ratios use sRGB relative luminance for solid colors. Treat 4.5:1 as the floor for ordinary text and 3:1 for an essential visual control indicator. Decorative separator ratios are recorded for context. Material and media cases need rendered inspection. [W3C text contrast](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum) · [W3C non-text contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)

| Role and backdrop | Light | Dark |
| --- | ---: | ---: |
| Secondary on app | 5.03 | 4.97 |
| Secondary on elevated | 5.58 | 4.58 |
| Link/reminder on app | 5.20 | 6.93 |
| Resurface count on app | 2.64 | 9.44 |
| Success content on success fill | 4.41 | 8.41 |
| Destructive on app | 5.01 | 6.60 |
| Decorative divider on app | 1.13 | 1.20 |

## Prioritized findings and implementation decisions

| Priority and kind | Evidence and affected code | Decision, benefit, and risk | Verification |
| --- | --- | --- | --- |
| P1 · Token/system | Amber count and green receipt miss the light-mode target. Dark metadata on elevated surfaces has little headroom. `Style.swift`, `EntryRootActionRow.swift`, `SuccessToast.swift`, `ReminderAffordanceView.swift`, composer and sheet controls. | Raise contrast by role. Derive UIKit and SwiftUI values from the same palette, define secondary/tertiary, elevated, disabled/selection, media, and scrim roles. Keep neutral hierarchy, blue action semantics, and structural divider weight. Low implementation risk, broad visual regression risk. | Resolve both UIKit appearances in tests, sample color pairs, compare rendered controls in light/dark and accessibility sizes. |
| P1 · Primitive | `JournalImage` exposes nil for loading, missing, transport failure, and denied access. `ImageViewerView` always spins on nil. | Make the shared viewer distinguish loading, unavailable, and retryable failure. Retry through existing signed delivery and cache policy. Preserve thumbnail size and avoid repeating spinners in the feed. Medium regression risk around URL identity and session changes. | Native slow and failed media, retry, permanent absence, viewer dismissal, and gallery position. |
| P1 · Reusable pattern | `MultiplayerActivityView` shares a string between loading/empty/failure. Previous rows can be overwritten by canceled or older refresh outcomes. Empty errors depend on a pull gesture. | Explicit state and accessible retry with the current feed kept on failure. Gate async adoption by refresh generation and account. Maintain inbox ordering, paths and read semantics. Medium concurrency risk. | Force delayed and failed local RPC responses; test retry and prior scroll position with Back/swipe. |
| P1 · Reusable pattern | `EntryRowActionsHost`, detail views and collection flows clear overlay payloads after 250 ms even if another transition started. Some full-screen routes animate under Reduce Motion. | Reuse established presentation motion and complete cleanup from the transition with current bindings. Keep existing gesture direction and base navigation. Medium timing risk for reopen and modal cancellation. | Representation tests, rapid reopen, draft preservation, swipe dismissal and Reduce Motion. |
| P1 · Primitive | `IdentityMetadata` and `EntryPartialSheet` use one-line constraints at accessibility sizes. Standard bylines already use the correct sizes. | Keep normal inline byline and let accessibility sizes use vertical hierarchy. Let the shared sheet heading and primary actions expand without changing corner geometry or controls. Low behavior risk, verify minimum-size keyboards. | Long names, Accessibility Large, voice labels, pixel perimeter and keyboard QA. |
| P2 · Screen-specific | `ImageViewerView` close is a 40-point glass control over arbitrary photos. Composer and previews have other image-overlay recipes. | Single high-contrast inverse media role, 44-point close target, preserve photo gestures. Low risk. | Bright and dark content, visible Close, failed-photo fallback. |
| Follow-up · Primitive | The dark iPhone SE recording at Accessibility Large shows truncated reminder preset labels and dates. The focused note field also uses the system's low-contrast placeholder. `ReminderSheetView.swift`. | Give the preset row a stacked accessibility layout and define a readable placeholder role. Recheck sheet height, keyboard clearance, and VoiceOver output. These controls retain their existing layout in Build 117. | [SE gesture recording frames](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/Visual/Review/Sheet-Drag-Sequence.png) |
| Deferred · Product-level | Product Vault describes notification cadence/reactions, richer retrieval and export, and cross-platform expansion. The existing release queue separately tracks physical-device/IME/profiling and deployment checks. | Leave product scope, backend, identity and idempotent contracts intact. Real-device latency, Switch Control/VoiceOver traversal, and outdoor/glass legibility are separate measurements. | Device and staging validation when hardware and staging access are available. |

Baseline visual evidence includes Build 116's sheets and keyboard captures, invitation signup on iPhone SE, and the existing composer, nested-thread, media, and Activity Center release captures.

## Build 117 verification

| Semantic pair | Light | Dark |
| --- | ---: | ---: |
| Secondary on elevated | 6.48 | 6.83 |
| Resurface text on app | 5.35 | 9.44 |
| Success text on success fill | 5.37 | 8.41 |

`PremiumSystemTests` asserts the shared palette in both UIKit appearances and
checks that delayed dismissal cannot clear a newer presentation. The native
checks separately exercise removing keyboard focus when a collection editor
closes, returning through Search and Activity, and loading and retrying media
over real simulator overlays. Motion completion owns presentation cleanup.
Cancelable tasks own deferred keyboard focus. A successful collection write
can update local data after its editor closes, while navigation stays owned by
the current presentation.

The [Build 117 release entry](MULTIPLAYER-STATUS.md#client-117) records the
test counts, simulator evidence, signed archive, and outstanding hardware checks.
