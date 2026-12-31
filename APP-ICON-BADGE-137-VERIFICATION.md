# Build 137 native app icon badge

Build 136 release head `681c326d9ff593771c576af592451eadd7c52201`
established the baseline. The existing Activity Center, receipts, exact
visibility, grouped dispatcher and personal reminder occurrence model supply
the product and technical rules. The system Home Screen icon supplies
the badge presentation, and the existing permission request already includes
Badges. [Engineering guide](KEBAB-ENGINEERING-GUIDE.md)
· [Build 135 delivery audit](NOTIFICATION-DELIVERY-135-VERIFICATION.md)
· [Build 136 semantics](ACTIVITY-ACCESSIBILITY-136-VERIFICATION.md)
· [Apple notification guidance](https://developer.apple.com/design/human-interface-guidelines/notifications/).

## Implementation

- An authenticated count RPC projects the full unread inbox independently
  of the Activity Center page size and visual grouping. It counts
  authorized shared and private receipts and eligible pending access
  items. It deduplicates the receipt behind a pending access item.
  Read, dismissed, snoozed, withdrawn, self-authored or inaccessible
  events and unaccepted link maintenance contribute zero.
- The app applies absolute totals with `UNUserNotificationCenter`. The
  in-app bell uses the same projection. Every existing refresh and
  read-acknowledgement path keeps its role. Foreground and Realtime
  reconnection refresh without acknowledging the inbox. A failed refresh
  retains the last confirmed badge on the same account. Sign-out clears
  the icon and installation binding. Queued writes resolve in order.
- The existing Edge dispatcher has a protected badge path and an
  independent minute schedule. It uses a bounded scan of opted-in recent
  installations and compares the live total with each installation's
  last accepted signal. Its wake contains an opaque login binding and
  no badge value, alert, sound or entry data. The receiving app reconciles
  under the current login. This prevents a delayed packet from setting
  an obsolete badge directly on the Home Screen.
- The projection materializes due occurrences through the existing
  reminder function. Local calendar notifications keep their current
  scheduled delivery and copy and carry no badge number. Cancellation
  before the scheduled time creates no occurrence. An offline-only
  reminder can change the badge after its eligible receipt syncs.

## Verification

Debug passed **361** tests and Release passed **360**, each across **35**
suites. Local transport tests verified two opted-in installations on an
account receiving the same absolute decrement, a badge-disabled
installation receiving no wake, rejected transport retry, and expired
acknowledgement protection. The original grouped alert contract passed.
[Debug results](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Debug.xcresult)
· [Release results](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Release.xcresult)
· [Badge contract](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/local-badge-final-transport.log)
· [Grouped alert regression](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/local-notification-regression.log).

Applied additive migration `20270101040000_app_icon_badge_137.sql` to
`bjhyaqjimicxtgulvnrl` as `kebab_app_icon_badge_137_785ae289a9ea`, version
`20261231015840`. Deployed notification-dispatch version **4**. The
authenticated badge worker returned 200 with zero eligible installations
during the rollout smoke test. An unauthenticated request returned 401.
Both schedules were active. The hosted badge and independent authorization
contracts passed, including Realtime recipient/outsider observations of
**3/0** and **1/0** respectively. All seven synthetic accounts were removed.
[Migration record](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/migration-hosted.json)
· [Edge deployment](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/edge-deployed.json)
· [Schedule checks](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/hosted-badge-schedule.json)
· [Initial successful cron runs](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/hosted-badge-cron-runs.json)
· [Hosted badge contract](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/hosted-badge.log)
· [Hosted authorization contract](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/hosted-authorization.log).

The iPhone 17 simulator rendered a native **2** after relaunch,
kept **2** after opening Activity Center, showed **1** after the first
exact reply was viewed, and removed the badge after the final read.
The same icon retained **2** through an offline cold launch and
reconciled individual reads after reconnecting. Turning off **Badges**
in iOS Settings removed a visible **1** from the Home Screen while the
associated reply stayed unread.
The iPhone SE regression passed reaction selection, reminder preview,
offline relaunch and reconnection. Both have actual simulator recordings.
[Badge sequence](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Badge-Home/evidence.json)
· [Two unread](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Badge-Home/attachments/75DDF2A9-C832-4078-AD78-080002E80F0E.png)
· [One unread](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Badge-Home/attachments/5A6E35D1-5B80-4397-994D-1C0DA67ACB7E.png)
· [Badge cleared](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Badge-Home/attachments/1D9CA9C3-85A1-42C9-A6BE-FA71FAAF5111.png)
· [Badge through offline relaunch](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Badge-Offline/evidence.json)
· [iOS Badges setting](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Badge-Toggle/evidence.json)
· [Offline and reminder regression](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Native-Offline-Reminder/evidence.json).

## TestFlight release

Apple Distribution signed **1.0 (137)** from `cae319cac6306ae2b530644fff7f7e0627a77e8d` on
`codex/app-icon-badges-137`. The exported IPA passed strict signature
verification and contains production APNs and the remote notification
background mode. Apple accepted the upload at **9:09:35 p.m. ET** on
December 30, 2026. By **9:13 p.m. ET**, both TestFlight Builds pages
showed the exact build as **Testing**. The internal group picked it up
automatically. External distribution completed TestFlight Beta App Review
with automatic tester notification enabled.
[Signed archive](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/Kebab-1.0-137.xcarchive)
· [IPA verification](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/ipa-verification.json)
· [Upload log](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/upload.log)
· [Internal group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/4e24d245-7fea-4171-800a-45b5a6e98a6b/builds)
· [External group](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/groups/5e55bb70-692c-45d9-a4f2-8569f27131d7/builds)
· [Group verification](/Users/seanforquer/Documents/Codex/Kebab-App-Icon-Badges-137-Evidence/Delivery/testflight-verification.json).

## Physical iPhone follow-up

No physical iPhone was connected for this pass. On TestFlight, allow
Badges in iOS Settings. Leave Kebab in the background and have other
participants create three eligible events. Check the count on the Home
Screen. Open the app and the Activity Center without selecting an event.
Tap one exact update and check that the count falls to two. Read the
remaining events on a second iPhone signed into the same account and
check that the first phone clears without a new alert. Also try a due
reminder and a canceled reminder, toggling Badges off, and switching
accounts while an earlier wake may still be queued.

iOS may throttle background delivery, defer it while offline, or prevent
it entirely after a user force-quits the app. Foreground reconciliation
restores the count. A reminder stored only on an offline device has no
hosted occurrence to wake other devices until synchronization.
[Apple background delivery](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app).
