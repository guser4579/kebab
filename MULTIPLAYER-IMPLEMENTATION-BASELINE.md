# Kebab multiplayer v1 implementation baseline

**Captured:** December 28, 2026
**Feature branch:** `codex/multiplayer-v1`
**Base:** `origin/release/1.0-readiness` at `a861415`
**Release branch changes:** none

## Repository and environment

- The primary repository is `/Users/seanforquer/Documents/kebab-main`; this work runs only in the isolated worktree `/Users/seanforquer/Documents/Codex/Kebab-Multiplayer-v1`.
- Remote state was fetched before branching. `origin/main` was `60b92ff`; the current release tip was `a861415` and contains 27 additional release-hardening commits.
- The app is wired directly to the production Supabase project in `kebab/kebab/kebabApp.swift` and `supabase/config.toml`. No approved staging credentials or environment switch are present.
- Supabase CLI and Docker are unavailable. Checked-in migrations are incremental and do not reconstruct the live schema. No migration will be applied from this worktree.
- Xcode 27.3 and iOS 26.5/27.0 simulators are available. The untouched baseline ran 255 tests in 15 suites successfully.

## Existing architecture to preserve

| Area | Current contract | Multiplayer seam / gap |
|---|---|---|
| Canonical content | `Entry` represents roots and recursive replies with stable UUID identity, author, `parent_id`, and `root_id`. | Add nullable share context plus revision and tombstone metadata without creating a second content model. |
| Feed | `FeedStore` consumes chronological `get_feed_page`; shared rows already render as normal `Entry` rows. | Server RPC and cache validation are owner-only. Shared rows must be authorized by context membership and remain chronological. |
| Thread | `EntryRepository.fetchComments` and existing detail views render arbitrary recursive replies. | RLS is owner-only; shared deletion currently cascades instead of preserving a tombstone. |
| Offline writes | Root and reply outboxes persist client UUIDs. Reply duplicate recovery verifies a committed payload before retiring local text. | Restored replies do not auto-drain after reconnect. Other multiplayer mutations need mutation IDs and revision checks. |
| Local cache/search | Feed and full corpus snapshots are account-scoped, excluded from backup, and purged at sign-out. | Revocation needs targeted purge; widening entry RLS without explicit rules could leak stale shared content through search. |
| Attachments | Stable owner-scoped keys; files are private and signed, images are in a bucket whose private-delivery rollout is still externally blocked. | Owner-folder storage policies cannot authorize a collaborator. Shared attachments require normalized entry authorization and staging validation. |
| Activity | `RecentActivityStore` is device-local reading history. | No immutable server activity events or per-user notification projection exists. |
| Deep links | Reminder notifications buffer an entry UUID until the app can resolve it. | No universal-link router, associated-domain entitlement, invite continuation, or activity route exists. |
| Web | Only the static legal site exists. | A generic invite landing can be built locally; approved domain, auth continuation, AASA deployment, and authenticated reading remain external work. |

## Current authorization boundary

- Entry SELECT/INSERT/UPDATE/DELETE policies compare `auth.uid()` with `entries.user_id`.
- `get_feed_page` filters both roots and comment counts by the signed-in author.
- Direct content updates are unconditional and revision-unaware; deletes hard-delete/cascade.
- `is_content_hidden` masks canonical content and is not a per-user feed hide.
- Profiles are self-readable only, so a production collaborator picker needs a bounded server lookup rather than a browsable directory.
- A link does not currently represent a typed Kebab reference. Multiplayer references must bypass ordinary link-preview fetching.

## Implementation boundary for this branch

1. Add backward-compatible multiplayer fields to `Entry` and preserve them through all local copy helpers.
2. Add a protocol shared by a secure Supabase RPC adapter and a deterministic actor-backed demo adapter. The demo never silently falls through to production.
3. Add a durable multiplayer reply outbox that auto-drains on reconnect with stable mutation IDs and lost-ack deduplication.
4. Add a default-off `multiplayer_v1` launch flag and a runnable two-user demo showing share, accept, All feed, existing thread, reply, notification, hide, locked reference/access request, offline retry, conflict, and revocation behavior.
5. Add an unapplied additive SQL contract and adversarial SQL fixture for later staging introspection and validation.
6. Add a local generic web invite landing and AASA template without deployment changes or private metadata.
7. Keep the existing single-player app and default launch path unchanged.

## External blockers

- Approved disposable staging project/accounts and authoritative schema introspection.
- Verification that shared image delivery is actually private and that signed URLs expire/revoke as intended.
- Approved Kebab web domain, AASA hosting, app associated-domain entitlement, App Store destination, and web authentication/deferred continuation.
- Production policy approval for retention/restoration and final invite/access-request durations.

## Direct-share implementation delta

- The inventory above describes the original checkout. A disposable local
  PostgreSQL, GoTrue, PostgREST, and Mailpit stack now runs the two multiplayer
  migrations and exercises real authenticated sessions. It uses a minimal
  fixture for legacy tables missing from the repository migration history.
- The feature uses explicit alternate-backend configuration for Debug. The
  live repository replaced the initial uncallable adapter and the demo UI.
- Authenticated operators share to a verified email through one atomic RPC.
  Onboarding is a separate, email-bound claim used only for an unknown address.
- Existing outbox, thread rendering, All pagination and feed actions are reused.
  Shared reads are refreshed in memory and are excluded from persisted search.
- Runtime parity with production’s complete legacy schema remains a staging
  gate. No migration has been applied remotely.
