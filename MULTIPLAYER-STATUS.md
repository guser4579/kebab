# Kebab multiplayer v1 status

**Updated:** December 28, 2026
**Branch:** `codex/multiplayer-v1`
**Worktree:** `/Users/seanforquer/Documents/Codex/Kebab-Multiplayer-v1`
**Base:** untouched `origin/release/1.0-readiness` at `a861415`

## Outcome

The first multiplayer vertical slice is complete as a deterministic,
feature-flagged **mock-only** iOS demo. The existing app remains the default
launch path. An additive, unapplied Supabase migration and rollback-only
authorization fixture specify the intended server boundary, but live
multiplayer remains disabled until the schema/client contract is reconciled
and validated on an approved disposable Supabase project.

The playable slice covers:

- Avery (A) sharing one canonical existing entry and thread with Blake (B);
- a one-recipient opaque invite with a seven-day expiry;
- acceptance into the normal chronological All feed;
- the pre-existing reply, new replies, author-only edit/delete, revision
  conflicts, and safe tombstones;
- per-user hide without changing Avery's feed, plus leave/revoke behavior;
- locked private references, redacted metadata, and access requests;
- generic chronological activity notifications and precise authorized links;
- durable offline replies, automatic reconnect drain, lost-ack replay, and
  exactly-once application; and
- private attachment authorization with no exposed storage path.

## Run the iOS demo

1. Open
   `/Users/seanforquer/Documents/Codex/Kebab-Multiplayer-v1/kebab/kebab.xcodeproj`
   in Xcode.
2. Select the `kebab` scheme, a current iPhone simulator, and the Debug
   configuration.
3. In **Product → Scheme → Edit Scheme → Run → Arguments**, add these launch
   arguments:

   ```text
   -multiplayer_v1 YES
   -multiplayer_demo YES
   ```

4. Run the app. Confirm the header says **Multiplayer v1 lab** and **MOCK
   ONLY**. If it does not, stop: the demo adapter was not selected.
5. As **Avery**, tap **Share with Blake**. The app creates an opaque invite and
   then exposes the system share sheet through **Share invite link**.
6. Switch to **Blake** and tap **Accept invitation**. Open the shared card to
   see the existing `Bring a blanket` reply.
7. Turn **Network** off, add a reply, and confirm it remains visibly queued.
   Turn Network on; it synchronizes automatically and appears once.
8. Switch to Avery and open **Activity** to see Blake's generic reply event.
   Open it to navigate to the exact contribution. Each author can use the
   ellipsis menu only on their own contribution.
9. As Blake, open the thread to see the locked private reference and request
   access. Return to All and tap **Hide from my All feed**; switch to Avery to
   confirm Avery's entry was not removed.
10. Use **Reset** to return to the deterministic initial fixture. Reset also
    invalidates all previously issued demo invite tokens and clears the demo
    outboxes.

The demo is selected only when **both** flags are present in a Debug build.
There is no automatic live-to-mock fallback, and Release builds cannot select
the demo adapter.

## Run verification

From the worktree root:

```sh
cd kebab
xcodebuild test \
  -project kebab.xcodeproj \
  -scheme kebab \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO

cd ../multiplayer-web
npm test
```

The SQL files are intentionally not runnable against the configured project.
After approved staging introspection and migration review, an operator must
explicitly enable the two safety settings documented at the top of
`supabase/tests/multiplayer_v1_authorization.sql`. The fixture always ends in
`ROLLBACK`.

## Milestone record

### Milestone 0 — repository and backend inventory

**Status:** complete

- Read the technical brief, source decision ledger, implementation plan, and
  build prompt in full.
- Fetched current GitHub refs and created this isolated worktree without
  changing, resetting, rebasing, or merging the release branch.
- Mapped the canonical `Entry`, feed, thread, caches, search, outboxes,
  attachments, auth, notification, link, web, migration, and test seams.
- Verified that the configured Supabase project is production-wired, checked-in
  migrations are not a complete baseline, and no approved staging/local
  Supabase target is available.
- Untouched baseline: **255 tests in 15 suites passed**.

### Milestone 1 — authorization and data contract

**Status:** local contract complete; runtime validation blocked

- Added an unapplied additive migration for share contexts, explicit
  memberships, hashed expiring invites, per-user hide, entry revisions,
  tombstones, idempotency receipts, typed private references, access requests,
  immutable activity, generic notification projections, and private attachment
  metadata.
- Added restrictive entry policies, RLS on collaboration tables, storage
  policies tied to canonical entry authorization, fixed empty `search_path` on
  every security-definer function, and explicit grants/revokes.
- Added a deterministic A/B/C adversarial fixture covering private regressions,
  outsider denial, expiry, revocation, duplicate acceptance, author rules,
  stale revisions, tombstones, redaction, storage, notifications, and
  exactly-once retry.
- Mutation receipts bind actor, operation, and a canonical SHA-256 request
  fingerprint; same-ID/different-intent reuse now fails closed. The fixture
  explicitly checks changed invite and reply payloads.
