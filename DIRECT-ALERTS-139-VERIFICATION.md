# Build 139 direct alerts and startup verification

Build 139 enables direct generic APNs for opted-in installations. The
payload contains the alert title “New activity in Kebab”, an ordinary
notification sound and an opaque route. The worker omits preview text,
actors, account identifiers and badge values. Foreground iOS presentation
is suppressed for these alerts. Kebab's Activity Center and feed retain
their authorized presentation. The open app continues to present due
reminders using the existing in-app treatment.

## Delivery contract and deployment

- SQL migration `20270101060000_direct_alerts_139.sql` introduces
  login-bound installation opt-in, one job per existing group, a durable
  per-device send record, and owner-only reminder invalidation. The route
  RPC requires the current account, installation and login binding and
  checks the exact canonical receipt again. The opaque route can resolve
  only while current access permits it.
- SQL migration `20270101061000_direct_alert_activation_139.sql` keeps the
  post-commit endpoint in a private operations table. The hosted role
  rejected setting a custom database parameter. No reusable dispatcher
  credential is stored in the async HTTP queue.
- Hosted ledger versions are **20261231152635** and **20261231152755**.
  `notification-dispatch` is active at version **8**. The existing five-second
  scanner is reserved for legacy clients. The normal modern path queues
  after commit and dispatches as soon as the existing 45-second group is
  due. The minute job recovers missed handoffs, processes definitive
  eligible retries and materializes due reminder occurrences for which a
  modern installation is enrolled. Reminders have no 45-second group.
- Definitive token rejection retires the matching registration only
  through the original queue's cutoff. The worker acknowledges an empty
  PostgREST response correctly. A retryable explicit provider rejection
  uses the same delivery route and respects the existing expiration.
  Ambiguous transport outcomes leave the activity in the inbox and do
  not authorize a second alert.
- The alert and badge wake are separate. The app ignores an old login's
  badge wake, clears the icon before explicit sign-out, and applies the
  current session's authorized unread count. A delayed generic banner can
  remain after switching accounts. Tapping it checks the active account
  and refreshes that account if the route is stale. The alert itself
  cannot set a badge.
- This build delivers synced reminders remotely on push-enabled installs.
  It clears the previous local requests before registering for direct
  delivery. A reminder that has never synced cannot alert remotely while
  the app and device stay offline. Its schedule and note remain in the
  local store and reconcile on reconnect. Builds without direct alert
  opt-in keep their existing reminder delivery.

[Hosted migration](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/migration-hosted.json)
· [Activation migration](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/activation-hosted.json)
· [Worker](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/edge-verified-deployed.json)
· [Active recovery schedule](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/direct-job-active.json).

The live synthetic comment reached **2** Realtime observations for its
recipient and **0** for the outsider. The fixture write was sent at
15:32:03.566 UTC and returned at 15:32:03.906 UTC. The job was enqueued at
15:32:03.847 UTC and reached the post-commit worker at 15:32:04.167 UTC.
The worker claimed it **345 ms** after the 45-second group closed. Apple
rejected the intentionally invalid fixture token. The final worker
removed that registration and preserved the authorized unread count.
All three fixture accounts were cleaned up. These timings verify the
server path through APNs. No physical delivery was observed.
[Hosted smoke](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/hosted-direct-alerts-verified.log)
· [Provider requests and responses](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/hosted-provider-verified.json).

## Startup latency

The matched Build 137 and 138 inputs are the existing serial 137 → 138 →
138 → 137 simulator runs. Build 139 repeated two legs with the same
iPhone 17 on iOS 26.5, synthetic seed shape, app launch action, XCTest
boundaries and 1,500 ms fixture hold. Each build has six online cold
samples. Nearest-rank p95 is the maximum. Native pixels were analyzed
independently by reading the first legible cached and shared rows in
the recordings, from the first full-screen app launch surface. This
video clock is distinct from the OS and XCTest clocks.

| Milestone (ms) | Build 137 median / p95 | Build 138 median / p95 | Build 139 median / p95 |
| --- | ---: | ---: | ---: |
| RunningBoard launch job → SpringBoard initial scene | 84 / 92 | 79 / 86 | 78 / 87 |
| Full-screen launch surface → visible cached row | 835 / 1,183 | 750 / 812 | 789 / 837 |
| Full-screen launch surface → visibly reconciled feed | 2,494 / 2,672 | 2,464 / 2,483 | 2,450 / 2,495 |
| Fixture request → response with controlled hold | 1,609 / 1,714 | 1,611 / 1,620 | 1,596 / 1,612 |
| XCTest launch → first accessibility query begins | 1,585 / 1,620 | 2,210 / 2,630 | 2,275 / 2,560 |
| XCTest launch → hittable cached row | 1,728 / 1,891 | 2,402 / 2,834 | 2,472 / 2,795 |
| XCTest launch → authorized row and hittable composer | 2,848 / 3,889 | 3,517 / 3,956 | 3,596 / 3,919 |

The matched recordings show that Build 138's visible cached feed was
faster than Build 137's, even though XCTest hit-testing reported a
674 ms regression. About 625 ms of that difference accrued before
XCTest issued its first accessibility query. Cache decoding, network
response and video frames give no support for changing the feed layout or
authorization state machine to improve the XCTest number. The comparison
does not isolate a particular XCTest idling mechanism or quantify the
minimum possible input time. The added coordinate-touch scenario opens
the cached entry while the network is unavailable, then returns and
reconciles after reconnect. It logged accepted input 2,725 ms after app
initialization in that run. This is a tested touch time, not a measured
earliest interactive frame.

