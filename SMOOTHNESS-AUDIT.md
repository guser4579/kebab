# Build 139 smoothness and layout stability audit

Baseline `1564221b945715ebd34657a2087e8271bbb75dda` on
`codex/direct-alerts-139`. The signed runtime source is
`0240bed71ff4ef678ea9c70df14d97309048a7d6`.

## Reference lock

Build 139 is the visual reference. Its reaction chips, action rails,
grouped Activity rows, thread spine, media proportions and composer
surfaces establish the target geometry. The product request governs the
change in delivery order. Refero live tools were unavailable. The
bundled craft and motion references informed the use of reserved media
space, existing placeholders, purposeful motion and Reduce Motion.
The saved Emil Kowalski guidance reinforces avoiding motion for
async reconciliation when there is no user action to explain.

Reviewed the [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md),
[engineering and design standards](KEBAB-ENGINEERING-GUIDE.md),
[Foundation](kebab/FOUNDATION.md), [autonomy audit](AUTONOMY-GAP-AUDIT.md)
and [plan](AUTONOMY-IMPLEMENTATION-PLAN.md), [bug audit](BUG-AUDIT.md),
[Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md),
[Activity preview audit](ACTIVITY-PREVIEWS-132-AUDIT.md),
[reactions audit](REACTIONS-ACTIVITY-AUDIT.md) and
[Build 139 verification](DIRECT-ALERTS-139-VERIFICATION.md).
The standalone Design Standards and Product Vault Index were unavailable
in the known local sources. The repository guide owns the applicable
standards. The project-mirror references remain read-only.

## First-frame inventory

| Surface | Immediate state and later work | Identity, geometry and access |
| --- | --- | --- |
| All feed | `FeedStore` synchronously seeds owner-only personal rows. Revalidation, media and reaction reads are independent. The reaction batch starts only after row appearance. | Stable entry IDs, server keyset and live-edge rules already merge and anchor rows. Shared rows require current authorization. A newly resolved chip group can push the action rail and later rows. |
| Collection and subcollection | Warm scope stores reuse loaded rows. A new scope has an owned snapshot, skeleton or confirmed empty state. Its rows use the All renderer and reaction store. | Entry IDs and scope-specific positions remain stable. Reactions have the same appearance-driven fetch gap. |
| Entry and shared detail | The selected root renders immediately, with thread seed from the optional local Search mirror. The authoritative comment fetch and the shared root access check can overlap. The shared access loop also starts a thread read. | Thread reads have revision guards and stable row IDs. An unvisited root may show zero comments before the first exact response. A previously fetched thread does not automatically seed the next open. |
| Comments and nested replies | A focused destination can inherit its current ancestor path and replies. Initial chip rows are independent consumers of the per-row reaction batch. | Stable comment IDs and server order preserve identity. Unread state follows exact exposure. Hydration can insert a chip row after the body, shifting replies below. |
| Reactions | The store retains confirmed buckets in memory and persists pending intents and recent emojis. The row view creates its subscription in `onAppear`, after its first body. | Emoji identity is stable. Empty and unknown look the same. Confirmed counts are not durable. Revision fences protect optimistic writes and explicit access eviction removes buckets. |
| Activity Center | Persisted Activity data is intentionally redacted. In-session rows are reusable. Incoming access requests and the Activity page load concurrently. Exact notification previews are loaded separately in view-local state. | Groups have stable IDs and exact targets. Opening again can recreate preview state. Parent/child fetches can cause placeholders and labels to arrive separately. Stored redaction and access eviction are required. |
| Search | The corpus read model restores its own cache and refreshes asynchronously. Search results use their existing summary rows. Exact detail reuses the entry and thread paths. | Result IDs and content protections already apply. The Search ranking and cards are stable with respect to this pass. |
| Composer and expanded editor | Draft text and attachment state come from the shared draft and editor models. Photos prepare asynchronously in their existing thumbnail slot. | Attachment IDs, fixed preview tiles and bottom controls already preserve geometry. The row itself appears when the user attaches content. |
| Attachments and link previews | Posted photo tiles allocate their dimensions before image decode. Link metadata and thumbnails use the existing source-card reads and attachment fields. | Media loads within dedicated subviews. Entries with a known link retain the same outer card and gallery identities. No general media geometry change is indicated by the reaction or inbox probes. |
| Dynamic bottom sheets | Roster, reply/share actions and reaction attribution retain a shared sheet and localized status while their data loads. | Material, safe area, dismissal and motion stay with the established primitive. No new sheet presentation is needed for feed or inbox hydration. |

## Implementation decisions

- Seed existing authorized content from its owning store. Promote confirmed
  counts into the same snapshot for personal cache, and retain a complete
  foreground thread in memory under its current account and access scope.
- For genuinely unknown reactions, keep a bounded chip-row loading slot
  and resolve it as one update. A known empty result keeps the approved
  empty-row geometry. Compose comment and reaction loads before
  publishing a new thread response.
- Keep exact Activity previews in the account's active-session store and
  apply them in the same render transaction as newly fetched Activity
  rows. Preserve the previous authorized preview through a failed
  refresh. Keep the persisted Activity projection redacted.
- Keep the user's entry and Activity anchor as stable IDs. A confirmed
  revoke, sign-out or generation change invalidates affected work.
  Shared content remains behind the existing current-access boundary
  on cold launch and after revocation.
- Measure native view layout separately from XCTest query time. The
  measurement should compare deterministic delayed requests on the same
  fixture and record any remaining layout movement and limitations.

The [verification record](SMOOTHNESS-VERIFICATION.md) records the
controlled probes and release evidence.
