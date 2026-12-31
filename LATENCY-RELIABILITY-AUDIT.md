# Kebab Build 138 latency and reliability audit

Baseline `codex/app-icon-badges-137` at `671a1e7e8ee01b0ee615280a8d58c1dbd8b5fdef`.
Build 137 signed source is `cae319cac6306ae2b530644fff7f7e0627a77e8d`.
Reviewed the [engineering guide and Design Standards](KEBAB-ENGINEERING-GUIDE.md),
[Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md),
[Multiplayer Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md),
[autonomy audit](AUTONOMY-GAP-AUDIT.md), [implementation plan](AUTONOMY-IMPLEMENTATION-PLAN.md),
[bug audit](BUG-AUDIT.md), [notification discovery](NOTIFICATION-DISCOVERY.md),
and [badge implementation](APP-ICON-BADGE-137-VERIFICATION.md). The separately
named Vault Design Standards document remained unavailable. The existing
Kebab surfaces and engineering standards governed this pass.

## Baseline and measurement limits

The unchanged Build 137 simulator binary ran on an iPhone 17. A loopback
fixture held the authorized feed response by 1,500 ms during three cold
relaunches. Timing starts immediately before XCTest launches the app.
The samples include XCTest polling, so they measure observed milestones
and can overstate time to a presented frame. The composer was hittable at
the end of each shared-row check.

| Milestone | Build 137 baseline |
| --- | --- |
| Cold relaunch to first hittable cached personal row | 1,960–2,290 ms, median 2,114 ms |
| Cold relaunch to authorized shared row with a hittable composer | 3,047–3,361 ms, median 3,233 ms |
| Offline cold relaunch to the cached personal row | 2,850 ms, one sample |
| Authorized page response in the injected delay scenario | 1,612–1,653 ms at the loopback proxy, median 1,634 ms |
| Group enqueue to dispatch scan eligibility | 45 s, the approved grouping interval, plus up to 15 s to the next configured scan |
| APNs request to provider response and provider acceptance to iOS delivery | Unmeasured on Build 137. Historical provider acceptance is not device delivery. |
| Exact activity exposure | 450 ms of sustained target visibility before acknowledgement is eligible, plus the durable write |

The hosted database has 11 active accounts. Its badge job runs once a minute.
Hosted synthetic Realtime samples, startup comparison, exact receipt timing
and physical measurement gaps are tracked in the
[verification record](LATENCY-RELIABILITY-VERIFICATION.md).
[Baseline simulator recording and manifest](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Baseline/Native-Feed/evidence.json)
· [Baseline launch and request timings](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Baseline/Native-Feed/tests.log)
· [Read-only hosted catalog](/Users/seanforquer/Documents/Codex/Kebab-Latency-Reliability-138-Evidence/Baseline/hosted-preflight.json).

## Event paths

| Trigger | Canonical commit and fan-out | Presentation, badge and acknowledgement |
| --- | --- | --- |
| Shared comment or nested reply | The shared reply write commits its exact content, immutable activity event, eligible per-user receipts and scoped Realtime signals. The receipt trigger places eligible activity in a delivery group. | The feed patches the known root without counting it as a new entry. Activity resolves the exact preview. The group uses a single eligible receipt as the navigation target. Visible exact content is acknowledged after 450 ms. |
| Reaction | A desired-state write changes the exact content/actor/emoji and signals authorized participants. Only the eligible content author receives a reaction receipt. Withdrawal and replay honor the existing deduplication. | Reaction chips and the author's Activity snapshot revalidate independently. A grouped wake is eligible under the existing policy. The unread projection excludes withdrawn activity. |
| Participant join | First active membership commits the join event and eligible per-user receipts. Link management alone generates no meaningful activity. | Realtime reconciles access and refreshes the canonical root as an existing row. The group and badge count use the viewer's eligible join receipt. |
| Due reminder | iOS schedules the local calendar notification at the chosen time. The existing database materializer inserts the durable eligible occurrence during sync or the badge scan. | Calendar delivery uses the approved local copy and exact tap routing. It does not wait for APNs or a quiet wake. Eligibility, privacy, cancellation and per-occurrence acknowledgement stay with the existing reminder path. |
| Read, dismissal, snooze or revoked access | The existing receipt and membership writes determine the current authorized projection. Swift applies its durable queue and responds to viewer-scoped signals. | The bell and badge reconcile the absolute count. A subsequent badge wake carries only the login binding. Protected content is reauthorized on tap or removed on a confirmed access change. |