| Build 139 stage from OS launch job (ms) | Median / p95 |
| --- | ---: |
| App initializer marker | 343 / 354 |
| Cache read begins | 551 / 566 |
| Cache read completes | 553 / 568 |
| Cached feed model available | 554 / 569 |
| SwiftUI authenticated scene appearance | 751 / 766 |
| Cached view task | 859 / 875 |
| First visible-anchor layout callback | 892 / 910 |
| Hydration starts | 1,046 / 1,077 |
| Initial badge reconciliation | 1,388 / 1,640 |
| Hydration response received | 2,674 / 2,690 |
| Stable diff applied | 2,681 / 2,695 |

The older binaries do not expose those same internal boundaries.
Realtime subscription setup and Activity Center page rendering were not
timed in the matched fixture. The live hosted Realtime sample above
measures event commit to observation with two accounts in isolation.
The app retains privacy-safe stage markers for those operations.

[Historical matched XCTest measurements](/Users/seanforquer/Documents/Codex/Kebab-Latency-Followup-Evidence/matched-metrics.json)
· [Baseline video frames](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/baseline-frames.tsv)
· [Candidate timing JSON](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/candidate-metrics.json)
· [Rendered frame and stage medians](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/startup-milestones.json)
· [Inspected startup frames](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/native-startup-strip.png)
· [Native cold recording](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/C1/Interaction.mp4)
· [Offline touch and reconnect recording](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Native-Touch/Interaction.mp4).

## Regression and signed artifacts

| Verification | Outcome |
| --- | --- |
| Full Debug app suite | 362 passed across 35 suites |
| Full Release app suite | 361 passed across 35 suites |
| Loopback service contracts | Generic alert payloads, preserved legacy wake behavior, exact targets, provider failure and deduplication, stale route isolation, independent badges and private reminders passed |
| Hosted | Direct post-commit dispatch and APNs invalid-token retirement passed. Activity authorization and canonical badge/reminder regressions passed. Recipient/outsider observations were 2/0, 1/0 and 3/0. All authorized fixture account cleanups completed. |
| Native | Both cold-start/offline legs, an offline coordinate touch and reconnect, and the cacheless revocation scenario passed. Dark Accessibility Large and system Reduce Motion scenarios passed and their rendered captures were inspected. The clean simulator badge run showed 2 unread before and after offline relaunch, 1 after the first exact read and no badge after the second. |

[Debug result](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Debug-final.xcresult)
· [Release result](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Release.xcresult)
· [Hosted authorization](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/hosted-authorization.log)
· [Hosted badge and reminder contract](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/hosted-badge.log)
· [Dark Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Native-Accessibility/Tests.xcresult)
· [Dark Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Native-Reduce-Motion/Tests.xcresult)
· [Offline touch screenshot](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/native-offline-detail.png)
· [Cacheless authorization](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Native-Authorization/evidence.json)
· [Clean native badge verification](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Native-Badge-Clean/evidence.json).
The reused simulator's SpringBoard badge assertion did not see the icon
value. The same build and test passed on a clean simulator, including
all five requested Home Screen and offline/read states.

The signed source is `0240bed71ff4ef678ea9c70df14d97309048a7d6` on
`codex/direct-alerts-139`. The native app code at that commit matches
the simulator source `5d8743c`. Strict signing validation confirmed
`com.sean.kebab` version **1.0 (139)**, team **CPAS7LJ7Q5** and the
production APNs and remote-notification capabilities. Xcode completed the
upload. App Store Connect showed the build **Testing** in both
`kebab-beta` and `kebab-beta-ext`.

[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Delivery/Kebab-1.0-139.xcarchive)
· [Export hash](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Delivery/ipa-sha256.txt)
· [TestFlight group evidence](/Users/seanforquer/Documents/Codex/Kebab-Direct-Alerts-139-Evidence/Delivery/testflight-verification.json)
· [TestFlight release status](MULTIPLAYER-STATUS.md).

## Device checklist for Sean

Use a signed TestFlight build and fixture content. Confirm alerts and
Badges are enabled in iOS Settings. Record the build, device, iOS version,
network, Focus state and whether Kebab was active, backgrounded or
terminated. Record provider acceptance separately from the phone's banner.

1. Background or terminate Kebab and generate a comment, a nested reply,
   an emoji reaction, a participant join and a due reminder. Use separate
   groups when verifying individual events. Confirm the system displays
   the same generic title with no notes, names or entry text. Confirm
   no second alert follows the badge wake.
2. Tap fresh alerts and verify the exact entry, reply, reaction target
   or reminder opens. Confirm the badge agrees with unread Activity after
   reconciliation and changes only under the existing exact-read rule.
   Repeat in the foreground and confirm the standard in-app presentation.
3. Queue activity for account A, sign out and verify the icon clears.
   Sign in to B and let B's unread count settle. Repeat with the device
   briefly offline to allow a delayed A alert. Tap it on B and confirm
   B stays in its own feed/Activity, with no A data or badge restoration.
   Repeat with Badges disabled and with iOS preview settings changed.
4. Record a cache-heavy cold launch, cacheless cold launch, warm return
   and offline relaunch followed by reconnect. Confirm cached personal
   content is usable before authorized network hydration, with no empty
   flash or scroll jump. Confirm revoked shared content stays out.
