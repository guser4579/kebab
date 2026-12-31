# Retrieval and Search implementation plan

Stage 1 precedes feature changes. The development branch starts at verified
Build 140 and uses its existing authorized backend.
[Technical discovery](RETRIEVAL-SEARCH-TECHNICAL-DISCOVERY.md).

| Decision | Implementation owner | Acceptance |
| --- | --- | --- |
| Authorized corpus | Extend `SearchCorpusStore` and the existing per-account generation. Reuse `multiplayer_search_page_118`, collection state, scoped identities, roster, outbox and Realtime. | Archive includes authorized roots and replies across collections. Closed-account, hide, revoke, deletion and stale in-flight cases remove protected results. Personal cached content works offline. |
| Relevance | Extend the existing `SearchEngine`. Strong phrase/token, corrections and related terms, then bounded on-device concept matching. Use deterministic ties and explicit requested sorts. | Exact and remembered fragment queries rank reliably. Typos and conceptual clues recover plausible sources. Popularity and reply volume have no effect. |
| Projection | Keep source offsets, root IDs, exact matched IDs, metadata and stable grouped results. Use collection-only navigation rows. | Several matching comments produce one root group, and each displayed target opens its own thread location with real parent context. |
| Search UX | Reuse the Search header, result snippet, normal route, contextual sheet and stable anchors. Scope follows the originating collection. | The calm landing prioritizes Search, Random and Collections. State survives result Back. Filters can be removed and scope can switch to All. Empty queries offer clear actions, and a weak match stays labeled. |
| Random | Reuse canonical entry/comment views and their durable drafts. Select current entitled roots using a session pass, cooldown and diversity in time/collection/content. Load exact row, thread and reactions together. | No immediate repeats in pools of at least two. One eligible entry gives a clear single-result state. Back returns to the landing and successive draws keep one route. Drafts return with their exact parent. |
| UI consistency | Use Build 140 canvas, typography, accessible control sizes, input style, disclosure/list chrome, sheet behavior and motion. | Cold loading uses structured rows, warm data remains usable and late updates do not move visible results unnecessarily. |

## Sequence

1. Extend corpus fencing and metadata projection. Verify exact read and
   revocation before activating these routes. Keep personal cache encoding
   compatible with Build 140.
2. Extend deterministic search relevance, results grouping and stable query
   state. Index canonical metadata and bound expensive work. Add unit tests
   for recognized fixtures, irrelevant candidates and large archive timing.
3. Wire search landing, scope, filters, empty states and direct collection
   navigation. Reuse exact detail and build the one-route Random destination
   with draft-preserving replacement and authorized preflight.
4. Verify full Debug and Release suites, local and hosted multi-account
   authorization and Realtime, plus native iPhone 17 and SE scenarios. Test
   exact reply, account switch, offline search, stale deletion/revocation,
   filters, Random, larger text, light/dark, Reduce Motion and accessible
   targets. Count and inspect visible shifts and record query and frame
   timing separately. Record any spoken VoiceOver or device limits.
5. Verify the next available TestFlight build number in App Store Connect.
   Archive and validate the signed source, distribute to both named beta
   groups, verify their status and record the exact commits and evidence.
   Update the reusable retrieval rules in the ledger and engineering guide.

Rollout uses existing hosted read contracts and retains Build 140 compatibility.
There is no database rollout or rollback work for this plan. The client rollback
is distributing a prior known release, and current server authorization
continues to govern both builds. Keep development fixtures isolated and
clean them up after hosted verification.

The implementation followed the [visual direction gate](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md)
and kept the existing hosted contract. [Verification](RETRIEVAL-SEARCH-VERIFICATION.md)
records the signed source, live access checks, measured simulator timings
and supported visual states. [Release status](MULTIPLAYER-STATUS.md) records
the archive and TestFlight distribution.
