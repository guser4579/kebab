# Build 138 latency and reliability verification

The [audit](LATENCY-RELIABILITY-AUDIT.md) contains the Build 137 baseline,
event paths, product decision for direct alerts and timing budgets.
Build 138 keeps the approved private on-device alert presentation and
shortens the work before it.

## Application and native checks

The complete Debug suite passed **361** tests and the complete Release
suite passed **360**, each across **35** suites. The native Activity
scenario verified exact child routing, Back restoration, and independent
receipt state for the collaborators. The local instrumented run applied
Activity pages in 10–25 ms for the observed refreshes. The two exact
single-reply exposures were 453 and 492 ms. Their server read writes took
38 and 9 ms respectively on loopback. [Debug](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Debug-verified.xcresult)
· [Release](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Release-verified.xcresult)
· [Native Activity evidence](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Native-Activity-Verified/evidence.json)
· [Local timing log](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/activity-unified.log).

## Paired startup timing

Both runs used the same iPhone 17 simulator and fixture with a 1,500 ms
hold on the network feed. There were three cold samples per build. The
timer starts before the XCTest launch call and includes Xcode idle waits
and polling. The native recordings and accessibility checks showed
cached personal rows during revalidation, a confirmed empty state after
revocation and the existing retry state when no safe cache was available.

| Observable milestone | Build 137 | Build 138 |
| --- | ---: | ---: |
| First hittable cached row, median | 2,177 ms | 3,025 ms |
| First authorized shared row, median | 3,243 ms | 4,105 ms |
| Shared row plus hittable composer, median | 3,261 ms | 4,117 ms |
| First cached row offline, one observation | 2,908 ms | 3,420 ms |
| Feed requests during the three timed launches | 3 | 3 |
| Cold cacheless first-page payload on a 92-entry synthetic account | 108,874 bytes for 75 rows | 34,846 bytes for 24 rows |
| Device requests before a grouped local alert when a parent is needed | 4 | 2 |
| Configured post-group scan interval | 15 s | 5 s |

The paired harness measured slower end-to-end launches on Build 138.
The candidate's separate app-initialization-to-first-cached-view marker
was **565–637 ms**, median **569 ms**, across the three timed launches.
The baseline binary has no comparable internal marker. A startup
speedup and physical time to first frame remain unverified. The tests
did verify that the cached rows stayed available ahead of network
authorization and that each final cold launch made one initial feed request.
[Baseline timing and recording](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Baseline/Native-Quiet/evidence.json)
· [Candidate timing and recording](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Native-Quiet/evidence.json)
· [Candidate app markers](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/quiet-unified.log)
· [Authorized page size comparison](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/feed-page-benchmark.json).

The small iPhone simulator verified the cacheless retry state and access
revoked during hydration. The badge regression kept the count across
offline relaunch and lowered it after each exact read. The live-edge
regression kept the visible anchor for an existing shared move, counted
one genuine new entry and removed its staged copy after deletion.
[Cacheless and revocation evidence](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Native-Authorization-Verified/evidence.json)
· [Badge and offline evidence](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Native-Badge-Verified/evidence.json)
· [Feed live-edge evidence](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/Native-Scroll-Verified/evidence.json).

## Hosted and local contracts

Supabase project `bjhyaqjimicxtgulvnrl` recorded migration
`20270101050000_notification_latency_138.sql` as
`kebab_notification_latency_138_dd4fd05416ff`, ledger version
`20261231023749`. The additive RPC batches the already authorized receipt,
exact target and parent into one snapshot. Edge Function
`notification-dispatch` version **5** adds request and response timing
and a provider-aware token invalidation cutoff. The alert job scans every
**5 seconds**. The **45-second** grouping and one-minute badge scan
keep their existing rules.
[Migration ledger](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/migration-hosted.json)
· [Edge deployment](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/edge-deployed.json)
· [Active jobs](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/hosted-schedule.json)
· [Cron run health](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/hosted-cron-health.json).

Loopback verified comment, nested reply, reaction and join delivery groups,
deduplicated claims, exact target and parent context, read and revoked
receipt suppression, APNs correlation and expired-token handling.
The badge and reminder contracts passed for schedule materialization,
cancellation, grouping and multiple devices. The fixtures mock APNs.
[Notification contract](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/local-notification.log)
· [Badge and reminder contract](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/local-badges.log)
· [Reminder occurrence regression](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/local-reminders.log).

Hosted checks passed for exact presentation context, private reminders,
independent per-user counts, access revocation and Realtime isolation.
Connected recipient/outsider Realtime observations were **3/0** and **1/0**.
The first commit-to-observer samples were **285 ms** and **206 ms** measured
against the host wall clock. The tests removed all **seven** synthetic
accounts created by the two runs.
[Hosted latency contract](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/hosted-latency.log)
· [Hosted authorization](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Candidate/hosted-authorization.log).

## Signed build and TestFlight

Apple Distribution signed **1.0 (138)** from
`4bc5fd5ed57af69054e6f19de7851f50b91130fd` on `codex/latency-reliability-138`.
The exact export passed strict local signature and entitlement validation,
including production APNs and the remote notification background mode.
Apple accepted the upload at **9:53:58 p.m. ET** on December 30, 2026.
By **9:59 p.m. ET**, both groups showed **Testing** for the exact build.
Internal distribution was automatic. External distribution completed
TestFlight Beta App Review with automatic tester notification enabled.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Delivery/Verified/Kebab-1.0-138.xcarchive)
· [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Delivery/Verified/ipa-verification.json)
· [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Delivery/Verified/upload.log)
· [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Delivery/Verified/testflight-verification.json).

## Physical iPhone checklist

Use two authorized TestFlight accounts on physical iPhones and turn on
the app's iOS alert and Badges permissions. Record timing without
collecting message copy, device identifiers or tokens.

1. Background account B and post a comment as A. Record the committed
   action, Realtime receipt, provider request and response, visible iOS
   alert and badge. Repeat with an exact nested reply, a reaction to B's
   content and a genuine participant join. Compare compatible and mixed
   burst grouping with the 45-second budget.
2. Tap each delivered alert. Confirm the specific root and reply open,
   only eligible receipts are acknowledged, and Activity Center and
   the badge converge. Repeat with B foregrounded and check for duplicate
   presentation.
3. Schedule a personal reminder and cancel a separate future reminder.
   Confirm the first appears at its scheduled time with the established
   copy and target. Check its Activity Center receipt and badge. Repeat
   after turning Badges off and after switching accounts.
4. Cold launch on good and constrained networks, return to a warm and
   scrolled feed, then relaunch offline. Record cached frame, authoritative
   reconciliation and first interaction. Revoke access during hydration
   and confirm the existing authorization rules remove the target.
5. Try ordinary backgrounding and a user force-quit. Record delayed or
   missed wakes separately from provider acceptance. Reopen Kebab and
   verify current authorized activity and badge reconciliation.

A physical iPhone was unavailable for this pass. Simulator evidence and
provider responses cannot verify lock-screen delivery. Direct visible APNs
and attaching a raw badge snapshot need the product decision described in
the audit. iOS can delay or suppress the current protected wake.
[Apple background delivery behavior](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app).
