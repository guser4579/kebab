# Build 138 latency and reliability follow-up audit

Build 139 implements the approved generic-alert policy. The subsequent
[release verification](DIRECT-ALERTS-139-VERIFICATION.md) records the
independent render measurements and the hosted delivery results.

Audited December 31, 2026 on `codex/latency-reliability-138` at
`906bef203e33c85ac769a620833321c9fef5dda3`. The signed Build 138 app source
is `4bc5fd5ed57af69054e6f19de7851f50b91130fd`. This audit records a
release decision that requires approval. The [verification report](LATENCY-RELIABILITY-FOLLOWUP-VERIFICATION.md)
contains the paired measurements and the physical-device checklist.

## Direct alerts and account isolation

Kebab can authorize a recipient and validate a device registration immediately
before sending. iOS owns the resulting alert and icon badge. APNs targets the
app's device token, can reorder notifications, and can deliver a request
after delay even with `apns-expiration: 0`. The alert and `aps.badge` have
no Kebab account condition that iOS evaluates at presentation. Notification
preview settings control how iOS displays copy. They cannot validate a Kebab
account. [Apple APNs request contract](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)
· [Apple payload keys](https://developer.apple.com/documentation/usernotifications/generating-a-remote-notification).

A sequence with valid authorization at send time is enough to expose the
conflict.

1. A collaborator comments. The server commits the event, projects an unread
   receipt for account A and authorizes A's registered installation.
2. APNs accepts an alert with A's actor, preview and unread count.
3. The installation signs A out, clears delivered alert history and the badge,
   signs B in, and reconciles B's count.
4. The already accepted alert arrives. iOS can present A's text and overwrite
   B's badge. A guarded tap can reject the route, after iOS has already shown
   the alert. The same issue applies to membership revocation after send.

A Notification Service Extension can conditionally enrich an alert using
current authorization. iOS can display the original payload if the extension
fails to finish, so the original alert cannot safely contain private text
or an account-derived badge. Apple offers a managed filtering entitlement
that lets a running extension suppress an alert. It still requires Apple
approval and successful extension processing, and the app/extension have no
atomic guard between returning authorized content and iOS presenting it. A
generation, short expiration, unregister call, or removal of delivered
notifications can narrow specific windows. None establishes the requested
absolute guarantee for a direct visible alert already accepted by APNs.
[Apple service extension fallback](https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications)
· [Apple filtering entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.usernotifications.filtering).

### Decision for Sean

- **Keep account-authorized wakes.** Shared events stay in Activity Center
  when iOS withholds a wake. Kebab can shorten server dispatch and reduce
  client work while keeping presentation and badge application behind a
  current-account check. Test and close the existing local scheduling versus
  sign-out cleanup race before claiming strict cross-account isolation.
- **Approve direct generic shared-activity alerts.** Use “New activity in
  Kebab” and an opaque reference resolved only after validating the active
  account and live access. Exclude private copy and `aps.badge` from the
  provider payload. Keep the authoritative badge behind a separate,
  account-bound reconciliation. This accepts a delayed generic alert after
  an account switch and a badge that can lag while iOS withholds a wake.

Neither path ships rich direct previews or remote badge values under the
absolute cross-account guarantee. Changes to rich lock-screen copy would
require a separate decision about the residual risk. Local reminders keep
their existing occurrence and delivery rules.

## Current event path and dispatcher

- A canonical multiplayer activity event and its authorized inbox receipt
  are committed together. Realtime sends scoped invalidations and clients
  reread authorized projections. The alerts outbox consumes eligible,
  unread receipts for comments, replies, reactions and joins with the
  existing grouping. Due reminders have their own private occurrence and
  local iOS schedule.
- Groups have an approved 45-second window. The five-second cron scan
  starts once the group is due. The configured average additional wait
  would be about 2.5 seconds with evenly distributed due times and no
  scheduler delay. The interval is a configuration measurement. Actual
  commit-to-provider and device delivery remain separate measurements.
- The worker sends an opaque background APNs wake. Its database claim marks
  delivery before transport, so an ambiguous transport failure can leave the
  event in Activity Center without a visible alert. Build 138 logs provider
  request and response timestamps and request IDs, plus a cutoff for
  invalidating expired device tokens. A 2xx response says APNs accepted the
  request. It does not establish delivery or presentation.
- iOS checks the active account, claims the group, fetches the currently
  authorized presentation, checks the account again and schedules a local
  alert. The authorized snapshot in Build 138 combines receipt, target and
  parent. Sign-out enumerates delivered alerts asynchronously, so the
  source allows a local scheduling operation already in progress to overlap
  cleanup. This is a risk identified by source review. It was not reproduced
  on a physical device.
- The badge uses the authorized unread projection, including pending
  access and private due occurrences. A separate minute scan sends a
  coalescible wake with a login binding. The app reconciles the canonical
  count only under the current session and serializes app-issued badge
  writes. Exact read, sign-out, foreground and reconnect remain part of the
  reconciliation path. No platform payload sets a raw server count today.

The smallest post-approval transport change is an additive, durable
per-installation delivery record for each eligible group. Lease it after
commit and after the existing group is due, recheck unread state and
installation binding at claim, and retain the scan as recovery. Use a
post-commit trigger or scheduler with a short-lived reference scoped to
one job. Verify queue and RPC grants before activation. The existing
dispatcher bearer must not be moved into a `pg_net` request header, as
queued headers can be visible to roles with access to the extension.
Transport can distinguish an explicit failure from an ambiguous result
without quietly changing the current at-most-once policy. Preserve the
45-second grouping policy, canonical event identity and Realtime
authorization. [Supabase post-commit HTTP](https://supabase.com/docs/guides/database/extensions/pg_net)
· [Supabase queued-header visibility](https://supabase.com/kb/troubleshooting/database-roles-can-read-request-headers-queued-by-pg_net-ad6357).

## Feed startup and likely investigation points

| State | Existing owner and observed behavior |
| --- | --- |
| Valid local session and owned cache | `AuthViewModel` synchronously adopts an unexpired local session. `FeedStore` reads the owner-scoped personal snapshot, checks ownership and excludes shared cached rows ahead of current authorization. A populated cache bypasses the empty/skeleton branch in `ScopeFeedView`. |
| Cacheless, uncertain session or offline | The auth root gates unresolved sessions. The feed distinguishes unhydrated, confirmed empty and retry. A cacheless authorized All load uses a 24-row window. An offline cached launch keeps personal rows. |
| Initial hydration and foreground | `MainAppView` avoids replaying warm foreground work on first activation. The same initial read reconciles after initial Realtime connection. Later foreground and reconnect still reconcile. |
| Feed changes and authorization | `FeedStore` merges against stable IDs and applies its live-edge and anchor rules. A response cannot restore a deleted row or one invalidated after the request started. Shared rows require a new authorized response on cold launch. |
| Secondary work | Activity, badge, profile and permission registration run in their own tasks. They do not gate the feed's authorized response. Cache and order decode, SwiftUI store creation, first layout and editor prewarm still deserve separate main-actor measurements. A paired run with the same launch boundary can show user-facing delay without identifying which task caused it. |

The next startup experiment should put the same minimal start, cache decode,
first rendered row, first accepted input, response and applied-diff
markers into both variants. Profile the interval before XCTest releases
its first query, with an independent render/input boundary. Compare with
editor prewarm and startup secondary requests isolated separately. Capture
the startup transition and feed anchor on cold, warm, foreground,
account-switch, stale-cache and reconnect paths. Keep secure shared-row
hydration separate from the cached personal render.

## Sources reviewed

- [Build 138 audit](LATENCY-RELIABILITY-AUDIT.md),
  [Build 138 verification](LATENCY-RELIABILITY-VERIFICATION.md),
  [Decision Ledger](MULTIPLAYER-DECISION-LEDGER.md),
  [Notification Discovery](NOTIFICATION-DISCOVERY.md),
  [Badge verification](APP-ICON-BADGE-137-VERIFICATION.md),
  [Notification operations](supabase/operations/NOTIFICATION-DELIVERY.md).
- [Technical Brief](/Users/seanforquer/Desktop/kebab-assets/Kebab-Multiplayer-Discovery/Kebab-Multiplayer-Technical-Brief.md),
  [Engineering Guide](KEBAB-ENGINEERING-GUIDE.md),
  [repository guidance](AGENTS.md),
  [Autonomy audit](AUTONOMY-GAP-AUDIT.md),
  [Autonomy plan](AUTONOMY-IMPLEMENTATION-PLAN.md).
- Domain checks traced through the current canonical receipt and badge
  migrations, dispatcher, app auth, feed and realtime stores. The
  standalone Design Standards document was unavailable in the repository,
  local Vault, synced project sources and the connected Drive search. The
  engineering guide and signed baseline supplied the relevant existing
  design and behavior constraints.
