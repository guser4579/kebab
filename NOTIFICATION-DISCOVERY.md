# Notification delivery discovery

## Baseline and references

Build 134 shipped from `bc79932d0b9e18a469fadccd14754b57ec1fce5a`. This
pass starts at its clean release record, `e23113d42496c06c2e4bfa0bfd1d7ddcb27c46fe`.
The running Activity Center and the Engineering Guide's design registry
govern the presentation. Preserve the byline, avatar, timestamp, unread
rail, disclosure, exact-target navigation and pending-decision priority.

Reviewed the repository Decision Ledger, Engineering Guide, Activity
128/132 audits, shared activity 130/131 audits, autonomy implementation
plan and Build 134 verification. Reviewed local copies of the Multiplayer
Technical Brief, Multiplayer Decision Ledger, Habit and Humane Product
Design Brief, and Notification Center and Shared Entry Discovery. A
standalone current Product Vault Index and Design Standards were unavailable.
The engineering registry supplies the applicable design rules. No live Refero
connector was available. The packaged design workflow and existing Kebab
surfaces serve as the visual references.

Apple's primary guidance covers per-thread grouping, replacement identifiers,
device registration and the system's fallback to the original alert if a
notification service extension times out. Remote payloads should carry only
what the operating system needs to locate an authorized activity. [Payload](https://developer.apple.com/documentation/usernotifications/generating-a-remote-notification)
· [APNs requests](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)
· [Registration](https://developer.apple.com/documentation/usernotifications/registering-your-app-with-apns)
· [Service extensions](https://developer.apple.com/documentation/usernotifications/modifying-content-in-newly-delivered-notifications).

## Current behavior

| Family | Canonical receipt and delivery |
| --- | --- |
| Direct share and requests | A direct grant creates an `entry_shared` receipt for the grantee. Requests and decisions have separate actionable models. Keep their audience, order and actions. |
| Comments and replies | `reply_added` reaches active participants other than the author. The receipt already points to the exact reply. Existing Activity groups preserve root context and show authorized child previews on expansion. Single rows and reaction previews use a different projection. |
| Reactions | An active desired-state reaction can create one receipt for the exact target's author. Self, inactive and unauthorized reactions are filtered. Removal/re-addition uses the retained reaction identity. |
| Membership | Reusable links record `invite_accepted` for the owner and the claimant. Grants through other routes have no equivalent join receipt. Membership is the authoritative transition and roster Realtime already observes it. |
| Reminders | iOS schedules one local request per entry. Supabase persists the schedule and owner-only occurrence receipts. Server reconciliation derives overdue events after the cutover, including after offline launch. The app requests alert/sound/badge permission from the reminder entry point. Current local copy is titled “Reminder”; note wins over the entry preview. |
| Remote delivery | No APNs entitlement, registration, token table, dispatch worker or notification service extension exists in Build 134. Realtime sends scoped invalidation signals and clients re-read the authorized projections. The bell derives from per-user state. |

The inbox cache redacts protected content. Read, dismiss and snooze writes
remain bound to the current user and receipt. Reply read state follows
meaningful exposure of the exact reply. The blue dot's presentation duration
is independent. Cold reminder taps are buffered for the active account and
carry occurrence identity. Current local notification requests carry no
thread identifier. They use default sound and set no icon badge count.

## Implementation decisions

- Use actor and timestamp in the existing byline. Use the action sentence and
  an authorized, exact-target preview underneath it. Use “your” when the
  viewer owns the corresponding content, and use a participant-safe noun
  otherwise. Keep the root preview in expandable mixed-comment parent rows.
  Resolve visible child and singleton previews in a bounded authorized batch.
  Flatten formatted text, redact links and supply attachment-type or
  unavailable fallback copy. Keep line breaks for Activity and flatten white
  space for iOS delivery.
- Keep comment/reply audiences and reaction recipients. Emit one join per
  genuine non-creator transition to active, with receipts for participants
  already active. Self, repeat acceptance and unchanged membership are
  excluded. The incoming share remains for the grantee. No historical
  inbox rows are rewritten. Preserve onboarding, invitations and roster.
- Group delivery by recipient and compatible subject/action, with a
  45-second window anchored to the first event. Multiple actors are counted
  distinctly, the newest eligible target supplies the preview and route,
  and full history remains in Activity. Revalidate unread state, active
  membership, reaction state and exact targets before presentation. Use
  entry-based iOS thread IDs and a short-lived, bounded APNs wake signal.
- Use “Reminder for [display name]” or “Reminder for you”. The note wins;
  entry excerpt is the fallback for personal reminders. Shared/unknown
  local schedules require protected fallback copy because iOS can fire a
  scheduled request without running Kebab or checking access. Authorized
  Activity can show the exact note or preview. Local cancellation removes
  pending and delivered requests on known loss of access. Preserve system
  permission and default sound. Use one canonical fire instant and receipt;
  scheduling in one absolute time zone avoids DST-fold ambiguity.
- A push wakeup must carry no actor, body, entry or receipt identifier. The
  app may show a local alert only after a successful authenticated
  authorization and receipt check. Default to silence when connectivity or
  authorization is unavailable. Apple may delay or suppress background
  delivery, including after force quit. The Activity record remains
  durable. An already shown system alert cannot be recalled across devices
  at the instant access changes.
- A tap re-authorizes the exact target, uses the existing detail path and
  scopes the read to applicable receipts for that target. Viewing a root
  cannot mark descendant receipts. Join is a root event and opens the shared
  entry with its existing participant affordance. No new per-alert actions,
  badge counters, layout, ranking or haptics.

## Verification and approval

Exercise membership and invitation replay, contextual comments and nested
replies, exact-content reaction groups, attachment previews, private
reminders, denied permission, canonical occurrence timing, access loss,
multi-account receipt isolation and Realtime. Test the grouped wakeup and
foreground/background path with a transport fixture, and separately verify
real APNs on device before claiming or releasing it. Run both app suites and
native Activity modes, including Accessibility Large and Reduce Motion.

The new copy and membership audience follow this brief. Production schema
installation and a broad APNs rollout are gated on verification and the
repository's approval rule. Using visible remote payloads containing
private previews, showing generic fallback alerts, adding notification
settings or changing delivery volume beyond the scoped window would require
Sean's approval. Keep the existing reminder permission entry point. Real
remote delivery requires the Apple capability, signing profile, APNs
provider access and an explicitly enabled dispatcher.

## Approved Build 139 delivery

Direct generic APNs are approved for background or terminated-app
delivery. Preserve rich in-app copy. A generic banner can arrive after
an account switch. Its route requires the current account and installation
login and its payload cannot apply an icon count. Badge reconciliation
and exact-read behavior remain authoritative and account-bound.
[Build 139 delivery verification](DIRECT-ALERTS-139-VERIFICATION.md).
