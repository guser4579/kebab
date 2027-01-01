# Kebab multiplayer v1 decision ledger

**Updated:** January 1, 2027

## Physical-device refinement · Build 147

- Standalone Activity rows match the accordion parent inset and center
  their avatar and unread dot on the visible text block. The existing
  parent and child hierarchy and asynchronous preview path remain in use.
- An attached web preview may travel with a shared entry and its replies.
  Private entry references and uploaded objects keep their existing
  authorization. Ineligible shares show a single Done action, and
  internal diagnostics retain the validation reason.
- A reminder acknowledgement and note dismissal are durable per viewer
  and exact occurrence. The “Reminded” overline and feed position retain
  the original seven-day context. Historical receipt eligibility and the
  canonical note dismissal motion apply.

[Build 147 audit](DEVICE-REFINEMENT-147-AUDIT.md)

## 143 · First Experience refinement

31 December 2026 · Owner amendment. This replaces conflicting 142 guidance below. Restore the original auth lava and six-example welcome. Keep the Menu field but use solid details. Remove illustrated first capture, permanent idle instructions, sharing paragraphs, name-only eligibility and lifetime retirement. Preserve explicit acceptance, audience clarity, expiration, revocation, account and entry isolation and user-directed Markdown export.

Recheck the confirmed name and stored photo after each deliberate owner invitation choice. Either missing field warrants one optional edit in that attempt, even on a previously shared entry. Never block an otherwise authorized invitation on a failed lookup. Preserve partial data. Save and Skip resume recipient entry or explicit copy. No automatic sharing. See the [decision matrix](FIRST-EXPERIENCE-REFINEMENT-DISCOVERY.md) and [copy and state contract](FIRST-EXPERIENCE-REFINEMENT.md).

## First Experience · December 31, 2026

The approved FE1–10 scope permits a small original illustration on arrival and an optional profile edit at the first eligible owner invitation. An authenticated owner choosing email or Copy Link can be offered a name when a current profile read confirms it is absent. A missing photograph alone is insufficient. Allow a skip, remember dismissal for the account on this installation and leave Account available. Profile persistence is a separate operation. Resume email editing or explicit copy confirmation. Never mint an invitation, write the pasteboard or send from the profile completion callback. A share menu, export, preview or membership check alone is never profile intent.

Explicit acceptance remains authoritative for current reusable invitations, including existing accounts. Only the permitted preview precedes joining. Preserve the existing expiration, revocation and already-member rules. The direct-share statement immediately below describes the original implementation. It does not describe present-day reusable invitations. No grant, push, retention, pricing or backend change was authorized here.

A first empty All is a narrow presentation decision after interactive OTP confirmation and an empty live read. Local history can suppress help. It cannot grant access. Return to quiet emptiness after use. During capture a missing restored destination needs an explicit choice. During voluntary sign-out warn before discarding unsynced work. Mandatory cleanup stays unconditional.

[Discovery](FIRST-EXPERIENCE-TECHNICAL-DISCOVERY.md) · [Implementation and verification](FIRST-EXPERIENCE-VERIFICATION.md)

## Direct-share product decision · original v1 history

- A verified existing account gets active access immediately, with an All-feed
  row and one generic Activity Center item. There is no acceptance screen.
- The email picker uses exact email entry. There is no browsable directory.
  Only the verified address may redeem an onboarding link, which is hashed
  at rest, expires in seven days, and routes to the entry after sign-in.
- The normal feed, thread, composer, and Activity Center are the product
  surfaces. The former mock launch path and participant switcher are retired.
- Shared feed/thread rows stay memory-only and out of the offline search
  index. Attachment access follows the deployed server's media delivery
  rules. The initial text-only slice is recorded under historical staging.
- The share glyph occupies the existing action row beside resurface. Flame UI
  is hidden while the underlying counts and backend methods are retained.

## Settled product and architecture rules

