# Kebab infrastructure foundation audit

Baseline is App Store Connect Build **1.0 (132)** and repository commit
**2c668c3fedd2238d815be4ae37d730df42088e72**. Build 132’s real-device verification
was reported by the product owner. Discovery reviewed source and release
evidence before implementation. Build 132 is the visual reference for this pass.

## Governing material and availability

- Read the repo [product foundation](kebab/FOUNDATION.md), [multiplayer decisions](MULTIPLAYER-DECISION-LEDGER.md), [Build 132 audit](ACTIVITY-PREVIEWS-132-AUDIT.md), and earlier audits for sheets, composer, notification grouping, feed order, and participant identity.
- Read the Desktop [Habit and Humane Product Design Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Habit-and-Humane-Product-Design-Brief.md), [Multiplayer Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md), [Multiplayer Decision Ledger](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Decision-Ledger.md), and [Notification Center discovery](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/NOTIFICATION-CENTER-AND-SHARED-ENTRY-DISCOVERY.md).
- Used the packaged Refero motion and craft references and the saved Emil Kowalski audit and design-engineering guides. They inform ownership, interruptibility, concise feedback, and Reduce Motion. The release supplies actual timings, curves, surfaces, and control geometry. [Emil audit reference](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/References/emil-audit.md) · [Emil design-engineering reference](/Users/seanforquer/Documents/Codex/Kebab-TestFlight-117-Evidence.L6ZXHx/References/emil-design-eng.md).
- The separately named **Product Vault Index**, **Design Standards**, and **Visual Polish Backlog** were unavailable in the repo, product assets, synced project references, and connected Drive search. The live Refero MCP was unavailable in this session.

## Component and token inventory

| Area | Current components and values | Reuse boundary |
| --- | --- | --- |
| Color and contrast | [Style.Color](kebab/kebab/Style.swift) owns adaptive surfaces, primary/secondary/tertiary ink, link accent, success/error, destructive and disabled pairs. Search tiles use a reserved ten-color family. The bell foreground follows ink and the red dot is specified inline. | Add semantic Activity accent and bell roles using the same values. Reserve the search palette for Explore. |
| Typography and time | Style uses Inter 16-point body, 14-point metadata, and a JetBrains Mono NL 18-point wordmark. Identity metadata owns actor/date wrapping. Style.Timestamp separates relative feed age, absolute Activity timestamp, and publication date. The composer has SwiftUI faces and a UIKit scaled twin. | Keep byline, Activity, editorial source age, and composer scaling as separate roles. |
| Layout and corners | Style.Spacing starts from 4 points. Entry inset is 16, composer row 48, posted-photo gap 8. ProfileRail and EntryBodyLayout share text and avatar alignment. Attachment viewport can escape the body inset. Carousel offset and optical gutter are layout-derived. | Keep the screen-level composer reserve separate from the feed viewport. Gallery, header, and floating surface insets have different layout owners. |
| Sheets and materials | [PartialSheetPresenter, host and chrome](kebab/kebab/PartialSheetSurface.swift), EntryPartialSheet, DraggableSheetModifier, and SheetDisplayEdge compose one slot, window-derived lower corners, 22-point upper contour, 8-point gutter, scrim, glass, and pixel alignment. Row/primary/back content uses shared inner controls. | Keep the custom host for actions, reminder, invitation, sharing, delete, selector, roster, reaction picker and attribution. Legal/system sharing, photo/file pickers, browser and zoom use native presentations. Composer and collection editors use established full-screen flows. |
| Header and navigation | StickyHeaderView owns feed chrome. DetailHeaderBar covers thread, Activity and Explore. Search, settings, account, feedback and auth lay out their own back controls. Variants use the same glyph and retain 24×24, 24×44 or 44×44 frames. | Share glyph, button role and label while preserving each header’s geometry and dismissal. The legal toolbar stays native. |
| Entry and thread | EntryRowView, CommentRowView, EntryDetailView, CommentDetailView, FocusedThread and ThreadRail share canonical Entry, identity, media and action components. Shared header roster uses up to two centered 32-point avatars plus overflow with 12-point overlap. | Keep root, ancestor and direct-reply roles. Reuse identity/avatar primitives within their existing geometry. |
| Activity and reactions | MultiplayerActivityView shares row layout across groups, nested rows and reminders. The 7-point dot has its own rail. ActivityReplyPreview resolves authorized exact text. EntryReactionChips, picker, and attribution share intent and identity components. | Keep parent root preview and exact children separate. Emoji chips and collection pills have distinct roles. People and reaction attribution can share visual lookup states. |
| Composer, media and export | ComposerView, FullScreenEntryEditor, ComposerDocumentEditor and ComposerOptions preserve focus, text range and draft. ComposerPhotoPreviews, EntryMediaStack, EntryFilesView, SourceCardView, LinkCardView and XPostCardView cover staging and posted media. EntryMarkdownExport prepares in-memory Markdown for native sharing and local copy. | Keep staged thumbnail, signed posted media, rich source card and metadata-only export variants. Import has its own prospective contract. |
| Icons and controls | [Icon](kebab/kebab/Icon.swift) uses SVG/template rendering, 21-point default glyph in a 24-point grid, 16-point small glyph, and a 44-point hit target token. Image tiles, pills, selected/disabled buttons and compact buttons use different visual roles. | Reuse the hit token for current 44-point controls. Preserve smaller header footprints until their layouts are reviewed. |
| Feedback and status | TransientNoticeCenter handles replacement, announcement and 2.4-second expiry. FeedbackToast renders neutral/success/error. Feed distinguishes cold skeleton, empty and retry. Activity distinguishes initial loading, failed fetch, loaded history and confirmed empty. Roster and reaction sheets duplicate loading and retry rows. | Share visual lookup rows. Feature stores decide partial data, retry and empty truth. |