The visible-alert worker sends an opaque 135 background wake after a durable
claim. Build 137 woke the app, claimed the group, fetched the target, fetched
the parent when needed and separately re-resolved the receipt before asking
iOS to display a local alert. That adds up to four device requests after an
OS-controlled wake. The badge worker uses the same authenticated dispatcher
but has its own route, schedule and count projection.

## Findings and implementation

- Launch entered an asynchronous session gate even for the SDK's valid
  local session. Feed construction loaded a legacy file eagerly, and
  repeat refreshes rewrote unchanged personal page snapshots. The app
  now mounts a valid local session immediately, reads the legacy file only
  as a fallback and skips unchanged writes. Expired or definitively
  rejected sessions retain the existing authentication policy.
- A cacheless feed requested up to 75 rows before rendering. The first
  uncached All request now uses 24 with the same authorization, ordering
  and keyset. A confirmed empty response still owns the actual empty state.
  Cached personal content remains visible during authorized merging.
  Protected shared content remains absent from persisted snapshots.
  Related media loading stays asynchronous.
- A Realtime channel catching up only on its first subscription left
  later subscription gaps to periodic refresh. The subscription transition
  now schedules authorized catch-up after reconnect. Badge and receipt reads
  can proceed in parallel with exact content refresh. The ordinary periodic
  feed read can share an active fetch. Access changes keep their own
  invalidation and follow-up behavior.
- Keep the 45-second grouping, exact receipt checks and current presentation.
  Reduce the residual dispatcher check interval to five seconds. After the
  group claim, one authorized snapshot replaces separate target, parent and
  receipt reads. The worker logs request ID, response/status and elapsed
  time. A 410 invalidation respects the provider timestamp and a local cutoff.
  The separate badge job keeps its existing behavior.
- Logs carry stages, times, counts of fetched rows, provider status and
  ephemeral APNs request IDs. They exclude account, entry, receipt and
  device identifiers, badge totals, tokens and private copy. A wake callback,
  local notification scheduling and a user tap are separate observations.
  A provider HTTP 200 proves acceptance only.

### Direct-alert decision

The approved grouped alert uses an authenticated actor name, ownership copy
and an exact private preview. A direct APNs alert can be presented by iOS
after content access or the device's Kebab account changes. A raw
`aps.badge` can also apply an earlier account's count. A notification
extension still needs an alert fallback when it has no time, connectivity
or valid account. The current authorization and copy decisions leave that
fallback unapproved. Build 138 retains the protected wake path and its
limitations. Switching to direct alerts requires a product decision about
the generic lock-screen copy, badge fallback and treatment of delayed alerts
after a login change. [Apple APNs request behavior](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)
· [Apple background delivery behavior](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app).

The smallest direct pilot to review is a content-free alert generated from
the authorized outbox, with an opaque route and the existing account-bound
badge reconciliation. It would require accepting a generic alert after a
missed wake or account change. Actor names, previews and badge totals would
still require current authorization before presentation.

## Budgets for the next device pass

These targets describe Kebab-controlled work on a supported physical iPhone.
They are product budgets and the simulator and synthetic results are separate
evidence.

| Scenario | Target |
| --- | --- |
| Cold launch with an authorized personal cache | First meaningful frame within 500 ms of app initialization and usable controls within 750 ms on a good connection or while offline with a usable local session. |
| Cold launch with no authorized cache | Existing first-load feedback immediately after session resolution. First authorized window within 1.5 s on a good connection. With delayed transport, retain the cache or loading feedback until an authorized response or actionable retry. |
| Warm resume, poor network and reconnect | Keep the mounted feed and scroll anchor. Apply the authorized diff on response. Aim to reconcile on the first successful round trip after subscription recovery. |
| Realtime and Activity | Commit to connected recipient observation within 750 ms on a good connection. Apply the authorized Activity change and badge within another 500 ms once the fetch returns. Use eventual convergence after reconnect on poor connections. |
| Exact activity read | 450 ms of meaningful exposure. Target server acknowledgement within a further 500 ms on a good connection. Preserve the queued intent while offline. |
| Background or app terminated | Initiate the provider request within the 45 s group window plus a 5 s scan on a healthy worker. Aim for under 500 ms provider request round trip under healthy conditions. APNs throttle, iOS settings, time to wake and actual device delivery are platform-controlled. |

The shorter scan increases idle Cron checks. The current project has
bounded due groups, a single alert job and no external request on empty
scans. Watch Cron history growth on Free. Restoring the prior scan changes
neither receipts nor grouping.
