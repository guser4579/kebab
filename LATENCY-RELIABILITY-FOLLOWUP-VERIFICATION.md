# Build 138 follow-up verification

The [Build 139 comparison](DIRECT-ALERTS-139-VERIFICATION.md) measures
first visible cache and hydrated feed frames from these recordings and
records the approved direct-alert release.

The [audit](LATENCY-RELIABILITY-FOLLOWUP-AUDIT.md) records the APNs privacy
decision. The tested app behavior is Build 138. This pass produced audit
documents and verification evidence only.

## Controlled startup comparison

The unchanged Build 137 and 138 Debug simulator binaries came from
`cae319cac6306ae2b530644fff7f7e0627a77e8d` and
`4bc5fd5ed57af69054e6f19de7851f50b91130fd`, respectively. The XCTest
harness came from `906bef203e33c85ac769a620833321c9fef5dda3`.
Xcode 27.3 (27C47) drove one iPhone 17 simulator on iOS 26.5 (23F77).
All four legs used the same synthetic account, seed, light appearance,
test case, screen recorder and loopback network. The first untimed launch
in each leg warmed the app data. The timed launches terminated the app
with that cache retained, used a 1,500 ms fixture response hold and ran in
order 137 → 138 → 138 → 137. Each leg measured three online cold launches
and one offline cold launch. Other simulators remained booted. These four legs ran serially with
no concurrent builds or tests launched by this audit.

| Milestone or proxy | Build 137 median / p95 | Build 138 median / p95 |
| --- | ---: | ---: |
| OS launch job → initial scene, RunningBoard to SpringBoard | 84 / 92 ms | 79 / 86 ms |
| XCTest launch → automation setup begins | 100 / 110 ms | 90 / 100 ms |
| XCTest launch → first cached row query begins | 1,585 / 1,620 ms | 2,210 / 2,630 ms |
| XCTest launch → first hittable cached row | 1,728 / 1,891 ms | 2,402 / 2,834 ms |
| OS launch job → selective feed response at fixture | 2,696 / 2,796 ms | 2,648 / 2,676 ms |
| Fixture request → response, including the 1,500 ms hold | 1,609 / 1,714 ms | 1,611 / 1,620 ms |
| XCTest launch → authorized shared row observed | 2,837 / 3,877 ms | 3,504 / 3,940 ms |
| XCTest launch → reconciled shared row and hittable composer | 2,848 / 3,889 ms | 3,517 / 3,956 ms |
| App init → cached feed view task | Unavailable | 492 / 519 ms |
| App feed response → reconciliation logged | Unavailable | 14 / 22 ms |

Nearest-rank p95 is the maximum at six online samples per build. The OS
milestone ends at initial scene creation. The cache and composer rows are
accessibility hit-test proxies and do not establish the first compositor
frame or the first accepted user input. Likewise, the fixture response is
a server-side boundary and the shared row is an observed reconciliation
proxy. Both builds issued **six** feed requests in the six timed launches.
Offline XCTest times were 2,762 and 2,780 ms on Build 137, and 3,412 and
3,525 ms on Build 138. All four offline launches showed cached personal
content and kept the shared fixture out of the feed.

The earlier 2,177 → 3,025 ms result repeated in direction with a smaller
674 ms cached-hit median gap. The first row query itself started 625 ms
later on Build 138. OS launch-to-scene and the fixture request timings did
not regress in the paired run. The 492 ms internal Build 138 marker and
the roughly one-second XCTest polling steps show why the hit-test result
cannot identify a rendering regression on its own. The current evidence
locates the wait primarily before the first XCTest query. It does not
attribute it to cache decode, rendering, instrumentation, Realtime, badge
reconciliation, notification registration or a specific startup task.
Build 137 lacks a comparable internal marker.

[Per-sample UTC timestamps and derived statistics](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/matched-metrics.json)
· [Build 137 first leg recording](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/A1/Interaction.mp4)
· [Build 138 first leg recording](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/B1/Interaction.mp4)
· [Build 138 second leg evidence](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/B2/evidence.json)
· [Build 137 second leg evidence](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/A2/evidence.json).

### Rendered startup

The inspected cold-launch strips show Build 137's centered initial-session
loading mark and Build 138's initial launch surface resolving into real
personal rows with the composer. In both strips, the personal row stays
visible when the authorized shared row appears beneath it. Build 138 still
has a scene-to-feed transition. The blank launch surface, fade and restored
rows are visible in the recording. Recording time is relative to each clip
and has no shared process-start timestamp, so the strips cannot establish
a paired first-pixel median or p95. These are normal-size light-mode launches
with synthetic text and do not certify absence of flashes on other paths.

[Build 137 sampled video frames](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/A1/Cold-launch-frames.png)
· [Build 138 sampled video frames](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/B1/Cold-launch-frames.png)
· [Build 138 offline screenshot](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/B1/attachments/FD171FB4-EE70-4A68-A848-3E4068D52F33.png).

## Regression results

- The whole Debug suite passed **361** tests in **35** suites.
  [Debug result](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/Debug.xcresult).
- The whole Release suite passed **360** tests in **35** suites.
  [Release result](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/Release.xcresult).
