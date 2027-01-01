# Kebab engineering guide

## 143 · First Experience refinement

Use the [implementation and copy changes](FIRST-EXPERIENCE-REFINEMENT.md), [discovery matrix](FIRST-EXPERIENCE-REFINEMENT-DISCOVERY.md) and [release evidence](FIRST-EXPERIENCE-REFINEMENT-VERIFICATION.md). Treat the following 142 section as history.

- Keep the 141 examples and shared AuthView field behind all three screens. SettingsView mounts its quieter renderer with the root Menu only. Retain MorphingBlob for genuine resolution. Keep all other surfaces free of lava.
- FeedStore confirms empty resolution. ScopeFeedView and MainAppView gate the centered label during composition, pending work and conflicting presentations. A first-use flag must never decide the UI. SearchCorpusStore still distinguishes an empty archive after a real query.
- GrowingTextView defers measurement during pending text storage edits. Never call sizeThatFits on that live TextKit container during didProcessEditing. Keep the previous bounds, scroll mode and selection until invalidation.
- Keep one sheet and a transient InvitationContinuation. Use only freshly confirmed raw profile fields. Missing either field qualifies on each deliberate owner selection. Unknown and complete profiles bypass. No collaboration history or defaults gates. ProfileStore owns validated partial writes. A fresh explicit action follows any interruption. Keep retries, the recipient, exact target checks and existing Markdown destination control.
- Preserve target-aware draft storage, account cleanup, audience boundaries, reminders and sign-out cancellation. Do not add onboarding metadata, new persistence, decorative feed elements or ambient haptics.

## First Experience ownership · Build 142

Use [discovery](FIRST-EXPERIENCE-TECHNICAL-DISCOVERY.md), [implementation plan](FIRST-EXPERIENCE-IMPLEMENTATION-PLAN.md), [visual direction](FIRST-EXPERIENCE-VISUAL-DIRECTION.md) and [verification](FIRST-EXPERIENCE-VERIFICATION.md) together. A prompt, an approved design, a runtime fact and an Apple distribution state answer different questions.

- AuthViewModel supplies interactive confirmation evidence. FeedStore and SearchCorpusStore supply current readiness. MainAppView arbitrates real destinations, drafts, authorization and first-capture presentation. FirstExperience stores only account-specific retirement booleans. It never stores the example, a schedule, a credential or an analytics record. Clear flags on account deletion. Retain skips across ordinary sign-out.
- Compose in the existing editor. Keep the feed draft’s destination beside the current account’s draft. Never file to All silently when a child disappears. ScopeFeedView owns the breadcrumb. Keep exact retrieval, filters and Random replacement with their existing owners.
- MultiplayerShareView owns the visit and the inert InvitationContinuation. ProfileStore owns edits and refreshed identity. Recheck owner, foreground presentation and fresh root authorization across suspension. Keep delivery in the established invitation path. A browser preview or saved profile never joins anyone. Explicit Markdown destinations remain local user choices.
- Use Style and EntryPartialSheet, their focus, motion, hit targets and keyboard behavior. WelcomeDemoStackView owns the original vector drawing. No additional haptic or looping timer. Stop the empty illustration on interaction. Treat proof, a failure or editable work as more important than optional help.
- Revalidate reminder time after permission changes. Keep the private note in the open editor. Outbox and existing draft stores own pending work. Settings warns before voluntary loss. No account or invitation state is transferable by switching users.

## Authority for a change

Read the current [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md), relevant
Product Vault material and [release status](MULTIPLAYER-STATUS.md). Start from
the authorized source and distinguish signed source from branch head. The
latest approved product decision governs intended behavior. The current
source and signed-build evidence establish actual behavior. Earlier records
describe their version. Research informs a recommendation and does not
approve a product change.

For a Vault or repository discrepancy, record the titles, dates or commits,
owning rule, observed behavior and proposed disposition. Link the governing
source and mark history as historical where warranted. Edit the canonical
repository decision when its owner has approved a change. Updates to
external copies require the applicable access and intent. If a source is
unavailable, identify the reference and the specific decision it would affect.
Continue where the existing rule is clear.

