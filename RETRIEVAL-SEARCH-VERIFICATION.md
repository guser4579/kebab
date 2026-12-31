# Retrieval and Search verification

Version **1.0 (141)** on `codex/retrieval-search-141`. Signed source
`b0c6141ca0e6f72dc0a8ff971e2082c41b36cb5e`. The starting point was Build 140's
signed runtime, with the released branch's verification updates. Both the
technical and visual decisions were recorded before the feature source commit.

- [Technical discovery](RETRIEVAL-SEARCH-TECHNICAL-DISCOVERY.md)
- [Implementation plan](RETRIEVAL-SEARCH-IMPLEMENTATION-PLAN.md)
- [Native visual direction and Refero review](RETRIEVAL-SEARCH-VISUAL-DIRECTION.md)
- [Release status](MULTIPLAYER-STATUS.md)

## Implementation and decision reconciliation

Search uses the authorized account corpus in `SearchCorpusStore` and the
existing UUID-keyset RPC. Only owned personal content is durable on disk.
Current authorized shared bodies, participants and match snippets are
available in the foreground session. A shared destination requires a live
membership check and an exact authorized read before navigation. Losing
access removes both the group and the ability to open the exact target.
The existing feed, thread, drafts, reactions and Activity read exposure
remain the owners of their respective state.

The local engine groups hits by canonical root, retains the exact source
and emits highlights based on the real match. It uses exact and lexical
evidence first, then one-edit/transposed spelling, stems, local related
terms and a bounded Apple English sentence model for eligible ambiguous
candidates. The engine does no external inference and persists no vectors.
Default ranking ignores engagement. A user can explicitly sort by date,
edit or activity and scope by collection, exact source type, author or
participant, attachment kind and date basis. A collection label is an
independent navigation result. Search stays in place on Back, keeping the
query, filters, group disclosure and visible row anchor.

Random works in one normal detail route with each candidate prepared before
replacement. The selection uses visible eligible roots, a pass history,
recent exclusions, and simple variation by year or collection. A substantial
reply can provide the exact focus for an unusually short root. Random uses
the same composer draft key as ordinary detail. A failed preparation keeps
the current entry usable and can fall back to available personal content.
The selected root counts as visited only once it is ready to show.

The [Engineering Guide](KEBAB-ENGINEERING-GUIDE.md) and
[Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md) now own the reusable
retrieval rules. The unavailable standalone Product Vault Index, Design
and Interaction Standards and Visual Polish Backlog are accounted for in
the discovery. Existing repository guidance and native captures govern the
visual direction. No external Vault file was edited.

## Test and authorization results

| Check | Result and evidence |
| --- | --- |
| XCTest Debug | 372 passed across 36 suites. [Result bundle](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Debug-Signed-Source.xcresult) |
| XCTest Release | 371 passed across 36 suites. [Result bundle](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Release-Signed-Source.xcresult) |
| Hosted authorization | Three isolated synthetic accounts exercised the authorized UUID-keyset corpus, old private content, exact comment, silent participant roster, outsider denial, Realtime receipt isolation and revocation. Recipient and outsider observed 1 and 0 inserts. All 3 synthetic accounts were verified removed. [Hosted log](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/hosted-retrieval.log) |
| Native exact target and restoration | Blake's typo search offered a correction, grouped two overlapping Baltimore matches into one entry, opened the exact nested reply and restored the query and expanded row within a 12pt XCTest tolerance. The zero state retained its clue. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Exact-Signed-Source) |
| Native scope and filters | Avery searched from a parent collection, found a conceptual match, applied and cleared sort, returned to All and opened the exact child collection. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Scope-Retry) |
| Native representative archive | Exact quote, remembered memory fragment, checklist, link title, silent participant and weak match recovery. The authenticated loopback fixture supplied the image for a photo-search result and normal entry detail. Captured at Extra Extra Large. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Avery-Final) |
| Native Random and Reduce Motion | At Extra Extra Large, Avery drew all seven eligible roots before a repeat, continued into another pass, restored an unsent draft only on its owning entry and returned to Search with one Back. Separately enabled the OS Reduce Motion switch and verified replacement and Back. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Avery-Final) |
| Native dark compact accessibility and revocation | Set the iPhone SE to Accessibility Large via the OS. Checked hit height and full labels, visually checked filter values and footer after fixing their clipping, then revoked Casey's access and verified that the exact source left Search while the query remained. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Compact-Signed-Source) |
| Native offline and reconnect | Relaunched Blake offline and opened an old private result from the personal corpus. The shared match stayed out of the offline view. Retry after reconnect restored the authorized shared result and kept the active clue. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Offline-Signed-Source) |
| Native account isolation | After opening Avery's private result on a compact simulator, signed out and signed in as Blake. The private Avery result disappeared and Blake's own older entry was searchable. [Screens and recording](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Native-Account-Switch) |