Opaque sRGB ratios on the specified backgrounds, light/dark respectively:
primary **16.18/16.41**, secondary **5.84/7.41**, tertiary **5.24/5.85**,
link/activity **5.20/6.93**, success on its fill **5.37/8.41**, error on its
fill **6.10/7.40**, and red bell dot **3.22/5.28**. The decorative page
separator measures **1.13/1.20**. Glass and photo-derived surfaces need
rendered checks in context.

## Findings and migration assessment

**P0** marks preserved behavior and authorization boundaries, **P1** the
foundation implementation, and **P2** later work with wider consequences.

| Priority | Current implementation and risk | Reusable rule or recommendation | Affected features | Migration risk and required tests |
| --- | --- | --- | --- | --- |
| P1 | Headers duplicate Back styling and top offsets. Some glyphs rely on a system image label. | Share the chevron, Back label and existing geometry. Share the 60-point page top token where values already match. | Search, Activity, entry/thread, auth, settings, account, feedback | Low. Inspect geometry and exact Back/swipe-back. Touch target expansion stays P2. |
| P1 | Bell red is inline and shared activity uses the literal link role. | Name current bell and activity colors in Style. | Feed, thread, Activity, bell | Low. Check color parity, dot-only tint, light/dark. |
| P1 | Roster and reaction attribution repeat loading and retry rows. | Share the visual status renderer, with the same labels, spinner, retry size and empty font. | Participants, reaction attribution | Low. Exercise loading, retry, empty, Dynamic Type and access-specific dismissal. |
| P1 | Reaction views repeat the same easing and duration. Sheet feedback is configured at the host while the presenter owns its onset. | Name equivalent motion and haptic settings in Style. Keep the current measured entrance sequence as the trigger. | Sheets, reaction chip/picker, accessibility | Low. Check keyboard, interactive dismissal and Reduce Motion. Keep presenter tests and distinguish physical feedback. |
| P0 | Keyboard and sheet backdrop previously formed overlapping surfaces. The contour now derives from the window, and the feed has a fixed scroll reserve. | Preserve the single slot, material, safe-area owner, interruption rules and scroll viewport. | Sheet flows, keyboard, composer, Show More/Show Less | High if geometry changes. Inspect keyboard-hidden/visible, drag cancellation, both themes and narrow width. |
| P1 | Comment display and exposure construct the same root/comment pairing separately. The Activity store repeats which pending mutations suppress unread replies. | Give exact reply identity and the read/dismiss/snooze projection one definition. | Feed overline, detail dot, Activity, previews | Low with wrong-root, self-read, three-account, offline and exact-target cases. Keep exposure and visual hold separate. |
| P0 | All merges canonical entry IDs with the raw chronological keyset. Offline replies can stage their root. The unseen count draws from buffered arrivals, held sends and displayed-pending IDs. | Preserve one-row ordering, live-edge settlement and the raw cursor. Track the **intermittent scroll-to-top new-entry counter** for the separate bug audit. | Feed writes, resurfaces, history, floating action | High. Establish which events count and when to reset before a change. Existing feed-order tests guard this pass. |
| P0 | Membership, read receipts, invitations and media use server authorization. The client evicts protected projections on revocation. | Preserve account scope, generation checks, exact targets and server-side authority. | Sharing, inbox, reactions, links, media, search | High if read paths change. Run synthetic hosted outsider/revoked checks and cleanup. |
| P0 | Realtime invalidates small domains. Periodic reads catch missed signals. Durable entry, activity, reaction and reminder writes have separate ownership and retry paths. | Keep Realtime an invalidation signal and server state authoritative. Retain mutation IDs, revisions and timestamps. | Offline relaunch, sign-out, retry, multi-account | High. Test scoped Realtime, offline reconciliation and account switch. |
| P0 | Reminders use occurrence identity and separate delivery. Reaction desired state controls membership to an exact object and actor. | Preserve time-zone/occurrence rules and reaction receipt eligibility. They have established non-ordering roles. | Reminders, reactions, feed order, grouped inbox | High. Run reminder privacy and scheduling, reaction deduplication and exact receipt contracts. |
| P0 | MainApp keeps an Activity route origin and saved scroll. Collections use parent/child breadcrumb and metadata routes. Search uses a permission-aware corpus and saved workspace. | Preserve source-specific Back/swipe-back, stable collection IDs and the private corpus boundary. | All, Activity, thread focus, collections, Search | Medium/high. Verify scroll restoration, long collection paths and cache eviction. |
| P0 | Send to AI requires fresh authorized owner reads, safe attachment metadata and a native handoff. Rich text and media drafts have separate staging. | Preserve outbound Markdown, draft round trip and system destination selection. Import needs a separate ownership and portability decision. | Composer, editor, offline, sharing | High for import. Exercise editor, drafts, export retry, copy and Unicode/Markdown fidelity. |
| P2 | Feed, inbox, Search and media have purpose-specific loading and partial data. Some compact controls have small or clipped hit regions. | Establish status and touch policies by surface before combining more rendering. | Feed, sheets, Search, Activity, auth, account | Medium. Require visual and spoken accessibility checks and verification of adjacent controls. |
| P1 | The native suite pairs test ports and account namespaces across historical probe scenarios. Several receipt assertions consume untyped dictionaries. | Bind fixtures by variant and decode exact receipt IDs with one polling helper. Report signed code source separately from the evidence commit. | Native chronology, read sync, offline, Markdown and signing | Low. Run real fixtures, verify evidence paths and clean upstream. |

