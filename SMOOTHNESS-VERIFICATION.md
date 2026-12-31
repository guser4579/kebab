# Build 140 smoothness verification

Signed application source `3a391c5506add4d03cdb53dc103bef1f805c5f1c` on `codex/smoothness-140`.
Subsequent verification-target changes exercise sign-out, foreground recovery and compact
collection scrolling against that binary.
The comparison used the preserved Build 139 simulator binary and Build 140 from the updated
runtime source. Both ran on iOS 26.5 on the same iPhone 17 simulator. Fixture responses delayed
reaction reads by 4 seconds and exact preview reads by 3.2 seconds. The numbers describe
behavior under those controlled conditions.

## Recorded results

| Cold path on iPhone 17 | Build 139 | Build 140 |
| --- | ---: | ---: |
| First visible reply body after the first legible thread header | Same sampled frame | 4.062 s |
| Replies and reaction fully visible after that header | 5.667 s | 4.062 s |
| Maximum observed vertical displacement of the next reply | 40.2 pt | 0 pt |
| Post-render geometry shifts for the next reply | 1 | 0 |
| Reaction row insertions after the first visible reply | 1 | 0 |
| First visible grouped Activity row after the first legible Activity header | Same sampled frame | 3.210 s |
| Exact expanded Activity child preview after that header | 4.946 s | 3.739 s |
| Maximum observed vertical displacement of the lower Activity child | 17.2 pt | 0 pt |
| Post-expansion geometry shifts for that child during hydration | 1 | 0 |
| Full-screen reloads visible within either cold presentation | 0 | 0 |

The Activity interval includes the scripted accordion tap. On warm return, Build 139 reproduced
the incomplete expanded child row after the tester reopened the group. Build 140 kept the
group expanded and exact previews visible with its first observed destination frame. The warm
thread showed its already-known reaction in both builds.

Measurements came from resolved native video frame timestamps and OCR geometry for synthetic
markers. The stopwatch starts at the first legible destination header in the recording. The
input diagnostic uses its own clock. A separate native coordinate-touch scenario opened a
cached feed entry while offline before revalidation. In that sample, the cached feed became
visible 1,097 ms after the recorded launch surface appeared. The app logged the injected touch
3,065 ms after its launch marker. The recorder can omit
unchanged frames, so reported timestamps are sample observations. Intentional expansion of
an accordion and the one-time placeholder-to-content transition are outside the post-hydration
shift counts. The thread and Activity headers remain visible during the cold wait.

| XCTest milestones from the navigation action | Build 139 | Build 140 |
| --- | ---: | ---: |
| Thread first queried reply / verified complete | 1,902 / 6,083 ms | 4,883 / 6,062 ms |
| Activity first queried child / verified complete | 3,285 / 5,404 ms | 5,461 / 6,642 ms |

XCTest query readiness depends on query order and idle checks. The Build 140 snapshots already
contain the exact chip or preview at each first measured row. The extra verification query still
takes time. Cold render waits for related authorized data while the preserved layout is visible.

- [Native thread frame comparisons](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/native-thread-frames.png)
  · [Build 139 recording](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Baseline-Native/Interaction.mp4)
  · [Build 140 recording](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Thread/Interaction.mp4)
  · [Screenshot comparison](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/thread-visual-comparison.png).
- [Native Activity frame comparisons](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/native-activity-frames.png)
  · [Build 139 recording](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Baseline-Activity/Interaction.mp4)
  · [Build 140 recording](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Activity/Interaction.mp4)
  · [Screenshot comparison](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/activity-visual-comparison.png).
- [Frame measurement source](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/measure-smoothness-frames.swift)
  · [Build 140 thread samples](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Thread/frames.json)
  · [Build 140 Activity samples](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Activity/frames.json).

## Regression coverage

