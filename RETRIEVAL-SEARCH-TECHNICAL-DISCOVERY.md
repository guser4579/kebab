# Retrieval and Search technical discovery

## Baseline and sources

The clean release branch is `codex/smoothness-140` at
`4a997c0b596dbad54f508c0474e27246379f03a9`, confirmed against its remote ref.
Its runtime, Xcode project and migration files match signed Build 140 source
`3a391c5506add4d03cdb53dc103bef1f805c5f1c`. The archive identifies 1.0 (140),
and the prior release record contains both App Store Connect Testing
observations. Remote main is the older release ancestry. The isolated
implementation branch is `codex/retrieval-search-141`.
[Build 140 release and native evidence](MULTIPLAYER-STATUS.md#client-140-rollout).

The approved [PRD](/Users/seanforquer/Desktop/kebab-assets/Kebab-Retrieval-and-Search-PRD.md)
governs product behavior. Read the [kickoff](/Users/seanforquer/Desktop/kebab-assets/Kebab-Retrieval-and-Search-Codex-Kickoff-Prompt.md),
[Search discovery](/Users/seanforquer/Desktop/kebab-assets/Kebab-Search-and-Retrieval-Product-Discovery.md),
[Random discovery](/Users/seanforquer/Desktop/kebab-assets/Kebab-Random-Experience-Product-Discovery.md),
[Humane Product Design Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Habit-and-Humane-Product-Design-Brief.md),
[Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md),
external and [repository Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md),
[engineering and design guide](KEBAB-ENGINEERING-GUIDE.md),
[Foundation](kebab/FOUNDATION.md) and [Build 140 stability contract](SMOOTHNESS-AUDIT.md).
The Product Vault Index, standalone Design and Interaction Standards, and
Visual Polish Backlog were unavailable in the project mirror, repository and
local product files. The repository guide governs shared primitives and the
approved PRD settles this pass.

## Current product and reuse

| Surface | Observed behavior | Reuse and change |
| --- | --- | --- |
| Entry point | Header pushes one suspended `SearchWorkspace`. It starts across All even when the active feed is a collection. Search and composer are already separate. | Seed scope from the selected parent or child. Keep the feed and draft underneath the existing native push. |
| Landing | One search field above colorful Explore tiles and Recent activity. An empty focused field switches to account-specific recent searches. | Keep the field and Back. Replace Explore with quiet Random and Collections destinations and a short, clearable recent-query list. The continuity feature stays deferred. |
| Search engine | Serialized local index of markup-free entries/comments, links, imported source text, filenames and collection labels. Exact phrase and token score already distinguish prefixes, one-edit typos and near misses. Date/link/comment interpretation exists. | Extend this engine with metadata and tiered relevance. Remove fires, resurfacing, reply volume and recent interaction from Best match. Keep local stable IDs and snippet ranges. |
| Results | Each match is independently ranked. Comments have a depth mark but their parent and siblings are separate. Cards use local snippets and bounded thumbnails. A collection refinement appears only after enough matches. | Group by canonical root. Preserve exact matched child IDs and excerpts. Give collection destinations their own label and action. Add reversible scope and filter controls. |
| Result route | Shared hits currently verify active, non-hidden membership and exact rows after the push. Personal hits open directly. Back keeps the field and a soft row reacquisition tint. | Reuse the canonical detail views and their exact exposure rules. Resolve and prepare before pushing, retain a result anchor, and prune invalid content synchronously. |
| Random | A single draw from a capture-time tile candidate set, with a five-pick history. A pick pushes a normal detail and requires returning to Search before another draw. | Recompute eligible roots from the current archive, keep a pass and recent window, and replace a prepared entry or exact comment in one destination. Keep the normal entry actions. |
| Drafts and threads | Reply text and attachments are stored by current account and exact parent. Build 140 coalesces thread reads, hydrates confirmed reactions before publish, and keeps foreground shared bodies in memory. | Reuse draft keys and private outbox. Stage the next Random thread while the current content stays usable. Route exact comments through `CommentDetailView` and its ancestor path. |
| Updates | Corpus revalidates on Search appearance, foreground signals and mutations. Result order is preserved by matching IDs on refresh. Revocation currently passes through a delayed, coalesced engine rebuild. | Preserve IDs and append genuinely new results. Withdraw cached groups, exact previews and active Random results immediately at an access boundary. Keep revalidation behind warm personal results. |

## Hosted contract and ownership

The read-only catalog inspection of `bjhyaqjimicxtgulvnrl` found about
2,058 estimated live entry rows across the project, with UUID, root, parent,
owner/time and share-context indexes. It also found a legacy GIN index on
`entries.fts`. The current client does not query that index. Hosted extensions
include `pg_stat_statements`. The catalog returned no vector, trigram or
unaccent extension.

`multiplayer_search_page_118` is a stable, authenticated-only invoker
function with a descending UUID cursor and a 250-row cap. Its
`multiplayer_entries_102` projection is security-invoker. It returns
tombstone/hidden state, account/entry/root identity, author/sharer display
identity, creation and updated timestamps, legacy and normalized media, and
revision. The RPC requires an owned private entry or an active, non-hidden
share membership and a live root for replies. Base RLS restricts shared reads
through `multiplayer_can_read_entry` and active-account policy.

`collection_entries` and `collections` are membership-read scoped with
one canonical home per entry. Root IDs provide the collection context for
comments. `get_my_collections` is the existing source of live parent/child
labels. Profile RLS gives direct access only to the viewer profile.
`multiplayer_entry_people_130` is the already-approved live, readable-root
roster contract, including active participants who have never posted. Load it
in bounded batches, in session memory, only for authorized shared roots. Never
open profile access to build an author corpus. The Realtime publication sends
scoped invalidation, and canonical rows remain the source of truth.
[Read-only hosted inventory](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/hosted-inventory.json).

A global hosted search function, persisted vector store, wider RLS and data
migration are unnecessary at the current corpus scale. The existing archive
reader and canonical access contracts cover this release. If archive size
later makes an initial paged mirror too expensive, benchmark authorized
server lexical preselection and a revision cursor before changing that
contract.

## Data, privacy and performance

- Body/comment markup is flattened for matches while source lines and
  grapheme offsets are preserved. Metadata comes from authorized collection,
  identity, timestamps, and link/attachment fields such as title, host, file
  name and imported source description. Image presence is searchable. OCR,
  visual similarity and file contents remain future product work.
- Default date interpretation finds known created dates. Explicit filters can
  independently select creation, edit or last activity. The last activity
  signal derives from canonical update/reply timestamps and is used only
  through an explicit filter or sort. No popularity signal enters relevance.
- The existing secure account-keyed personal snapshot, outbox and sync
  revisions remain the durable layers. Persist only owned private entries and
  their private membership projection. Shared corpus, participant data and
  semantic signals stay in authenticated memory. Withdraw shared state on
  background, revoked access or a failed authorization refresh, and revalidate
  on foreground. An exact shared target always receives a fresh membership
  and object check before presentation. A missing or deleted parent fails
  closed. Offline personal search and authored draft recovery remain useful.
- Pure lexical matching is the fast first result. Deterministic typo and
  language stemming help incomplete clues. Small local aliases and Apple's
  in-process Natural Language can expand or compare meaning under bounded
  work. The host English sentence probe returned a 512-dimensional model and
  also showed that some unrelated sentences are close to good paraphrases.
  Require corroborating terms or metadata for semantic candidates and keep
  them below strong/expanded lexical hits. Retain lexical behavior when
  language assets are unavailable.
  [Apple Natural Language](https://developer.apple.com/documentation/naturallanguage/nlembedding).
  [Synthetic semantic probe](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/semantic-probe.txt).
- Use query/filter versions, account and corpus generations, stable root IDs
  and canonical child IDs. Window larger lists on-device and preserve the
  first visible ID. Retry and background refresh retain the current authorized
  snapshot. Measure engine time separately from first native visible result
  and settled row positions. The rendering path never evaluates ranking on
  its main-actor body.
- Future grounding can take root/comment IDs and collection context from a
  result. It must reauthorize those IDs in the current account immediately
  before reading canonical content, preserve source and revision provenance,
  apply the same deletion and revocation boundaries, and use existing
  explicitly invoked export mechanisms. This pass adds no export destination,
  AI answer layer, remote embedding request, or content telemetry.

## Visual reference and release gates

Build 140 Search, its normal Entry detail and existing collection selector
set the canvas, Inter roles, neutral color, separators, touch geometry and
navigation. Refero live tools were unavailable. The provided discovery
contains the Refero archive patterns. Apple Search guidance informs visible
scope and a dominant field. Refero's bundled Craft and Motion references
inform stable thumbnail space, single-surface transitions, accessible focus,
clear controls and limited motion. Build 140 native Search evidence confirms
the older Explore layout and establishes ordinary result spacing and iOS
keyboard behavior.
[Native baseline](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Search/evidence.json).
[Apple search design](https://developer.apple.com/design/human-interface-guidelines/searching).

Retain the Back and Search field at the top. Use existing action row icons
for Random and Collections. Distinguish a comment match by its excerpt and a
quiet entry label. Keep the existing attachment dimensions and use the
shared contextual sheet for progressive filters. Introduce a second action
inside Random's one detail route. Preserve layout and keep the current data
visible during replacement. The review uses native screenshots and
recordings on compact and modern iPhones.

Existing tests cover the archive cursor, hidden content, direct-thread
authorization, offline old personal results and historical lens sampling.
Gaps include true grouped exact results, privacy-safe result invalidation,
metadata and semantic quality, collection-scope navigation, filter restore,
visible result stability, repeat-free full archive passes, Random draft
isolation and a real accessible interaction pass. Use synthetic equivalents
for archive examples and isolated hosted accounts. Record access failures,
physical checks and release status accurately.
[Implementation plan](RETRIEVAL-SEARCH-IMPLEMENTATION-PLAN.md).