- `Entry` remains the canonical root and reply object on iOS, web, search, notifications, and deep links.
- Shared content appears in the normal chronological All feed. There is no multiplayer mode or ranked feed.
- Access comes only from an explicit active share membership/grant; invites, references, and URLs never grant read access by themselves.
- Each author alone edits or deletes their contribution. Shared deletion becomes a safe tombstone and preserves surviving descendants.
- Hide is per-user feed state and does not alter canonical content or another user's view.
- Offline mutations use client-generated mutation IDs. Shared edits compare an expected revision and reject stale writes.
- Activity events are immutable; notifications are per-user projections containing identifiers and generic category copy, never content snippets or attachment URLs.
- The release branch, production data/policies/configuration, and existing default-off single-player path are out of scope for mutation.

## Build 130 shared activity

- All orders canonical roots by the latest server time of creation, a shared
  reply, or explicit resurface. Descending entry ID breaks timestamp ties.
  Receipt changes and reactions do not change order. Per-viewer resurface
  keeps its existing scope and does not notify collaborators.
- Existing reply receipts drive both the Activity Center and the All-feed
  activity count. Build 131 applies the same sustained viewport exposure
  requirement to an exact Activity item and to replies reached through the feed.
- All uses the ordinary entry surface. Collaboration status and current
  membership belong in detail. The participant count includes the owner
  and active, authorized members and does not express online presence.
  The header uses a horizontal stack of up to two centered participant avatars
  and a same-size overflow circle before the title. Each circle is 32 points
  across with 12 points of overlap. Tight layouts prioritize readable text.
- During a gesture or while the viewer reads history, pending feed movement
  waits for the stable live edge. Local replies can provisionally move the
  root while their durable outbox write awaits the server chronology.
  Shared read projections stay memory-only.

## Historical mock defaults

These defaults describe the original lab. The direct-share decision above
supersedes its manual acceptance and mock-only behavior.

| Decision | v1 default |
|---|---|
| Invite permission | Share-context creator only. |
| Initial recipients | One recipient; schema supports additional members later. |
| Invite expiry | Seven days. |
| Access-request expiry | Thirty days. |
| Leave behavior | Access ends; authored contributions remain as shared history or tombstones. |
| Private to shared | Explicit action on the same canonical entry ID. |
| Direct comment sharing | Deferred; replies inherit thread access. |
| Restore deleted content | Deferred; no user-facing restore in v1. |
| Tombstone retention | Indefinite in the demo fixture; production retention requires approval. |
| Hide semantics | Removes the context from that user's feed while direct authorized thread access remains. |
| Notification unread state | Created unread, marked read individually, chronological, generic copy only. |
| Push | Deferred; in-app activity inbox only. |
| Invite web behavior | Generic pre-auth landing; retain only the opaque token; resume after auth/install when a deployed flow exists. |
| Attachment URL lifetime | Demo returns no real URL. Production contract targets short-lived authorization and requires staging validation. |

## Deferred production decisions

- Final retention/restoration policy for tombstones and account deletion.
- Whether active non-creator members may later invite.
- Final invitation and access-request durations.
- Exact notification categories, grouping, mute semantics, and push defaults.
- Approved domain, web authentication, deferred install continuation, and authenticated web reading.
- Immediate revocation mechanism for already-issued attachment URLs.

## Historical staging readiness

These notes record the initial rollout gates. Later Build entries and the
[deployment record](MULTIPLAYER-STATUS.md) describe the deployed behavior.

- The Swift client now calls the migration’s actual RPCs and has been validated
  against disposable local services. Approved staging still needs schema
  reconciliation and the same authorization checks.
- Shared feed/thread content is kept out of persistent read caches in this
  slice. Adding offline shared search or file delivery needs a revocation
  design and a seeded-cache cold-start test.
- Attachment sharing stays blocked until signing happens behind a
  server-controlled maximum TTL and post-revocation URL/file-cache behavior is
  verified.
- Invite tokens are exactly 32 random bytes encoded as 43 characters of
  unpadded base64url. SQL, iOS, and web must reject every other length or
  alphabet.
- A mutation receipt is valid only for the same actor, operation, and canonical
  request fingerprint. Reusing a mutation ID for different intent must fail
  closed rather than replay an unrelated result.


## Build 131 shared activity and export

- The feed uses the existing server timestamp and viewer receipts. The trending
  overline shows unread count first, then Active through 24 hours or Last active
  through seven days. The overline expires after seven days. The underlying
  receipts, chronological position, and creation time keep their own lifecycle.
