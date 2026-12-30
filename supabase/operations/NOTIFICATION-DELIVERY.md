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
4. Invoke the Edge Function every 15 seconds on staging if supported. Use
   Supabase Cron and Vault to store the scheduler's scoped dispatch secret.
   The job sends an authenticated POST and no content. Stopping the job and
   setting `KEBAB_APNS_DISPATCH_ENABLED=false` stops transport. Track only
   success/failure counts and prune scheduled-job history per hosting policy.
   [Supabase scheduling](https://supabase.com/docs/guides/functions/schedule-functions)
   · [Cron intervals](https://supabase.com/docs/guides/cron/quickstart).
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