## UI and motion registry

Use the implementation owner below for current values. The
[Build 133 component inventory](INFRASTRUCTURE-AUDIT.md) is a dated snapshot
with measurements. New roles belong in the closest existing owner.

| Surface | Owner and reuse rule |
| --- | --- |
| Color, typography, time and spacing | [Style](kebab/kebab/Style.swift) owns adaptive foregrounds and surfaces, Inter roles, time conventions, spacing, icon grid and standard page offset. Keep Activity dots, links, hierarchical metadata and the Explore palette in their assigned roles. Reuse semantic tokens and their existing light/dark pairs. |
| Assets and icons | [Icon](kebab/kebab/Icon.swift) owns glyph/grid and template sizing. Use the supplied licensed asset where specified. The action grid, glyph and hit area are distinct. Verify optical alignment, monochrome tint, labels and recognizable artwork at size. |
| Sheets, curves, safe area and material | [PartialSheetSurface](kebab/kebab/PartialSheetSurface.swift), [DraggableSheet](kebab/kebab/DraggableSheet.swift) and [Style](kebab/kebab/Style.swift) own the single sheet slot, keyboard, gutters, device-edge contour, translucent material, scrim, exit and interactive return. Native system presentations retain their own chrome. Roster and reaction lookups share [ContextualSheetStatus](kebab/kebab/ContextualSheetStatus.swift). Content still owns lifecycle and access. |
| Header and Back | [StickyHeaderView](kebab/kebab/StickyHeaderView.swift), [DetailHeaderBar](kebab/kebab/DetailHeaderBar.swift), [BackChevronButton](kebab/kebab/BackChevronButton.swift) and [PopGestureEnabler](kebab/kebab/PopGestureEnabler.swift). Retain the existing layout slots with at least 44 × 44 points of effective hit area. Back exposes an explicit label. Push origin, selected content and scroll restoration belong to navigation. |
| Feed, thread and floating actions | [EntryRowView](kebab/kebab/EntryRowView.swift), [CommentRowView](kebab/kebab/CommentRowView.swift), [EntryContentView](kebab/kebab/EntryContentView.swift), [FocusedThread](kebab/kebab/FocusedThread.swift) and [ThreadRail](kebab/kebab/ThreadRail.swift). Keep shared roots on ordinary rows, body alignment distinct from avatar rails, media breakout separate, and the composer and Show Less independently floating above the feed. Viewport visibility governs Show Less. |
| Inline vertical reveal and conceal | [VerticalReveal](kebab/kebab/VerticalReveal.swift) clips an animatable height at the final content width. It owns the [shared ease-out transaction](kebab/kebab/Style.swift) for the deliberate trigger and preserves stable identity, anchor, and child hit and accessibility state. The delivered reminder note in entry detail supplies the canonical 200ms ease-out and the [standing design contract](VERTICAL-MOTION-STANDARD.md) defines release acceptance. |
| Activity and identity | [MultiplayerViews](kebab/kebab/MultiplayerViews.swift), [ActivityCenterStore](kebab/kebab/ActivityCenterStore.swift), [EntryIdentity](kebab/kebab/EntryIdentity.swift) and [DetailHeaderBar](kebab/kebab/DetailHeaderBar.swift). Preserve parent entry context, exact child preview, unread rail, avatar role and accessible group controls. The roster belongs in shared detail. |
| Search and Random | [SearchView](kebab/kebab/SearchView.swift), [SearchMatchRow](kebab/kebab/SearchResultRowView.swift), [SearchFiltersSheet](kebab/kebab/SearchFiltersSheet.swift) and [SearchRandomView](kebab/kebab/SearchRandomView.swift). Keep the field and explicit Search scope visible. A fresh workspace starts on the full authorized archive. One sheet host presents only the selected facet and applying it preserves the other facets. Returning from an exact destination retains the query and viewport. Exact content and Random use ordinary detail and retain its controls. The [visual direction](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md) records the supported states. |
| Composer, attachments and links | [ComposerView](kebab/kebab/ComposerView.swift), [ComposerDocumentEditor](kebab/kebab/ComposerDocumentEditor.swift), [ComposerPhotoPreviews](kebab/kebab/ComposerPhotoPreviews.swift), [EntryImageStripView](kebab/kebab/EntryImageStripView.swift) and [SourceCardView](kebab/kebab/SourceCardView.swift). Keep draft staging, posted content, system pickers and authorized playback/delivery distinct. |
| Reactions and feedback | [EntryReactionViews](kebab/kebab/EntryReactionViews.swift), [TransientNotice](kebab/kebab/TransientNotice.swift) and [SuccessToast](kebab/kebab/SuccessToast.swift). Reuse chips, one picker surface, authorized contributor lookup and interruptible notices. Notice expiry concerns the visible notice. Data and retry truth live in the responsible store. |