- PostgreSQL 18 parsing accepted **148 migration statements** and **77 fixture
  statements**. All 15 mutation RPCs have matching replay/record fingerprints,
  and all 25 security-definer functions have fixed empty search paths. No SQL
  was applied to any remote project.

### Milestone 2 — canonical iOS models and client boundary

**Status:** complete for the demo; live adapter blocked

- Extended canonical `Entry` decoding and copy helpers with nullable share,
  revision, mutation, update, and tombstone fields while preserving legacy
  defaults.
- Added one `MultiplayerClient` boundary, deterministic actor-backed demo
  implementation, and an explicitly unavailable live shell.
- The live shell expects cohesive `multiplayer_v1_*` DTO RPC wrappers while the
  unapplied migration currently exposes lower-level `multiplayer_*` RPCs. It
  cannot be instantiated until those contracts match and staging validates
  decoding, RLS, storage, and JWT behavior.

### Milestone 3 — cache-first/outbox behavior

**Status:** demo outbox complete; live persistent purge blocked

- Added account-bound atomic reply records with stable mutation and entry IDs.
- Replies persist before network work, survive store reconstruction, auto-drain
  on reconnect, retry a lost acknowledgement with the same IDs, and retire only
  after confirmation.
- The demo store compares the complete accessible-entry set and exposes exact
  removed IDs through a purge callback. Production feed/search/media caches do
  not yet connect that callback, and a cold start cannot infer prior access from
  an empty snapshot. Persistent revocation purge therefore remains a live-use
  blocker and needs a seeded-cache cold-start test.

### Milestone 4 — playable feature-flagged UI

**Status:** complete

- Added a default-off `multiplayer_v1` gate plus an independent Debug-only
  `multiplayer_demo` gate.
- Added the Avery/Blake switcher, online/offline control, normal All feed,
  existing thread, composer, pending reply state, system share sheet, activity
  inbox, author actions, tombstones, locked reference, access request, and
  per-user hide.
- The simulator build installed and launched with both flags on an iPhone 17;
  visual smoke verification confirmed the mock-only screen and initial fixture.

### Milestone 5 — safe invitation web surface

**Status:** local surface complete; deployment blocked

- Added a dependency-free static landing page for strict
  `/invite/<opaque-token>` routes.
- The page is generic, never fetches or reflects private metadata, never embeds
  the token in HTML or logs, and uses no analytics, storage, cookies, or
  Supabase credential.
- Added no-store, CSP, no-referrer, no-frame, and noindex protections, plus an
  AASA template restricted to `/invite/*`.
- Web, iOS, and SQL share an exact 43-character unpadded-base64url token grammar
  and strict `https://kebab.example/invite/<opaque-token>` route. The placeholder
  host must be changed in both client surfaces after domain approval.

### Milestone 6 — adversarial and regression verification

**Status:** complete for locally executable checks

- Final iOS run: **266 tests in 17 suites passed**, including all 255 existing
  regressions and 11 new multiplayer/feature-flag tests.
- Covered two users plus an outsider, invite expiry/revocation, thread
  visibility, author-only mutations, stale conflicts, hide/leave, tombstones,
  reference redaction, access requests, attachment denial, lost-ack retry,
  duplicate prevention, generic notifications, strict links, and cache purge.
- `npm test` passed for valid/invalid routes, token non-reflection, zero request
  logging, generic HTML, privacy headers, and exact universal-link generation.
- Adversarial review found no P0 blocker for the isolated demo. It identified
  payload-unbound SQL idempotency and token grammar drift; both were repaired
  before the final commit. Persistent cache purge and server-bounded attachment
  URL expiry remain explicit live-use blockers.

### Milestone 7 — integration and handoff

**Status:** complete

- The default single-player launch path is unchanged and the complete existing
  suite passes.
- No production data, policy, credential, billing, deployment, App Store
  setting, release branch, or original dirty checkout was changed.
- Final static checks and test rerun passed. All implementation and handoff
  changes are included in the feature-branch commit.

## External blockers and required next actions

1. Obtain an approved disposable Supabase project and authoritative schema
   introspection; reconcile the migration with every existing trigger, policy,
   grant, function, and bucket before applying it.
2. Choose one live RPC/DTO contract, implement matching server wrappers or
   change the Swift adapter, then validate all A/B/C authorization assertions
   with real JWTs. Future wrappers must derive identity from `auth.uid()` rather
   than trust caller-supplied actor IDs. The current live adapter is deliberately
   unavailable.
3. Integrate revocation with persisted feed/search/media/URL caches and prove a
   cold-start purge from a pre-seeded cache.
4. Add a server-controlled attachment signer with a bounded TTL; verify expiry,
   revocation latency, and URL/file-cache purge. Already-issued signed URLs
   cannot be revoked sooner than their TTL under the proposed design.
5. Approve tombstone/account-deletion identity retention and final invite,
   access-request, and notification policies.
6. Approve an HTTPS domain, replace `kebab.example` and the AASA placeholders,
   configure Associated Domains/App Store fallback/web auth, deploy, and test
   universal links on a real device.

**Next safe action:** staging introspection and live contract reconciliation.
