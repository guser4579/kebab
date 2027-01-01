# Build 146 reliability verification

[Pre-edit audit](RELIABILITY-146-AUDIT.md) · [Permanent motion standard](VERTICAL-MOTION-STANDARD.md)

## Implementation and service verification

- A due reminder contributes its recorded fire instant to the owner's
  versioned All feed order. The account-scoped offline mirror reorders
  available cached rows with the same IDs. An active scene schedules a
  single wake for its next unobserved occurrence, independent of system
  notification permission. The reminder cue uses Kebab's existing
  overline typography and seven-day duration. The order is durable after
  read, expiration, or replacement of the cue.
- Search uses the entry-action row component for flat options. Each sheet
  owns one facet. Parent selection retains child membership. A new
  workspace has archive-wide defaults while Back retains its existing
  Search session and position.
- Rich Text and the collection picker share the full-screen surface and
  slide role. The picker resolves the selected collection before drawing
  and uses the standing inline reveal to open child rows. Entry action
  sheets keep the existing contextual gutter, presenter, and haptic.
- Activity Center displays authorized receipt metadata while the
  protected exact-preview request runs. Preview slots retain a stable
  height while the text resolves. Access loss and account changes
  invalidate the preview cache. The app records route, first content,
  page application, and preview application separately.
- Recent Images, Links, and Files retain ordinary row-to-entry navigation,
  list restoration and the existing photo viewer. Inter-entry pan and
  its accessibility actions were removed because the gesture required
  fresh authorization and remounting full detail before showing a neighbor.
- Copy Link treats K1181 and K1182 as definitive attachment blockers.
  The same sheet presents recovery instructions and Done. Ordinary
  transport failures remain retryable. A successful copy still depends on
  valid authorized invitation state and retains the local-only clipboard.
- The private deletion transaction locks the root and checks persisted
  children. A leaf is physically removed. A private thread root is
  redacted in place. An existing shared root goes through its existing
  author-only tombstone RPC. The private guard rejects a stale root edit
  and a new private reply arriving after deletion.

The existing release runner applied
`20270101070000_reminder_feed_and_private_root_146.sql`
to `bjhyaqjimicxtgulvnrl` as hosted migration **20270101151434**.
Before deployment, a read-only inventory found 11 active users and 1,918
entries. Entries RLS and the shared hard-delete guard were active. The
migration installed functions, grants and a trigger without rewriting
existing rows. It kept the previous feed and shared-delete APIs.
The targeted service test passed locally and on hosted Supabase. Hosted
checks exercised two synthetic accounts and verified cleanup of both.
The existing local multiplayer API regression passed with projections enabled.

[Hosted migration plan](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Hosted-Migration-Plan.json)
· [Hosted migration receipt](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Hosted-Migration-Applied.json)
· [Hosted multi-account results](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Hosted-Verification-146.log)
· [Local multiplayer regression](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Multiplayer-Regression.log)

