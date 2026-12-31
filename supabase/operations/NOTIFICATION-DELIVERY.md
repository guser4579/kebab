# Notification delivery pilot

The normal app configuration keeps collaborative system alerts off. Activity
Center and local reminders work without APNs. The migration only queues from
new canonical receipts for accounts with a recently registered installation.

1. Use a staging database on the existing schema. Run the checked-in SQL and
   transport contracts before considering a hosted migration. The migration
   contains no cron job, production secrets or data backfill. Roll back
   delivery by disabling dispatch and device registration. Keep canonical
   membership history.
2. Enable Push Notifications for the pilot App ID and use its matching
   provisioning profile. Build with
   `CODE_SIGN_ENTITLEMENTS=verification/signing/Kebab-Push.entitlements`,
   `KEBAB_ACTIVITY_PUSH_ENABLED=YES` and
   `KEBAB_APS_ENVIRONMENT=development` for a development signature or
   `production` for distribution. Inspect the signed app's resulting
   entitlement and environment. A TestFlight signature uses production APNs.
3. Deploy `notification-dispatch` using the existing service role and set the
   dedicated `KEBAB_APNS_DISPATCH_SECRET`. Supply an appropriate
   `KEBAB_APNS_PRIVATE_KEY`, `KEBAB_APNS_KEY_ID`, `KEBAB_APNS_TEAM_ID` and
   `KEBAB_APNS_ENVIRONMENT` using protected secrets. Select `sandbox` for
   development or `production` for distribution. Keep dispatch disabled
   until a test installation can register. Never log device tokens, provider
   credentials or notification content.
4. Stage the checked-in `stage_notification_dispatch_135.sql` on the
   authorized Kebab project after creating the matching Vault credential.
   The job starts inactive. Its bounded HTTP call requires a due group,
   sends only dispatcher authentication, and keeps the header out of
   persistent request queues. For the pilot, invoke the authenticated
   dispatcher manually after a registered installation has eligible activity.
   After the pilot passes, enable the named Cron job. To pause delivery,
   disable that job and set `KEBAB_APNS_DISPATCH_ENABLED=false`.
   [Cron intervals](https://supabase.com/docs/guides/cron/quickstart)
   · [Database HTTP client](https://supabase.com/docs/guides/database/extensions/http).
5. Verify on physical devices before broad distribution. Check permission
   denied and granted, background and foreground, app termination, exact
   taps, read/view idempotency, revocation before and after queueing, and
   membership and reaction bursts. The system may throttle background pushes.
   A force-quit or missed wake leaves the canonical event in Activity.

Groups close 45 seconds after the first event. Dispatch claims a bounded
batch and wakes at most five recent devices per account. A device consumes an
unexpired group once after authorization. Transport is at most once by
design, so ambiguous delivery failures preserve the inbox without producing
redundant alerts. The OS can coalesce pending background pushes and the app
never treats delivery as a read.


For the production-path pilot, export the same push-enabled archive for
release testing on a registered iPhone and confirm the embedded entitlement
reads `aps-environment=production`. Use a Kebab-scoped production APNs key.
Keep the TestFlight upload separate until the test phone receives and opens
a fresh, authorized activity alert.

## Build 137 badge synchronization

Apply the 137 badge migration, deploy the existing notification-dispatch
Edge function, then run [the badge schedule](stage_notification_badge_137.sql).
It calls the authenticated `/badge` path once a minute only while there
are opted-in recent installations. The 15-second alert job and its
delivery group rules carry forward.

The worker compares the live inbox total with each installation's last
accepted signal. It sends a coalescible background wake on change and
records APNs acceptance for the exact installation binding and scan.
Transport failures wait for the next eligible scan. The app fetches the
current count even if signals arrive out of order. iOS can delay or
discard the wake. APNs acceptance alone establishes no device delivery.

Pause the badge-only schedule by marking `kebab-notification-badge-137`
inactive in Cron. The canonical receipts, existing notification
dispatcher and on-device foreground reconciliation continue to operate.

## Build 138 alert timing

The existing alert job scans every five seconds after the approved
45-second grouping window. The dispatch payload remains an opaque wake.
After claiming a group, the app loads a fresh authorized receipt and its
context through `notification_presentation_138` before local presentation.
Older compatible clients keep their existing lookups.

Worker logs include provider request and response times, an APNs request ID
and response status. They exclude raw tokens, identifiers for users or
content, and notification text. A provider response is separate from
delivery. The app's local `Latency` log marks receipt of a wake and local
scheduling. Device notification delivery needs the physical test.

The [schedule script](stage_notification_latency_138.sql) retains the
existing command and badge job. To restore the prior cadence, change the
existing alert job schedule back to `15 seconds`.

## Build 139 direct alerts

Apply the direct alert and activation migrations, deploy the bundled
worker, then apply [the activation schedule](stage_direct_alerts_139.sql)
on the approved project. It enables the scoped post-commit webhook and
the minute recovery and private reminder materialization job. Check the
Edge version, the private endpoint option and all three cron schedules.
The legacy transport remains in place for old registrations. Modern
registrations opt into generic alerts without private data or a raw badge.

A direct job carries only a single-job capability through `pg_net`.
Inspect server enqueue, worker wake, group due time and the provider
request and response separately. Retry a definitive transient rejection
within group validity. Preserve the route for an ambiguous provider
result and never send that alert again. Badge reconciliation uses
a separate, account-bound background wake and the authoritative count.

To pause direct alerts, clear the private endpoint setting and stop
`kebab-direct-recovery-139`. Modern inbox updates and the independent
badge scan remain functional. Existing alert groups continue to be
available in the inbox. See the [Build 139 verification and device
checklist](../../DIRECT-ALERTS-139-VERIFICATION.md).