Motion should have a state or interaction purpose. Use the existing role in
`Style.Animation` and verify entrance, cancellation, interruption, exit,
keyboard and Reduce Motion. A single measured contextual-sheet entrance
owns the current soft impact. Drag, keyboard, content changes and dismissal
follow the presenter without another entrance trigger. Read state is
independent of animation and haptic delivery. See the exact
[presentation rules](INFRASTRUCTURE-PLAN.md#motion-and-haptic-rules).

Collection naming shares the Remind me field and primary action through
the existing contextual host. The sheet keeps one scroll view and requests
automatic focus after the measured entrance settles. The picker stays
mounted behind it and retains its selection on cancellation. Keyboard
Done and the primary action use the same validation and persistence path.
[Naming and verification](COLLECTION-NAMING-148-VERIFICATION.md)

Accessibility acceptance includes labels and actions, predictable focus order,
Dynamic Type up to Accessibility Large, hit geometry, contrast and Reduce
Motion. Check rendered states at both screen sizes as relevant. Record XCTest
metadata, spoken assistive-technology checks and device evidence separately.

## Domain contract index

| Contract owner | Invariant to preserve and verify |
| --- | --- |
| [EntryRepository](kebab/kebab/EntryRepository.swift), [EntryMutationQueue](kebab/kebab/EntryMutationQueue.swift), [CollectionRepository](kebab/kebab/CollectionRepository.swift) | Entries and replies retain stable canonical IDs. Authors edit/delete own content. Viewer hide leaves other accounts and direct authorized access intact. Shared tombstones preserve permitted descendants. Preserve revision checks, idempotent filing and scope membership. |
| [FeedStore](kebab/kebab/FeedStore.swift), [ResurfaceStore](kebab/kebab/ResurfaceStore.swift), [DatabaseTimestamp](kebab/kebab/DatabaseTimestamp.swift) | One root per feed row. All uses the server keyset for creation, confirmed membership joins, shared replies and explicit resurface. Keep the overline on its separate meaningful-activity timestamp. Creating or managing a link creates no Activity receipt. Preserve raw cursors and compare offset-aware instants. The counter tracks only genuine new eligible roots above the current anchor. Refresh, known or access-reconciled rows, replies, reactions and explicit moves are separate from new arrivals. Removal clears both a displayed root and its staged copy. |
| [ActivityCenterStore](kebab/kebab/ActivityCenterStore.swift), [ActivityReplyPreview](kebab/kebab/ActivityReplyPreview.swift) | Viewer, root, reply and authorized receipt remain explicit. Cache projection redacts protected bodies. Match exact targets, preserve grouped context and Back origin, and keep 450 ms sustained read exposure separate from the 2,700 ms visible hold. Check self, other viewer, out-of-scope and revoked cases. |
| [ActivityIconBadge](kebab/kebab/ActivityIconBadge.swift), [ActivityPushDelivery](kebab/kebab/ActivityPushDelivery.swift), [unread projection](supabase/migrations/20270101040000_app_icon_badge_137.sql) | The native icon and in-app bell use the authorized unread inbox projection. Count canonical receipts and pending access items once, independently of accordion rows or transport. Badge wakes carry only an installation login binding. Reconcile against the live server under the current session and honor the system Badges setting. Local reminders carry no badge value. |
| [Feed startup](kebab/kebab/FeedStore.swift), [Realtime invalidator](kebab/kebab/MultiplayerRealtimeInvalidator.swift), [latency diagnostics](kebab/kebab/LatencyDiagnostics.swift) | Use a valid local session and its owned personal snapshot for the first feed frame. An uncached feed uses a small authorized first window and the same keyset. Initial activation shares startup hydration. Later subscriptions and foreground returns reconcile using stable IDs. Log stages and elapsed time without content or account identifiers. |
| [EntryReactions](kebab/kebab/EntryReactions.swift), [ReminderStore](kebab/kebab/ReminderStore.swift) | Desired-state reactions belong to an exact object, actor and emoji. Eligible new reaction activity goes only to the content author. Reminders use private occurrence identity and preserve due, cancelled, rescheduled and snoozed distinctions. Check idempotency, stale intents, access loss and new unread state. |
| [MultiplayerRepository](kebab/kebab/MultiplayerRepository.swift), [MultiplayerRealtimeInvalidator](kebab/kebab/MultiplayerRealtimeInvalidator.swift), [migrations](supabase/migrations) | Active grants and server authorization govern reads/writes, roster and signed URLs. Existing-user direct sharing, reusable onboarding links and access revocation keep their approved semantics. Realtime signals are scoped invalidation. Verify authorized and denied cases, historical access loss and cache/pending-write eviction. |
| [SearchCorpusStore](kebab/kebab/SearchCorpusStore.swift), [LocalStore](kebab/kebab/LocalStore.swift), [AttachmentStorage](kebab/kebab/AttachmentStorage.swift), [EntryMarkdownExport](kebab/kebab/EntryMarkdownExport.swift) | Respect account generation and scoped caches on relaunch and sign-out. Preserve private/shared boundaries for Search, attachment delivery, links and exports. Send to AI uses fresh authorized owner reads, safe Markdown and user-directed native Share/Copy. Import and new external AI processing require a separate decision. |
| [SearchEngine](kebab/kebab/SearchEngine.swift), [SearchWorkspace](kebab/kebab/SearchWorkspace.swift), [ArchiveRandom](kebab/kebab/ArchiveRandom.swift) | Best match prioritizes source relevance. Explicit sorts supply dates or recent activity. Canonical root and exact target IDs accompany every grouped hit. Preserve the workspace and anchor during navigation and stable revalidation. Fresh authorization precedes shared presentation. Random replaces one authorized target in one route. Drafts remain keyed to the normal parent. |

## Reminder feed order and root deletion

- `multiplayer_feed_page_146` applies the viewer's latest due reminder
  instant to the existing keyed All ordering. Keep server cursor strings
  unchanged. ReminderStore mirrors only that account's observed dates
  for offline ordering of authorized cached rows. Alert delivery, read
  state, badges and explicit resurface remain independent.
- For an owned private root, `delete_private_root_146` locks and classifies
  the current root and recovers an ambiguous result through the existing
  idempotency receipt. The shared RPC retains its author and membership
  checks. Confirmed leaf removal evicts warm scopes, Search, Recent,
  Activity, reactions, and reminders. Redacted roots keep the surviving
  thread.
- The entry action and Search facet sheets share EntryPartialSheetRow
  spacing and touch bounds. Search Collection options show parents and
  retain the existing aggregate child scope. Collection pickers and Rich
  Text share the full-screen surface and slide role. A collection picker
  initializes membership before presentation and reveals children with
  the standing inline motion contract.
- ActivityCenterStore publishes authorized receipt metadata before exact
  content lookup. Protected previews remain memory-only and obey the
  authorization epoch. Measure first content and preview enrichment
  separately, including with network delay or an offline snapshot.

## Decision record for a feature or maintenance pass

Use the issue, task brief or implementation audit to record the baseline,
user job, source references and owner. Include the accepted decision, a
meaningful rejected alternative, scope limits, checkable acceptance criteria,
required approval and intended evidence. For a visual change, name the
locked native reference, supported variants and any research that affected
the decision. For state changes, name the exact identities, authority,
offline/retry and negative cases.

Use [the autonomy plan](AUTONOMY-IMPLEMENTATION-PLAN.md#autonomous-feature-loop)
from discovery through handoff. Codex can make scoped maintenance choices,
test, review visuals and prepare artifacts. Product meaning, access/privacy
behavior, migrations, ordering, notification meaning, major navigation,
external AI and unsupported redesigns need explicit authority. Report
deferred decisions in the audit and keep the approved implementation.

## Notification design and delivery standards

Standalone Activity rows use the accordion parent's symmetric row inset.
Center the avatar or reminder symbol and unread dot on the complete
visible byline, action and preview. Limit previews to two lines and
measure the lines that actually render. Accordion children retain their
indented layout. Keep first receipt presentation independent of exact
preview reads and use the existing disclosure for parent expansion.

Use the established Activity byline for actor and time, the body role for the
action, and the secondary preview role for the exact readable target. Group
rows retain their existing entry context, avatar, disclosure, unread rail and
accessibility traits. Use the exact reminder title pattern “Reminder for
[display name]” with “Reminder for you” as fallback. Grouped system delivery
uses the latest eligible preview and a concise distinct-actor summary.

`NotificationCopy` owns action wording, system line compaction, grapheme-safe
limits and attachment summaries. `ActivityReplyPreview` resolves specific
content in memory from authorized client reads. `ActivityTargetExposure`
keeps the read threshold consistent for exact visible targets. Preview,
system delivery and receipt acknowledgement each have their own lifecycle.
[Notification discovery](NOTIFICATION-DISCOVERY.md)

### Durable reminder acknowledgement

An occurrence uses the viewer, entry and exact scheduled and creation
instants. Encode the PostgreSQL key at microsecond precision. The
account-scoped acknowledgement outbox retains the occurrence independently
of the current schedule. The server writes read and dismissal monotonically
and updates the matching eligible Activity receipt. The canonical
reminder-note conceal still uses the existing 200 ms ease-out. “Reminded”
retains its seven-day feed context and chronology after the unread state
and note clear.

### Sharing saved web previews

Keep ordinary web destinations and their authorized preview metadata in
the protected entry projection. Keep Kebab references on the existing
reference path. Storage objects use the existing authorized media
contract. Drop protected storage URLs from optional preview metadata.
Terminal validation shows “Entry can’t be shared” and Done on the
existing contextual sheet. Record the error code internally without
logging URLs, tokens or attachment names.

## Larger text and aligned controls

Keep the default title rail and control footprints. Give larger text its
measured line height, let the title or byline wrap when its width runs out,
and center adjacent glyphs against the associated text group. The compact
composer's plus, dictation and Send use the same minimum row height as its
text view. The action row stays on the last line when the draft wraps.
TextKit resolves the same content-size trait for styled and plain text.
Bound icon growth within the appropriate grid and keep at least 44 × 44
points for controls. Use flexible sheet rows within the existing material
and dismissal behavior. [Build 136 audit](ACTIVITY-ACCESSIBILITY-136-VERIFICATION.md)

## Layout stability during hydration

Use an authorized coherent snapshot for the first usable frame. Keep its
byline, content, known reaction chips, media footprint and action rail
together while revalidating. A cold destination can show structured
placeholders with the same row or section roles. Keep interactive controls
and the current anchor usable during warm revalidation. Use stable target
IDs and deterministic ordering. Apply genuine additions or removals as a
diff with the established Reduce Motion treatment.

### Read model boundaries

`FeedStore` owns feed-scope rows and ordering. `FeedViewModel` retains recent
complete thread snapshots and coalesces authoritative thread reads.
`EntryReactionStore` owns confirmed counts, optimistic intents and the unknown
reaction footprint. `ActivityCenterStore` owns group state, scroll anchor and
authorized exact previews. A foreground hydration deadline bounds the initial
read. Keep the previous authorized snapshot usable on transport failure, and
clear affected entries and receipts when a newer authorization check withdraws
access. Scope all reads and writes to the active account and LocalStore
generation. Use durable caches only for authorized personal content and
persist the redacted Activity projection across launches.

Evidence pairs native screenshots and recordings with content-free event
timestamps and row geometry. XCTest query readiness is a separate metric.
[Build 140 audit](SMOOTHNESS-AUDIT.md)
