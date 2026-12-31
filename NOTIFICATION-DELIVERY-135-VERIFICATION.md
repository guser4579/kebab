# Build 135 notification delivery verification

December 30, 2026 · `codex/notification-delivery-135`

The signed application source is
`b13edf233378b10151913b437dc45acb7fd06bad`. Later commits contain native
verification and release records.

## Implementation

- Activity and the staged iOS delivery share actor, action and exact-target
  preview wording. Group parents keep their entry context; child previews
  use freshly authorized comments or replies. Reaction and join rows resolve
  their own subjects. Grapheme-safe limits, Markdown flattening, link
  redaction and attachment summaries hold across the copy paths.
- Active membership now yields one join event per transition, with receipts
  for existing participants. The old acceptance event remains available to
  legacy mutation replay. Its duplicate receipts are suppressed when
  membership activates. The grantee's existing direct-share notification
  remains.
- Joins and reactions use an independent exact-content receipt index and
  reuse the existing sustained viewport rule. The reply dot keeps its
  previous exposure and hold. Push-group consumption has no effect on
  inbox unread state. Reminder taps carry occurrence identity and confirm
  the destination before acknowledging it.
- Reminder copy uses the profile name or “you”, with the note preferred
  over the preview. One pending request is replaced when the occurrence or
  copy changes. UTC calendar components represent the stored instant even
  in a repeated DST hour. Local notifications for shared or unknown
  targets use protected copy because iOS can fire while the app cannot
  authorize access. Authorized Activity still shows the exact note.
- The delivery worker batches authorized receipts for 45 seconds. APNs
  carries a short-lived opaque wakeup. The app fetches and rechecks the
  recipient's authorized group before posting an alert. The ordinary app
  configuration keeps registration and dispatch off.

[Discovery, design and approval record](NOTIFICATION-DISCOVERY.md) ·
[Rollout and rollback](/Users/seanforquer/Documents/Codex/Kebab-Infrastructure-133/supabase/operations/NOTIFICATION-DELIVERY.md).

## Verification

| Area | Evidence |
| --- | --- |
| Debug | **356 tests in 34 suites passed.** [Result bundle](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Debug-final.xcresult) |
| Release | **355 tests in 34 suites passed.** [Result bundle](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Release-final.xcresult) |
| Migration | `20270101020000_notification_delivery_135.sql` applied and reapplied on loopback. [Migration log](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/migration-repeat.log) |
| Delivery and authorization | Loopback verified recipient and self isolation, direct and invitation join deduplication, exact comment and reaction receipt handling, burst groups, removal/re-addition, revoked targets, deduplicated device claim, exact read and opaque APNs request headers. [Delivery contract](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/local-delivery-final.log) · [Edge type check](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/deno-check.log) |
| Loopback regressions | [Invitations](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/local-invitations.log) · [Shared activity](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/local-shared.log) · [Reactions](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/local-reactions.log) · [Reminders](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/local-reminders.log) |
| Hosted baseline | Authorization passed with three accounts, and reply and roster Realtime with four accounts. Recipient/outsider signal counts were 1/0. Revoked and departed viewers lost the expected inbox rows and signal visibility. All seven synthetic accounts were cleaned up. These runs cover the deployed Build 134 contract. [Authorization](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/hosted-authorization.log) · [Shared activity](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/hosted-shared.log) · [Function inventory](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/hosted-function-inventory.json) |

Reviewed simulator captures for actor and action hierarchy, exact child copy,
wrapping, avatar and dot placement, reminder read-state and return to Activity.

- [Light mode and exact replies](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Native-Light-Final/evidence.json)
- [Dark mode on iPhone SE at Accessibility Large](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Native-Dark-Accessibility/evidence.json)
- [Reduce Motion](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Native-Reduce-Motion/evidence.json)
- [Join and named reminder navigation](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Native-Join-Reminder-Final/evidence.json)
- [Offline reply recovery and relaunch](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Native-Offline/evidence.json)

All five scenarios passed. Each manifest links its simulator recording and captured frames. The first
light run reused an older fixture session; a reset of the project simulator
and retest passed. The first reminder navigation test looked for the row at
the old scroll position after read moved it to Earlier. The final test
verifies both the destination and the read row.

## Original archive and distribution gate