| Verification | Result |
| --- | --- |
| Complete Debug suite | 364 tests passed across 35 suites |
| Complete Release suite | 363 tests passed across 35 suites |
| New Activity model tests | Exact preview publishes with the page. Failed revalidation keeps an authorized preview, successful withdrawal replaces it with a safe fallback and account change/revoke fences it off. |
| Thread and Activity first/warm views | Both matched native cases passed. Dark mode, light mode and a separate system Reduce Motion thread run captured. |
| Exact notification target, Back, authorization | Native exact nested and first replies retained their independent read states and restored the Activity anchor. The cacheless offline/retry scenario hid shared content after revocation during hydration. |
| Offline persistence and account isolation | Confirmed personal reaction rendered after killing and relaunching the app with the local gateway offline. Native sign-out and sign-in as another account kept the previous account's private entry and chip out of the feed. |
| Unknown reaction recovery | A cached entry opened and stayed usable offline with a reserved reaction slot. Foreground revalidation replaced the slot with its real chip without moving the action row. The loopback fixture does not emit a system network-path change, so the test drives the app's foreground event. |
| Search | The old-entry result opened its exact entry, Back restored its query and the result was still retrievable offline after relaunch. |
| Collection navigation | Parent and subcollection switches, long breadcrumbs, the selector with a visible keyboard and independent entry metadata navigation passed on iPhone 17. |
| Small layout, Accessibility Large and media | Dark grouped previews passed on iPhone SE (3rd generation), including multiline previews and Back. The same device exercised a link card with wrapped chips, private photo context and nested reply navigation. The first photo attempt needed its synthetic fixture seeded. The rerun passed. |
| Hosted authorization | Three synthetic users. Previously delivered Activity and content signals became unreadable after revoke. Recipient/outsider Realtime observations were 1/0. |
| Hosted reaction and reminder contract | Four isolated accounts. Recipient/outsider observations 1/0. All fixture accounts cleaned up. |
| Hosted native Realtime | Focused reply inserted once with an unchanged heading anchor. An independently written reaction appeared while scrolling with an unchanged post anchor. Both probes observed 1/0 recipient/outsider Realtime events and cleaned up all fixtures. |

[Debug result](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Debug-Final.xcresult)
· [Release result](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Release-Final.xcresult)
· [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Reduce-Motion/Interaction.mp4)
· [SE Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-SE-Accessibility/Interaction.mp4)
· [SE photo context](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-SE-Media-Retry/Interaction.mp4)
· [SE link card](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-SE-Link/Interaction.mp4)
· [Small-screen and offline captures](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/small-screen-and-offline.png)
· [Offline confirmed reaction](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Offline/Interaction.mp4)
· [Offline input and reconnect](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Offline-Touch/Interaction.mp4)
· [Native account switch](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Account-Switch/Interaction.mp4)
· [Unknown reaction recovery](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Unknown-Reaction-Retry/Interaction.mp4)
· [Search and offline relaunch](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Search/Interaction.mp4)
· [Parent and subcollection navigation](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Collection-Navigation/Interaction.mp4)
· [Revocation during hydration](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Revocation/Interaction.mp4)
· [Exact Activity targets and read state](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Exact-Activity/Interaction.mp4)
· [Hosted authority](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/hosted-authorization.log)
· [Hosted reactions and reminders](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/hosted-reactions.log)
· [Hosted native reply](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Hosted-focus/Interaction.mp4)
· [Hosted native reaction](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Hosted-reactions/Interaction.mp4).

[Content-free iPhone 17 milestones](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/native-iPhone17-latency.log)
· [Content-free hosted native milestones](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/native-hosted-latency.log).

## Boundaries and follow-ups

Shared thread bodies and exact Activity previews stay in account-scoped session memory.
An owner-only snapshot supports personal offline use. A true offline cold launch shows the
existing safe projection of shared Activity. Source records are reauthorized on reconnect.
A reaction still awaiting its first result can reserve one line before wrapping is known.
A genuinely new reaction can expand the wrap or remove its final row. Exceptional latency
can hold a cold placeholder up to the foreground hydration deadline.

The candidate logs stage, elapsed milliseconds and counts with no content, preview text,
tokens, entry identifiers or account identifiers. The exported native evidence uses
synthetic fixtures. Native timings cover the thread, Activity and offline startup paths above.
Physical iPhone timing, spoken VoiceOver and physical push feedback remain unverified.
The supplemental collection-edit probe on iPhone SE remains inconclusive. The scripted editor
sometimes recorded a different marker from the one it entered, and an older binary comparison
stopped at the loopback sign-in step. The independent collection-navigation probe passed.
[Supplemental edit probe](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Final-Fresh-Collection-Edit/Tests.xcresult)
· [Baseline sign-in attempt](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Baseline-Collection-Edit/Tests.xcresult).

## Signed artifact

Xcode archived and exported version **1.0 (140)**. Strict signature validation confirmed
`com.sean.kebab`, team `CPAS7LJ7Q5`, the production APNs entitlement and the existing remote
notification capability. This build contains client changes. Hosted verification used
the existing backend.

Apple accepted the upload on December 31, 2026 at **11:38:14 a.m. ET**.
App Store Connect showed **Complete** and the exact version **1.0 (140)**
as **Testing** in both `kebab-beta` and `kebab-beta-ext`. External availability
was verified on the group page after TestFlight Beta Review submission.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/Kebab-1.0-140.xcarchive)
· [Signed app identity](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/signed-build.json)
· [Export checksum](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/ipa-sha256.txt)
· [Apple upload log](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/upload.log)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Smoothness-140-Evidence/Delivery/testflight-verification.json)
· [Verification audit](SMOOTHNESS-AUDIT.md).
