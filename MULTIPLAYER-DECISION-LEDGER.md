# Kebab multiplayer v1 decision ledger

**Updated:** December 28, 2026

## Settled product and architecture rules

- `Entry` remains the canonical root and reply object on iOS, web, search, notifications, and deep links.
- Shared content appears in the normal chronological All feed. There is no multiplayer mode or ranked feed.
- Access comes only from an explicit active share membership/grant; invites, references, and URLs never grant read access by themselves.
- Each author alone edits or deletes their contribution. Shared deletion becomes a safe tombstone and preserves surviving descendants.
- Hide is per-user feed state and does not alter canonical content or another user's view.
- Offline mutations use client-generated mutation IDs. Shared edits compare an expected revision and reject stale writes.
- Activity events are immutable; notifications are per-user projections containing identifiers and generic category copy, never content snippets or attachment URLs.
- The release branch, production data/policies/configuration, and existing default-off single-player path are out of scope for mutation.

## Recorded v1 defaults

These defaults make the isolated demo and unapplied contract deterministic. They are recorded explicitly and are not represented as approved production policy.

| Decision | v1 default |
|---|---|
| Invite permission | Share-context creator only. |
| Initial recipients | One recipient; schema supports additional members later. |
| Invite expiry | Seven days. |
| Access-request expiry | Thirty days. |
| Leave behavior | Access ends; authored contributions remain as shared history or tombstones. |
| Private to shared | Explicit action on the same canonical entry ID. |
| Direct comment sharing | Deferred; replies inherit thread access. |
| Restore deleted content | Deferred; no user-facing restore in v1. |
| Tombstone retention | Indefinite in the demo fixture; production retention requires approval. |
| Hide semantics | Removes the context from that user's feed while direct authorized thread access remains. |
| Notification unread state | Created unread, marked read individually, chronological, generic copy only. |
| Push | Deferred; in-app activity inbox only. |
| Invite web behavior | Generic pre-auth landing; retain only the opaque token; resume after auth/install when a deployed flow exists. |
| Attachment URL lifetime | Demo returns no real URL. Production contract targets short-lived authorization and requires staging validation. |

## Deferred production decisions

- Final retention/restoration policy for tombstones and account deletion.
- Whether active non-creator members may later invite.
- Final invitation and access-request durations.
- Exact notification categories, grouping, mute semantics, and push defaults.
- Approved domain, web authentication, deferred install continuation, and authenticated web reading.
- Immediate revocation mechanism for already-issued attachment URLs.

## Live-readiness constraints discovered during implementation

- The mock is the only runnable adapter. The Swift live shell stays unavailable
  until its DTO-returning RPC contract is reconciled with the migration and the
  result is validated with real A/B/C JWTs on approved staging.
- Revocation must purge persisted feed, search, media, and URL caches even on a
  cold start. The demo's in-memory accessible-set diff is not sufficient proof
  of that production boundary.
- Attachment sharing stays blocked until signing happens behind a
  server-controlled maximum TTL and post-revocation URL/file-cache behavior is
  verified.
- Invite tokens are exactly 32 random bytes encoded as 43 characters of
  unpadded base64url. SQL, iOS, and web must reject every other length or
  alphabet.
- A mutation receipt is valid only for the same actor, operation, and canonical
  request fingerprint. Reusing a mutation ID for different intent must fail
  closed rather than replay an unrelated result.