Version **1.0 (135)** archived and exported. The IPA has bundle
`com.sean.kebab`, team `CPAS7LJ7Q5`, a valid Apple Distribution signature
and no debug entitlement. This candidate uses the ordinary push-disabled
configuration. [Signed archive](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Delivery/Kebab-1.0-135.xcarchive)
· [IPA signature verification](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Delivery/signature.log)
· [IPA metadata](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Delivery/ipa-verification.json).

At the original candidate checkpoint, production migration, dispatcher
installation and TestFlight distribution were pending the authorized pilot. No paired physical iPhone or existing APNs provider
credential was available in this session. Simulator accessibility checks
cover XCTest labels and Dynamic Type. Spoken VoiceOver, delivery in real iOS
background states, physical permission flows and APNs acceptance remain
unverified. iOS may defer or suppress background wakeups, including after a
force quit. Activity Center remains the durable destination in those cases.


## Authorized hosted rollout

| Check | Observed result |
| --- | --- |
| Migration | Applied `20270101020000_notification_delivery_135.sql` in `bjhyaqjimicxtgulvnrl`. Ledger version `20261230235602`, hosted name `kebab_notification_delivery_135_a5d3d3c64a29`. [Ledger and hashes](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/migration-applied.json) |
| Hosted activity | New direct and invitation joins produced the expected participant receipts once. Invitation replay, self exclusion, exact reply lookup and denial after revoke passed. Realtime observed recipient/outsider signals at 1/0. Three runs cleaned up all 11 fixture accounts. [Build 135 contract](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/hosted-notification-delivery-135.log) · [Authorization](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/hosted-authorization-after-migration.log) · [Shared activity](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/hosted-shared-after-migration.log) |
| Hosted delivery infrastructure | Dispatcher version 1 is active as an Edge Function. Unauthorized calls return 401 and authenticated calls return 503 while provider delivery is disabled. The 15-second Cron job is inactive. Its database-to-worker call keeps the dispatcher credential out of an HTTP request queue. [Worker](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/dispatcher-deployed.json) · [Scheduler](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/scheduler-staged.json) |
| Post-rollout access | 11 active accounts, four RLS-protected delivery tables, zero registered installations and zero groups. Only the service role can execute dispatch. [Catalog check](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/hosted-after-rollout.json) |
| Production APNs signing | Version 1.0 (135) exports with the Apple Distribution signature, `aps-environment=production` and push registration enabled. Source remains `b13edf233378b10151913b437dc45acb7fd06bad`. [Push archive](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/Kebab-1.0-135-Push.xcarchive) · [IPA metadata](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/push-ipa-verification.json) |

### Production APNs provider

Registered and installed a production-only Apple APNs key restricted to
`com.sean.kebab` under team `CPAS7LJ7Q5`. A restricted local backup and
the Edge secret store hold the credential. The manual worker returned
HTTP 200 for the empty queue. Apple's production endpoint returned
HTTP 400 `BadDeviceToken` for an intentionally invalid device token.
These checks establish provider setup and request reachability. Physical push
delivery will be checked on the TestFlight build. [Provider setup](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/provider-configured.json)
· [Apple endpoint check](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/apple-apns-probe.json).

Exported the same push-enabled Build 135 archive for release testing.
The exported IPA has the production APNs entitlement, registration enabled
and one registered device in its provisioning profile. Xcode had no connected
iPhone. iPhone Mirroring timed out at the request to unlock the phone.
The user chose to test on the TestFlight build instead of installing the
release-testing export. [Release-testing IPA](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/physical-release-testing/kebab.ipa)
· [Signed metadata](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/physical-ipa-verification.json)
· [Physical device inventory](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/physical-device-inventory.txt).


## TestFlight distribution

Apple accepted Build **1.0 (135)** at **7:24:36 p.m. ET** on December 30,
2026. App Store Connect showed **Testing** in both groups at
**7:29 PM ET**. The external group completed TestFlight Beta App Review
with automatic tester notification. The production APNs entitlement and
push setting came from the recorded signed archive.

- [kebab-beta](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
- [kebab-beta-ext](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
- [Upload log](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/TestFlight/upload.log) · [Group verification](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/TestFlight/verification.json)

The 15-second dispatch schedule is active. The first scheduled checks
succeeded. Actual iPhone delivery remains for the user's TestFlight test.
[Scheduler evidence](/Users/seanforquer/Documents/Codex/Kebab-Notifications-135-Evidence/Rollout/TestFlight/scheduler-run.json).