No hosted schema migrations, storage rules, deployed functions, credentials
or production configuration changed. Stage 1 observed the existing hosted
reader and authorization contracts. A client rollback can use the prior
Build 140 distribution without database rollback.

## Native review

The screenshot review checked the existing field and keyboard, text edge
alignment, author and source hierarchy, parent context, thumbnail, quiet
recovery paths, normal exact thread and the Random draft transition.
Long filter values originally clipped at Accessibility Large. The corrected
sheet measures multiline values, keeps system menus with current choices
marked, and retains the existing scrolling body and footer.

- [Compact Accessibility Large, before correction](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Review-Compact-Accessibility.png)
- [Compact Accessibility Large, final](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Review-Compact-Accessibility-Final.png)
- [Search variants and attachment preview](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Review-Retrieval-Results.png)
- [Random replacement and restored draft](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Review-Random.png)
- [Sampled Random replacement frames](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Random-Native-Frames.png)
- [Sampled filter control frames](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Filters-Native-Frames.png)

## Measurements and limits

The content-free simulator stage log shows search evaluation of 5 to 41ms,
median 8ms across 177 samples, and exact-target preparation of 2 to 145ms,
median 5ms across 15 samples. These times cover those individual stages on
the synthetic fixture. Field interaction to a matched accessibility element
took 2.075s including XCTest typing and wait polling. In the rendered video,
the first matching row was readable at 20.810s and the completed misspelled
clue at 21.498s. The result updated during typing. The exact comment was
visible in the initial recognized detail frame at 27.038s. Its measured
line nudged 1.5pt during the transition and held steady in the remaining
samples. The hosted recipient Realtime sample took 596ms from commit to
observer on the test harness wall clock.

- [Content-free simulator stages](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/retrieval-stages.log)
- [Rendered frame measurements](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/frame-timings-final.json)
- [Hosted sample and cleanup](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/hosted-retrieval.log)

The retrieval examples use synthetic fixture content. The hosted probe checks live access and
canonical rows using test accounts. Simulator accessibility label, hit target,
text sizing and Reduce Motion checks are separate from spoken VoiceOver and
physical-device timing, haptics or APNs delivery. Those physical or spoken
checks were not performed in this release pass. English conceptual expansion
is intentionally bounded. Treat semantic relevance and large real-archive
performance as continuing evaluation areas, separate from the measured
fixture timings.

## Signed artifact

[Archive](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Delivery/Kebab-1.0-141.xcarchive)
· [Signed build identity](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Delivery/signed-build.json)
· [IPA SHA-256](/Users/seanforquer/Documents/Codex/Kebab-Retrieval-141-Evidence/Delivery/ipa-sha256.txt).
Verified `com.sean.kebab`, Apple team `CPAS7LJ7Q5`, production APNs
entitlement, remote notification background mode and no debug entitlement.
See the release status for authoritative TestFlight group state.