- The matched cached startup/offline scenario passed **four** times.
  The dark cacheless scenario passed after resetting the test simulator's
  retained session and restoring the fixture network. Its earlier runs
  exercised the wrong cached session and then could not sign in with the
  fixture left offline. The final captures show the retry state and the
  confirmed empty state after revoking the only accessible entry during
  hydration.
  [Native result](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/Cacheless-Verified/evidence.json)
  · [Recording](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/Cacheless-Verified/Interaction.mp4).
- The three existing loopback contracts passed for authorized and revoked
  claims, comment/reply/reaction/join grouping, mocked APNs, token
  invalidation, per-account badge reconciliation and private due reminders.
  [Notification](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/local-notification.log)
  · [Badge](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/local-badge.log)
  · [Reminder](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/local-reminder.log).
- Both fresh hosted runs and their bounded retries were rate-limited by
  Supabase Auth (HTTP 429) before completing. Cleanup was verified for all
  **14** synthetic accounts across those attempts. The [prior Build 138
  hosted pass](LATENCY-RELIABILITY-VERIFICATION.md#hosted-and-local-contracts)
  is the most recent completed run.
  [Hosted notification retry](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/hosted-notification-retry.log)
  · [Hosted authorization retry](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/hosted-authorization-retry.log).

## Event timing coverage

| Stage | Evidence |
| --- | --- |
| Build, device, lifecycle and network | The simulator run manifest and fixture establish the above conditions. The timed launches read preseeded data and did not create a new notification event. |
| Event creation and database commit | The startup comparison has no per-launch event creation or commit by design. Hosted verification exercises fresh events using test accounts. It reports commit-to-observer deltas where available. It does not join those stages to physical alert delivery. |
| Realtime observation | The fresh hosted runs did not complete. Prior Build 138 authorized recipient/outsider observations were 3/0 and 1/0, with first commit-to-observer samples of 285 and 206 ms respectively. These are earlier hosted observations, separate from current simulator timings. |
| APNs request and provider response | The existing dispatcher emits UTC `apns_request` and `apns_response` with a request ID and status. The local dispatcher contract substitutes a provider. No real provider request was paired to a phone or UI event in this audit. |
| UI render, badge application and exact read | Per-launch UTC timing JSON includes Build 138 view-task and diff timestamps and the XCTest observation boundaries. Wall-clock badge writes and exact read receipts were not measured during the startup comparison. The [prior Build 138 record](LATENCY-RELIABILITY-VERIFICATION.md) contains loopback exact exposure and read-write timings. |
| Physical delivery | No physical iPhone was connected. Device receipt, banner display, badge display latency, and delayed-delivery behavior after switching accounts remain unverified. |

Use synthetic content for physical timing captures. Record UTC event,
commit, Realtime, provider-request, provider-response, device-observation,
display, badge and exact-read times separately. Use an opaque test attempt
identifier and the provider request ID to correlate across stages. Keep
private text, account and content identifiers, device tokens and credentials
out of exported timings. Record unavailable stages explicitly. Provider
acceptance and local scheduling are distinct from actual banner display.

## Physical iPhone checklist for Sean

Use two consenting fixture collaborators plus an unrelated test account on
the same iPhone for the account-switch scenarios. Record the TestFlight
build and source, iOS version, network, Focus and notification permission
settings and app lifecycle. Use synthetic content in recordings. Record
provider acceptance and first observed banner separately.

1. With Kebab backgrounded, send a comment and then a nested reply in
   separate eligible groups. Repeat with emoji reaction and participant join.
   Verify the intended recipient gets one alert per group. Check the
   corresponding Activity row, bell and badge, then repeat after locking
   the phone. Repeat with previews enabled and disabled at the iOS level.
2. Schedule a personal due reminder while backgrounded. Confirm delivery,
   private occurrence and route to the correct entry. Confirm no
   collaborator gets the reminder and cancel/reschedule behavior remains
   correct.
3. Compare icon count against the current account's unread projection.
   Launch and return without viewing the target and confirm unread state
   persists. Tap the alert, view the exact target and verify the Activity
   row, bell and badge reconcile. Repeat with Badges disabled.
4. Queue shared activity for account A. Disconnect the network, sign A out
   and check that its badge and notification history clear. Attempt to sign
   B in on reconnect, then allow a delayed A delivery. Also switch accounts
   after provider acceptance and revoke access after acceptance. Check the
   lock screen, notification history, badge, tap route and B's feed.
   Compare the observed behavior with the approved alert policy.
5. Record cache-heavy and cacheless cold starts, warm return and offline
   relaunch, then reconnect. Track first meaningful personal frame, first
   accepted input, initial response and stable reconciled feed. Check for
   empty/loading flashes, movement of the anchor, protected rows and
   duplicated entries.

## Release

Build **1.0 (138)** was last confirmed Testing in both `kebab-beta` and
`kebab-beta-ext` in the [Build 138 release record](LATENCY-RELIABILITY-VERIFICATION.md).
This audit made no backend, runtime or App Store Connect changes. Signing,
archive and a new TestFlight build are deferred at the privacy decision.