The live Vault Decision Ledger records the reminder and deletion rules.
The Visual Polish Backlog holds Markdown and in-entry AI as discovery.
[Vault Decision Ledger](https://chatgpt.com/space/file/libfile_fde3_f-db29c5cc76a881919be9a0c143583412_f36dc45915f88191863995576f693739)
· [Visual Polish Backlog](https://chatgpt.com/space/file/libfile_fde3_f-1f3dc2d102f48191a95c507668c8e385_f36dc45915f88191863995576f693739)

## Signed source and Activity Center timing

The archive is version 1.0 (146), signed from
`0cbd1a9a54cde359c4c6f9c3ebd07cbb27484e27`.
The exact source passed **388 Debug tests** and **387 Release tests**,
each across 37 suites. The export passed strict code-signature
validation for the existing Kebab team and production APNs entitlement.

[Debug result](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Debug-ReleaseSource.xcresult)
· [Release result](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Release-ReleaseSource.xcresult)
· [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Delivery/Kebab-1.0-146.xcarchive)
· [Signed artifact identity and hash](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Delivery/signed-build.json)

The table records the app's time from opening the route to the first
content view callback. The loopback fixture delayed exact previews by
1,800 ms, without blocking the route. XCTest wall-clock values include gesture automation and waiting for idle.
These are native simulator observations.

| Activity Center open | First content | Snapshot |
| --- | ---: | --- |
| Cold | 282 ms | Eight authorized receipts appeared ahead of the exact previews. |
| Warm while revalidating | 70 ms | Eight cached receipts, followed by network revalidation. |
| Offline after relaunch | 122 ms | Eight cached receipts from the previous session. |
| After real sign-out and sign-in to the second account | 169 ms | Five receipts authorized for the second account. |

The cold case applied exact previews 2,009 ms after its page request
began. The warm and switched cases applied them at 1,839 ms and
1,836 ms. Build 145 waited for that second read before publishing
the page. The updated layout keeps exact preview slots stable.

[App timing log](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Activity-ReleaseSource-Latency.log)
· [Native activity recording](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Activity-ReleaseSource/Interaction.mp4)

## Native and comparison evidence

Eleven distinct native scenarios passed. Ten ran on the exact signed
source. The standard-size Search replay used the preceding candidate
with the same Search code. The compact Search replay used the signed
source.

The iPhone 17 light run exercised all seven independent filters and
restored the query, filters, and viewport through detail. A new session
opened from both a parent and a child with the full archive available.
The iPhone SE Accessibility Large dark run repeated the same assertions.
The earlier grouped collection options and dividers are available in
the Build 145 Search recording.
[Build 145 filters](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Compact-Delivery/Interaction.mp4)
· [Build 146 compact filters](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Compact/Interaction.mp4)

The Build 145 comparison on iPhone 17 used the earlier signed app
source and the same local fixture. It reproduced an old Copy Link sheet
where a terminal media error still had a Copy Link button, the original
collection picker, the earlier Activity load and an All feed without
the reminder cue. The Build 146 replays show a Done-only recovery,
the cue above the ordinary canonical feed row even after offline
relaunch, a private leaf gone, and a redacted private root with its
comment still present.
[Build 145 comparison](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-145-Comparison/Interaction.mp4)
· [Build 146 reminder, Copy Link and private deletion](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Settled/Interaction.mp4)

The iPhone 17 shared-deletion replay verified that the author's body
was replaced by the attributed tombstone and that the surviving
participant reply remained visible within the thread.
[Shared deletion recording](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Shared-Deletion-Verified/Interaction.mp4)
· [Shared deletion screenshots and results](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Shared-Deletion-Verified/evidence.json)

The Collection picker and Rich Text were replayed in the same iPhone 17
recording. The picker retained one surface and kept the header in place
while children appeared. Header swipe dismissed after expansion.
The compact dark run verified the system's actual Reduce Motion
setting and repeated the same open, expansion and dismissal checks.
[Rich Text and Collection comparison](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Collection-Standard/Interaction.mp4)
· [Compact Reduce Motion and attachment browsing](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Native-Compact-Recheck/Interaction.mp4)
· [Canonical reminder-note motion](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Normal-Motion-Delivery/Interaction.mp4)

The old attachment-browse recording includes entry paging. The compact
Build 146 recording verifies a two-photo swipe in the viewer, that a
horizontal gesture leaves ordinary entry detail on the same entry, the
original list position after Back, and opening a cached private file
after offline relaunch.
[Build 145 attachment browsing](/Users/seanforquer/Documents/Codex/Kebab-Search-Motion-145-Evidence/Attachments-FinalSource/Interaction.mp4)

The Copy Link contract covered text, ordinary URLs in body text,
external link metadata, missing editor photo objects, and expired links.
The existing service still rejects some external link attachment
metadata with K1181. The blocked sheet offers Done in that case.
Valid registered photos and files, legacy-image promotion, offline
retry boundaries, and attachment authorization passed the invitation
service regressions. The current join event remains `member_joined`.
[State checks](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Copy-Link-State-Checks.log)
· [Invitation coverage](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Invitation-118-Regression.log)
· [Legacy media coverage](/Users/seanforquer/Documents/Codex/Kebab-Reliability-146-Evidence/Invitation-119-Regression.log)

The failed early native attempts remain in the evidence. They reproduced
three harness issues: an older login after fixture reseeding, gestures
aimed at the pre-entrance coordinates of a sheet, and a single-image
fixture preceding the two-photo gallery. The reruns used a fresh
account, waited for visible controls, and targeted the exact gallery.
The system Reduce Motion replay used a verified simulator preference
after a Settings helper missed the scrolled switch.

Physical installation, spoken VoiceOver, tactile haptic quality, and
physical notification delivery remain open checks for Build 146.
[Release status](MULTIPLAYER-STATUS.md)