- Blue reply dots represent unread receipts for the active viewer and exact
  reply. Acknowledgement requires at least 60% of the smaller of the row and
  viewport heights for 450 milliseconds. Opening an Activity reply scopes
  acknowledgement to that target. The author's own reply creates no self receipt.
- Shared detail keeps the participant stack and its existing accessible entry
  point beside the title. The status pill is retired. In Activity Center,
  identities and reminder symbols center on the row content. Nested avatars
  begin on the parent text rail and the unread dot has its own rail. The bell
  outline follows the foreground color and its unread dot is red.
- Send to AI is the Markdown export on the existing owner share sheet. Fresh
  authorized reads supply the entry, conversation, collection context, and any
  visible participants. The iOS share sheet and local copy provide user-directed
  handoff. Export includes attachment descriptions and omits private delivery
  links, invitation routes, storage identifiers, and profile image paths.
  Export requires connectivity.

## Build 132 grouped reply previews and unread dot

- A grouped shared-entry parent keeps its entry context. Each expanded reply
  receipt resolves its exact authorized target body in memory. The preview
  keeps line breaks, flattens rich text, limits length, redacts links, and uses
  generic copy for absent or inaccessible content. Attachments only contribute
  a type summary.
- Reply reads still require 450 milliseconds of meaningful viewport exposure.
  The dot stays drawn for twice that interval from the start of exposure.
  The visual hold leaves exact receipt acknowledgement and the accessible
  read state independent, and a still-unread reply keeps its dot.

## Build 133 shared foundations

- Reply preview resolution, comment exposure, and optimistic receipt
  handling identify the same canonical root and exact reply. Keep the
  current account and server authorization as separate checks. A pending
  read, dismissal, or snooze suppresses the local unread projection.
  Existing feed chronology, receipt timing, and redacted cache rules apply.
- Shared Activity colors and standard header spacing live in `Style`.
  Back uses the shared chevron with the existing footprint for its surface
  and an explicit accessibility label. Protected participant and reaction
  lookups share their status UI and retain independent request lifecycles.
- `Style` defines contextual sheet and reaction motion. The sheet presenter
  owns the single contextual entrance haptic. Interactive return, dismissal,
  keyboard response, and Reduce Motion follow the presentation contract.
  See the [component inventory](INFRASTRUCTURE-AUDIT.md) and
  [migration plan](INFRASTRUCTURE-PLAN.md) for the contract and remaining
  approval decisions.

## Repository guidance and evidence

- [Repository instructions](AGENTS.md) lead to the
  [engineering guide](KEBAB-ENGINEERING-GUIDE.md) and
  [verification runbook](kebab/verification/README.md). Current approved
  decisions govern intent. Current code and release evidence establish
  observed behavior. Label older rollout notes and reconcile disagreements
  through the owner before changing product or access semantics.
- Persisted Activity projections and freshly authorized previews have
  different lifecycles. Eligible reaction activity reaches the exact
  content author in app. Reminder occurrence activity stays private to
  its owner. These rules follow the later
  [reaction and reminder rollout](REACTIONS-ACTIVITY-AUDIT.md).
- Shared Back evidence pairs a visual capture with XCTest's label,
  hit geometry and route assertions. Maintain signed source, simulator
  evidence, owner-reported device checks and group availability as distinct
  release evidence. Workflow-only work uses the existing signed source.

## Build 134 audit corrections

- The jump counter counts genuine new eligible roots arriving above the
  viewer's current anchor. Refreshing or reconciling access, edits,
  removals, reactions and movement of an existing root produce no new-entry
  count. Returning to the live edge still settles chronological moves.
- An optimistic removal clears every projection of that root in its
  feed scope. A later failed delete cannot restore a snapshot after an
  intervening access loss. Authorized tombstones preserve their existing role.
- Database timestamps honor explicit offsets. Feed ordering compares actual
  instants and preserves verbatim server cursors for pagination.
- Compact visuals retain effective targets of at least 44 × 44 points by
  treating their layout slot and hit region separately. Current activity
  read and notification rules continue to supply existing feedback.

## Build 135 notification delivery candidate

- Activity is the durable inbox. A push wakeup carries an opaque delivery
  group ID. A current authenticated read supplies the authorized receipt,
  actor, target and preview before iOS presentation.