## System invariants

1. One canonical root ID produces one feed row. Server chronological cursor
   orders All by creation, meaningful reply or explicit resurface. Reads,
   reactions, invitation changes and passive views retain their established
   roles. Offline replies can stage their root until the same mutation settles.
2. Feed counts, Activity and exact comment indicators consume viewer-scoped
   receipt IDs. A reply needs 450 ms of meaningful visibility across 60% of
   the smaller of row and viewport heights. The drawn dot holds for 900 ms
   independently. Self activity creates no self receipt.
3. Account identity, current server access and the current request generation
   matter at async boundaries. A cached ID, invite, reference, roster or
   receipt supplies no access. Revocation evicts projected bodies, media,
   reaction attribution, reminders and previews.
4. Activity restores its source path and scroll. Group parents provide
   context and children show their own protected preview. Unrelated receipts
   stay unread. Avatar and unread rails retain their independence.
5. Pending writes retain stable IDs, retry and reconciliation. Committed,
   pending, hidden, unavailable and tombstoned content have separate states.
   A failed request can retain an authorized snapshot. Only a successful
   empty result establishes that there is nothing to display.
6. Reminders retain occurrence identity and existing system delivery.
   Reactions use the exact target and established author eligibility.
   Offline data and export keep the same authorization boundary.

## Test and release baseline

Build 132 includes unit suites for ordering, Activity loading, exposure,
outboxes, reminders, motion, rich text and previews. Native tests exercise
local Mailpit accounts, synthetic delays, offline retries, and screenshots.
Hosted tests create isolated accounts and verify cleanup. The evidence
distinguishes simulator labels from physical VoiceOver and tracks Apple
distribution separately from local archive validation. The next steps and
the human decisions are in the [implementation plan](INFRASTRUCTURE-PLAN.md).
