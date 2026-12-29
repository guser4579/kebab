# Kebab invitation journey

Build 114 supersedes the single-recipient contract below. See the
[Build 114 invitation contract and release evidence](MULTIPLAYER-STATUS.md#client-114).

Read-only discovery for Build 113, based on `codex/composer-112` at
`4d97bd8b23786b19db91e44d07a4a6355c34f481`.

## Source coverage

The named Habit and Humane Product Design Brief was read in full after
Sean supplied its path. The multiplayer technical brief, implementation plan,
decision ledger, engineering handoff, Product Philosophy, and release records
also informed the pass. The humane design brief prioritizes practical
connection, clear consent, easy dismissal, consistent craft, and a quick
return to the thought. The Build 113 product request specifies one explicit
acceptance step for the new invitation journey. Existing Build 112 sharing
and participation keep their existing contract.

The Build 113 request provides the flow findings for District (start from the
entry, send a useful payload, return promptly), Stardust (hand off through
the system share sheet, with predictable cancellation), and Moises (make
collaboration state observable). The current Kebab share and reminder sheets,
author rail, and status notices are the visual reference. Use their spacing,
type, and contrast in the invitation preview. Keep the existing web page's
small identity mark, single column, native system typography, and simple
actions. Refero supplies interaction anatomy. [District](https://refero.design/flows/12852) · [Stardust](https://refero.design/flows/5866) · [Moises](https://refero.design/flows/6857)

## Current flow

| Surface | Build 112 behavior |
| --- | --- |
| Share by email | The share sheet calls `multiplayer-share-email`. A verified existing address receives membership and Activity Center immediately. An unregistered address receives an email through Resend and an expiring, recipient-bound onboarding record. Both paths return the same client success shape. |
| Copy Link | Produces a separate app-scheme private reference link. Existing members can open it. Other users can request access. Explicit author approval is required. Link revocation and pending-request invalidation already exist. |
| Hosted landing | GitHub Pages serves the isolated `multiplayer-invite-pages` branch. The URL fragment carries the onboarding token. The page renders generic context and offers the app-scheme handoff and TestFlight install link. It performs no authenticated preview. |
| iOS link and authentication | `RootView` takes app-scheme links through `onOpenURL`. An onboarding link is held in SwiftUI state. Once authenticated, `MainAppView` calls the claim RPC automatically with a new mutation UUID. A fresh process loses the pending link. |
| Membership and routing | The claim checks the verified email, expiration, revocation, and active share context. The client reauthorizes the returned entry ID before opening it. All, Activity Center, replies, attribution, and per-user state use the canonical share context. |
| Access change | Membership and server-authorized reads remain authoritative. Realtime signals cause canonical refetches. Shared rows are excluded from the persisted cold-start feed cache. The new invitation revocation path must still prove open-thread, search, notification, and media-cache invalidation. |

A read-only catalog check on project `bjhyaqjimicxtgulvnrl` verified the
onboarding links, invitations, membership, mutations, activity, and
notifications tables have RLS enabled. The hosted email Edge Function is
active at version 1 and media at version 4. The latest multiplayer migration
in the hosted ledger is the Build 107 compatibility bundle, version
`20261229013508`. The hosted invite landing returned 200. Both the root
association path and Apple CDN returned 404. The authenticated GitHub
catalog confirms the existing Pages source and reports no accessible
owner-root Pages repository. Build 112 has no Associated Domains entitlement.
Apple’s U.S. public store lookup returned no listing for app 6760504777, so
the verified TestFlight link is the current install CTA. The landing contract
tests and all three existing email
handler tests passed during discovery. Build 112's recorded baseline is 297
Debug tests, 296 Release tests, and a passing synthetic three-account hosted
regression. [Hosted landing](https://guser4579.github.io/kebab/) · [Build 112 status](COMPOSER-STATUS.md)

## Proposed journey and copy

| State | What the person sees and can do |
| --- | --- |
| Author opens Share | Existing Share entry sheet. **Share by email** and **Copy Link** in their current positions. Native sharing uses the same prepared payload. An existing outstanding invitation enables **Revoke link**. |
| Author enters email | Existing “Recipient’s email” field. Primary **Share**. Brief “Invitation sent” toast after confirmed delivery for any valid recipient, followed by the entry. Deliverability errors offer retry without disclosing account status. |
| Author copies or shares | Before a transferable invitation is issued, communicate its audience in the action context. Proposed copy for a one-recipient link is “One person can accept this link.” Confirmation is “Link copied.” Prepare as a stable one-recipient capability and avoid expanding membership on copy or cancellation. |
| Installed, signed in | Existing-style sheet titled “Invitation.” Inviter display name and scoped avatar, with same-size initials fallback. Safe card reads “Private entry” and “Accept to read the entry and join the conversation.” Primary **Accept**, secondary **Not Now**. Before acceptance, the preview contains no private body, attachment, linked-entry metadata, or entry identifier. |
| Signed out | Persist intent before using the existing sign-in and signup flow. “Sign in to see your invitation.” Resume the same preview after verified sign-in. A wrong account receives generic unavailable status and can return to the link after switching accounts. |
| App absent | Generic HTTPS landing with **Get Kebab** (App Store when publicly available, existing TestFlight enrollment during beta) and **Open in Kebab**. “After installing, return to this link to open your invitation.” Provide an explicit copy-and-paste alternative. |
| Fresh install and signup | A verified email offer can be rediscovered on the server for that address. If there is one eligible invitation, resume its preview. When there are several or the invitation was forwarded, reopening the original link or choosing the saved invitation preserves the intended identity. |
| Accept | “Accepting…” while the server commits. On a verified response, reauthorize and open the canonical root/thread. All and Activity Center refresh without a separate invite destination. Existing access to resurface, read, and reply comes from the membership. |
| Not Now | Dismiss and keep the invitation pending. Next open returns to the preview. “Not Now” has no membership, notification, or decline side effect. |
| Expired or revoked | “This invitation has expired.” or “This invitation was revoked.” Show status only to a viewer allowed to know that invitation. One **Done** action. |
| Invalid, wrong viewer, or consumed by another | “This invitation is unavailable.” One **Done** action. No author metadata or content. A replay by the same accepting user can open the still-authorized entry. |
| Offline or interrupted after Accept | “You’re offline. Your invitation is saved.” Keep one durable operation ID and reconcile on reconnect. Render private content only after a server-confirmed grant and canonical authorization. |
| Temporary server failure | “Couldn’t open this invitation. Try again.” Primary **Try Again**, secondary **Not Now**. Distinguish a reachable, terminal response from an incomplete transaction. |

Happy path for a signed-in recipient with universal links is two taps from
their message: tap the link, tap **Accept**. The author needs two taps to copy
or three plus address entry to send by email. Lack of an iOS install referrer
means an unbound link cannot silently resume through arbitrary App Store
installation. Verified-email recovery, original-link reopen, and explicit
paste provide concrete handoffs without fingerprinting or background
clipboard access. [Apple universal links](https://developer.apple.com/documentation/xcode/allowing-apps-and-websites-to-link-to-your-content) · [Apple paste controls](https://developer.apple.com/documentation/uikit/uipastecontrol)

## Implementation boundary

- Keep Build 112's endpoint signatures and existing membership records. Give
  Build 113 a clearly versioned invitation contract. Reuse the canonical
  context, root, permission predicates, activity events, and immutable
  mutation receipts. Audit account retirement and token expiration with the
  new contract. Perform no membership backfill.
- Generate the 256-bit opaque token once, carry the same canonical HTTPS
  payload through email, copy and native share, and store only its digest on
  the server. Use a seven-day lifetime consistent with the existing contract.
  Email links bind to a verified recipient. A copied invitation is a
  single-redemption capability for a verified account. Its audience is
  visible at copy time. Existing private reference links retain their
  request-access path. Accepting an invitation preserves the privacy of
  other entries referenced by the thread.
- Use authenticated, redacted preview and acceptance RPCs. Validate caller,
  recipient, link state, owner, root, and any existing revocations server-side.
  Serialize state changes and bind stable mutations to the authenticated
  actor and exact operation. Replay receipts must never restore revoked
  access. Fetch preview avatars through a deliberately scoped short-lived
  channel with initials fallback. Entry attachment authorization uses the
  existing signed-media path after acceptance.
- Track how an invitation introduced membership before allowing revocation of
  an accepted invitation to revoke a grant. Preserve independently granted
  access and other members' state. For invite-only access, revalidate feed,
  active thread, search, activity and media. Remove affected local media
  copies on reconciliation. Previously issued signed URLs expire on their
  existing short lease. Add immutable sent, accepted and revoked events
  with stable IDs and generic notification copy, without letting pre-accept
  activity disclose the target.
- Persist pending invitation and acceptance intent in device-only protected
  storage across kill/relaunch. Keep queued acceptance bound to the accepting
  account. Treat a link as a request to show a preview. Routing from a link,
  clipboard, resume, or notification cannot itself grant access.
- Retain the existing GitHub Pages project URL and token fragment. Investigate
  a minimal owner-root Pages site at the same host, with only the association
  file and narrowly scoped project path. Confirm origin response, Apple CDN,
  entitlements and profile, installed link behavior, and browser fallback.
  If the host cannot supply a valid association, preserve the existing
  explicit app handoff while verifying a same-owner alternative. The existing
  Squarespace domain requires its own DNS and hosting access. No change to
  mail DNS is needed. [Apple association diagnostics](https://developer.apple.com/documentation/technotes/tn3155-debugging-universal-links) · [GitHub Pages routing](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages)
- Keep tokens, private URLs, content, credentials, and private metadata out of
  logs and evidence. Avoid email provider click rewriting or third-party
  scripts. Exercise fixture mail with synthetic addresses and retain only
  non-sensitive status proof.

## Acceptance matrix

| Verification | Required proof |
| --- | --- |
| Installed recipient, email and Copy Link | Preview appears before grant. Accept opens the exact thread. All, activity, replies and resurface work. |
| Existing access and older clients | Unrelated entries, direct grants, private reference requests and old link routing continue to work. |
| New or signed-out recipient | Web fallback and install CTA. Verified signup or authenticated relaunch restores the same preview. Exercise email recovery, reopening, and explicit paste. |
| Not Now and offline | No membership or acceptance event until explicit acceptance. A pending invite or in-flight intent survives app termination. |
| Duplicate or simultaneous accepts | One winning membership and one accepted event. Same-user retry and lost response resolve correctly. Other actors get a safe state. |
| Expired, revoked, consumed and malformed | Generic fallback for unauthorized actors, accurate state for the intended viewer, no content or object identifiers. |
| Revoked membership | Closed pending route and replay. Open detail, All, search, notifications and signed media converge on loss of access. Independent grants survive. |
| Privacy and ownership | At least author, recipient and outsider on hosted fixtures. Verify RLS, media, references, edit/delete rights, personal hide/leave, and account cleanup. |
| UI and accessibility | Native light/dark, Accessibility Large, Reduce Motion and VoiceOver order. Capture sender, preview, acceptance, landing, expiry/revocation and opened entry. |
| Release | Complete Debug and Release suites and hosted regression. Record migration digests, live hosting and Apple CDN, signed Release archive and Build 113 status in both groups. |

## Decision ledger

| Decision | Source and rationale |
| --- | --- |
| Existing share sheet and short confirmation | District and Kebab's restraint. Preserve the flow from entry to confirmation with minimal interruption. |
| One transport payload and familiar handoff | Stardust and Kebab's durability. Reuse the system share chooser and keep a retryable invitation identity. |
| One explicit Accept and tightly scoped collaborator state | Moises and the technical brief. The recipient can see who invited them and when a grant exists. |
| Canonical entry, peers, individual ownership | Technical brief and Product Philosophy. Keep read/reply authorization and authorship on the same durable thread. |
| No private body or media in web or unauthenticated preview | Technical brief, engineering handoff and the Build 113 brief. Use safe identity and scope before access is confirmed. |
| Protected pending intent and actor-bound retries | Engineering handoff and existing outbox model. Recovery cannot create a duplicate grant or cross accounts. |
| Use actual platform handoffs | Apple guidance and the user's friction priority. Email-bound recovery improves fresh-install continuity while reopen or explicit paste covers forwardable links. |
| Additive release and compatibility | Implementation plan, hosted ledger and release records. Test contract and migration in a disposable environment before the hosted project. |

## Build 113 implementation

- **Sender.** Share by email issues a seven-day invitation without exposing
  registration status. Copy Link explains the single-recipient audience,
  copies the HTTPS link, and makes the same payload available to the system
  share sheet. Confirmation uses the existing toast. Manage invitations
  appears when there is something to revoke. Existing private reference
  links retain their request-access flow.
- **Recipient.** The invitation sheet shows who invited the viewer, a
  permission-scoped profile photo or initials, and the description of the
  private entry. Accept uses the canonical thread and refreshes All and
  Activity Center. Not Now preserves the offer. Expired and revoked
  invitations have separate states for the intended viewer. Unknown,
  unauthorized, and other-account claims share the unavailable state.
- **Recovery.** A device-only Keychain item preserves a pending link and the
  accepting account and mutation through relaunch. A lost connection
  displays “Your acceptance is saved. Try again when you’re connected.”
  The open sheet retries while active. A fresh authenticated install can
  recover one outstanding email invitation from the server. With multiple
  email invitations, use the original link to choose the intended one.
  For a copied link across installation, reopen the original or use the
  system Paste control in Kebab after installation and sign-in.
- **Authorization.** The migration reuses canonical membership, immutable
  activity, receipts, and permissions. Revocation removes invite-only
  access and reconciles the open thread, feed, activity, search and local
  media cache. Independent membership survives. Previously issued signed
  entry-media URLs expire on their existing 60-second lease.
- **Hosting.** The approved GitHub Pages hostname was retained. A minimal
  owner-root Pages site serves the Apple association file. The original
  project site serves the generic landing. The base URL contains no target
  metadata. The capability remains in the fragment and the page loads no
  third-party scripts. The install CTA uses the existing TestFlight link
  during the beta. A public App Store listing will enable a store CTA.

See [Build 113 multiplayer status](MULTIPLAYER-STATUS.md#client-113) for
the hosted migration, signed archive, test results and distribution status.

The simulator verified the two-tap recipient path from a canonical HTTPS
link to the redacted sheet and then the exact entry. The web fallback and
authenticated email recovery were verified independently. There is no public
App Store listing for this beta. Copied links use original-link reopening or
explicit paste to recover after installation.