- Comments keep the active-participant audience. Reactions keep the exact
  content author audience. The membership transition owns join receipts for
  already active participants. The grantee retains the existing share event.
  Invitation acceptance remains available for replay and onboarding.
- Delivery groups compatible events for 45 seconds per recipient and subject.
  A push group never replaces the Activity history. The latest eligible
  receipt supplies the destination and preview. Expired, withdrawn, read,
  snoozed and inaccessible activity cannot produce a new alert.
- Activity and iOS share action wording. Use exact-target previews and
  recipient-relative ownership copy. A reminder note takes precedence over
  the authorized entry preview. Scheduled local requests for a shared or
  unknown target carry safe copy because iOS cannot authorize them while
  Kebab is suspended. Delivery never acknowledges an event on its own.
- Keep APNs staged until a signed, authorized device pilot verifies permission
  and background behavior. Visible remote payloads containing private copy,
  extra alert actions and changes to notification preferences remain outside
  this decision. [Notification discovery](NOTIFICATION-DISCOVERY.md)

## Build 136 share links and larger text

- Invitation creation may establish the owner’s share context. Creating,
  copying, replacing or revoking a link adds no shared activity to the
  feed or inbox and cannot send a push. Older internal audit events
  remain available for their existing operational purpose.
- A genuine join keeps the canonical membership event and one receipt per
  eligible existing participant. The joiner receives no self receipt.
  The server uses the time of a join or shared reply in its established
  chronological ordering. Meaningful activity is separate from the feed
  cursor, creation and manual resurfacing. An existing root can move
  without incrementing the new-entry counter. Unread feed counts keep
  their exact-reply scope, while the Activity bell includes eligible joins.
- The unread reply dot holds for 2,700 ms from exposure. Exact read
  acknowledgement still requires 450 ms of meaningful viewport exposure.
  Larger text uses content-sized rows, shared centers and bounded glyph
  sizing, with the existing default layout and design hierarchy.
  [Implementation and verification](ACTIVITY-ACCESSIBILITY-136-VERIFICATION.md)

## Build 137 native icon badge

- Count each eligible unread inbox event once, including pending access
  items that already appear in Activity Center. Read, dismissed, snoozed,
  withdrawn, self-authored and inaccessible events contribute zero. A
  private reminder contributes after its existing durable occurrence
  becomes due. Group headers and push deliveries add no events.
- Apply the current count using iOS Badges permission. Opening the app
  or Activity Center does not acknowledge events. Exact viewing and
  existing receipt actions govern read state. Keep the last confirmed
  count during interruptions within the same account. Clear on sign-out.
- A background wake identifies a local login and asks the app to fetch
  the current count. It supplies no count or preview to SpringBoard.
  A queued wake for an earlier login cannot restore that account's
  badge. Launch, foreground and reconnect recover from missed wakes.
  [Badge implementation and verification](APP-ICON-BADGE-137-VERIFICATION.md).

## Build 138 startup and delivery timing

- Render the authenticated viewer's cached personal page while the feed
  revalidates. Cacheless startup requests a small first authorized window.
  Cold shared rows still require authorization. Initial activation shares
  startup hydration and later reconnects keep their authorization check.
- Preserve the existing grouped alert policy. After claiming a wake, fetch
  the authorized receipt, exact subject and parent in one snapshot. Keep
  the 45-second group and lower the post-window scan interval to five
  seconds. Correlate provider requests and outcomes without private data.
- Direct system alerts and raw APNs badge values require an approved
  account-safe fallback. The current protected copy and badge rules
  continue to govern Build 138. [Latency audit](LATENCY-RELIABILITY-AUDIT.md).

## Build 139 direct alert approval

- Eligible shared activity and synced due reminders use direct generic
  system alerts on installations registered for that transport. The
  payload has no account-specific text or badge. An already accepted
  generic alert can arrive after switching accounts.
- The client resolves an opaque route only under the active account and
  the same installation login, with current content authorization. The
  existing authorized foreground presentation, grouping and exact-read
  rules remain in force.
- An authenticated background wake may reconcile the badge. A wake never
  schedules a second visible alert on the direct transport. Sign-out
  clears the badge before ending the local session. New sessions establish
  their own authoritative unread projection.
- Use post-commit dispatch and retain the 45-second shared grouping
  window. Retry only when the provider explicitly rejected a request
  within its existing delivery window. Keep ambiguous requests and missed
  alerts recoverable in Activity Center.
- Keep actual rendered-frame timings separate from accessibility and
  XCTest launch boundaries. [Build 139 verification](DIRECT-ALERTS-139-VERIFICATION.md).

## Build 140 coherent snapshots

- Render an available authorized snapshot immediately and reconcile it by
  stable content ID. Load each first page of replies with its confirmed reaction
  counts, and apply newly fetched Activity rows and exact previews together.
- Keep a bounded personal snapshot for confirmed reaction counts and complete
  personal threads. Keep shared thread bodies and exact Activity previews in
  authorized session memory. A cold launch reacquires shared access before
  showing exact private content.
- Reuse Activity group disclosure and scroll position in the same account.
  Preserve the existing target, unread state and notification copy. Realtime
  still updates the open screen through the existing authorizations.
- Use a structured placeholder for a first read and reserve media geometry.
  Treat a failed read, a confirmed empty response and an access withdrawal as
  distinct states. Base motion acceptance on actual simulator recordings.
  [Build 140 audit](SMOOTHNESS-AUDIT.md)

## Inline vertical motion

- The delivered reminder note's dismissal in entry detail is Kebab’s
  reference for inline reveal and conceal. The reusable disclosure
  and 200ms ease-out role hold content width and scroll anchor while
  interpolating only the exposed height. Reduced Motion applies the
  final geometry directly. Every feature that adds or changes such
  motion must verify it against the reference in a rendered iOS build.
  [Governing design and component contract](VERTICAL-MOTION-STANDARD.md)

## Retrieval and Random

- Every new Search workspace starts with the full authorized archive and
  default filters. Feed collection and subcollection selections stay
  independent of the Search workspace. A Search filter opens only its
  own controls and commits only its own state. Collection browse and
  collection result activation still navigate to the selected feed.
  Text, metadata and exact comment hits retain their canonical root and
  exact target identifiers. Child routes preserve the search session.
  Exiting Search discards it. Search filters do not scope archive browsing.
- Best match ranks source evidence by quality. Explicit sorts may use
  dates or recent activity. Store shared bodies, rosters and match snippets
  in session memory. Recheck active visibility and canonical identities
  before opening a shared result and withdraw it on access loss.
- Keep a Search workspace with the query, filters, visible result window,
  expanded groups and scroll anchor. On revalidation keep surviving rows in
  place. Persist the owned personal corpus for offline relaunch. Use the
  existing read contract and keep lexical and bounded semantic evaluation
  on the device.
- Random traverses the eligible archive with session history and short
  cooldown. Prepare exact content and essential context before replacing
  the current detail. Preserve regular composer drafts by target ID and
  return to Search landing with one Back action. Viewing a draw leaves
  feed ordering and resurface counts alone.
  [Discovery](RETRIEVAL-SEARCH-TECHNICAL-DISCOVERY.md) · [Visual direction](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md)

## Reminder resurfacing and owned-entry deletion

- A due reminder advances the existing root in its owner's All feed at
  the immutable occurrence time. The latest due occurrence wins for
  that viewer. One root keeps one row. Its seven-day Reminder due
  overline explains the move. Acknowledging, clearing or replacing a
  delivered schedule leaves the earlier order intact. Future or cancelled
  occurrences do not create a move. Other users' order and receipts stay
  independent. Keep collection membership and authorized visibility.
- Permanent removal applies to a private root with no saved comments.
  A private root with comments becomes a redacted placeholder and keeps
  its descendants. Shared entries retain the authorized tombstone
  contract. The server decides from the current root and children in one
  transaction. The native caches clear deleted content and keep
  surviving context.
- Recent Images, Links and Files use ordinary exact-entry detail. A
  tap opens a row and Back restores the list position. The image viewer
  retains image paging. Horizontal gestures no longer replace the whole
  detail with a neighboring entry.
- The Copy Link sheet distinguishes an unavailable attachment from a
  retryable transport error. A definitive attachment error replaces the
  copy control with editing and reattachment instructions and Done.
  Clipboard and success feedback still follow confirmed invitation setup.

[See the Build 146 audit](RELIABILITY-146-AUDIT.md).
