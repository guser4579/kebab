# Kebab multiplayer v1

December 28, 2026 · `codex/multiplayer-v1` · Supabase `bjhyaqjimicxtgulvnrl`

Implementation commit `50df3d58eb36cf762a32f6d476dd6605f6df36dc`.

The production backend is deployed on Supabase Free. Existing Kebab accounts
receive sharing access immediately. The recipient sees the entry in All and a
generic Activity Center item. Shared entries retain author-controlled edits,
threaded collaboration, per-user hide and leave, and deletion tombstones.

## Hosted deployment

Management API migration `20261228155535`
(`kebab_multiplayer_v1_hosted_134c996b868b`) applied six components in one
transaction. Bundle SHA-256
`134c996b868b3cf69e9d413b48c3b2cec94a9f0e36caa4ba5f266f14aa70af4c`.

| Component | SHA-256 |
| --- | --- |
| `20261228_multiplayer_v1.sql` | `4be87fe5e6964bf569559705a1daf7baad47f55211e46bd98d86bd7da31de49e` |
| `20261229_multiplayer_direct_share.sql` | `fbdf950992c17e770d47721f5509a149ebe65da9f6d9a5b9001b3b1a1e9f49f7` |
| `20261230090000_multiplayer_v1_hosted_compat.sql` | `966edeec2e2ee044362405fdb7cc7cf5ddcee650fde775edb09452aab9662a22` |
| `20261231090000_multiplayer_v1_security_hardening.sql` | `320873411cf1fb33d55c99f4dc5da93dccf06df545a99b74150783c5fa0aa2ab` |
| `20261231101500_multiplayer_v1_account_retirement.sql` | `2ad64b451392170d77d22db93a512b14c26fe9732ba597e939ded33acd678e7b` |
| `20261231103000_multiplayer_v1_read_projections.sql` | `be0031b89b0b03c7604989bfbc27a2805bda127159a07c8bcc3919156ccef4c7` |

Management API migration `20261228161110`
(`kebab_multiplayer_v1_http_conflicts_c9fbac8bf552`) applied
`20261231110000_multiplayer_v1_http_conflicts.sql`. File SHA-256
`1bb1e79f9bd4d45d497f7115f18e172a4ab911ec91092cf028ba692206f573bb`.
Bundle SHA-256
`c9fbac8bf5525537faad03f266ec3e1c4df03892140b18b6f803620d151fd1d5`.
Hosted requests with stale revisions previously timed out with SQLSTATE
`40001`. The two mutation RPCs now return `PT409` without committing the write.

Edge Function `multiplayer-media` version 3 is active with JWT verification
enabled. Bundle SHA-256
`4f1b536416b9ccf4cad623d1f0806bee243b2c43182c027e15c28a508280fd1a`.
The function revalidates the user, checks media authorization in the
database, and uses a 60-second signed download URL on the public API origin.
The private multiplayer bucket denies direct client delivery. Legacy bucket
settings remain as they were. Entries with legacy media URLs or legacy
attachments stay outside shared content until a private transfer is available.
The final catalog audit found 15 multiplayer tables with RLS and 54
`SECURITY DEFINER` functions with fixed empty search paths. The `anon`
role can execute none of the 61 multiplayer functions.

Reproduce release payloads from the worktree root with
`node supabase/operations/hosted_multiplayer_release.mjs --plan`,
`--patch-plan`, and `--edge-plan`. The corresponding apply modes take the
exact project ref and reviewed SHA-256. The operation reads a local Supabase
credential in memory. Production secrets and logical backups are excluded
from Git.

## Backup and reconciliation

- The read-only hosted baseline showed PostgreSQL 17.6, 14 legacy entry
  columns, owner-only entry policies, the existing feed RPC, three storage
  buckets and an empty migration ledger. The first migration adds six
  entry fields. The multiplayer tables have RLS enabled and authenticated
  callers cannot execute internal or service-only helpers.
- A five-minute Supabase CLI read-only login over a TLS-verified session
  pooler produced a 633,706-byte native `pg_dump --format=custom` archive
  at 15:30 UTC. It contains 531 catalog entries. SHA-256
  `94fb86e32f98f7b199669aa5c129a48b0e6e149300fcff0ff06c595e8015cd17`.
  A last-minute repeat hit pooler authentication failure. The verified
  original archive remained usable, and the pre-deploy inventory was refreshed.
- The private UNIX-socket restore recovered 11 users, 1,608 entries,
  98 collections and 68 object metadata records. The restore used the
  application and supported managed schemas while omitting local Vault and
  managed event triggers. It restored database data and Storage metadata.
  Storage object bytes remain in Storage. The original six-file release
  replayed twice with identical legacy fingerprints.
- At 15:51 UTC the pre-deploy inventory showed 11 active accounts, 1,609
  entries, 98 collections and 68 objects. Storage inventory SHA-256
  `e4196b813bda8e2ea426f6c23d4e82f1c6f2e91916b1cd5017a26e45b15d8882`.
  The original 11 account IDs, 1,608 entry IDs, 98 collection IDs and 68
  object IDs were still present after deployment. Collection and Storage
  metadata fingerprints matched the original snapshot. Private evidence
  is stored in `/Users/seanforquer/Documents/Codex/Kebab-Hosted-Multiplayer-Evidence.RxfpLJ`.
  Final production counts returned to 11 active accounts, 98 collections and
  68 Storage objects. The active account IDs match the backup. The hosted
  tests retained 25 disabled synthetic Auth identities and 29 authored
  synthetic tombstones through the account-retirement design.

## Verification

- The complete local iOS suite passed 263 tests in 16 suites. The local
  SQL authorization matrix, hosted compatibility and retirement/security
  fixtures, four-account GoTrue/PostgREST contract, invite web tests, and
  five Edge handler tests passed.
- Native XCUITest on two signed iPhone 17 simulators used the hosted
  project with synthetic accounts. Avery shared using the supplied
  entry-row Share asset beside Resurface. Blake saw the entry in All and
  a generic Activity item, then posted a reply from the thread. Avery
  subsequently saw the reply. The flame remained hidden. The native
  test result and attachments are in `/tmp/kebab-native-ui-evidence`.
  The private evidence folder also holds selected simulator screenshots.
- The final hosted four-account contract passed and verified cleanup of all
  four fixtures. It covered direct sharing, generic activity, threaded
  replies, revision conflicts, private-reference approval, duplicate
  requests, hide, leave, onboarding claims, legacy private-entry CRUD,
  and preservation of a collaborator's reply after account retirement.
  Hosted Realtime delivered two recipient invalidations and zero outsider
  payload. The test waits for Postgres Changes readiness before writing.
  The app refetches authorized data after signals and retains foreground
  polling as a fallback. The hosted media probe returned the exact
  synthetic bytes through a signed URL while direct Storage delivery stayed
  private. The run log is `hosted-contract-final.log` in the private evidence
  folder.
- The on-disk outbox and relaunch recovery were exercised in the local
  two-simulator GoTrue/PostgREST verification. Hosted duplicate sends and
  revision conflicts are covered by the hosted HTTP contract.
- The server tombstones authored shared content, preserves collaborator
  descendants, disables access from issued tokens, and performs supported
  Auth soft deletion. Tombstones retain a minimal identity for immutable
  attribution. The Edge cleanup worker removes authorized orphan objects and
  resumes finalization of interrupted retirements. The hosted audit confirmed
  25 finalized retirements, eight completed cleanup items and zero pending
  cleanup items or in-flight media transfers. Account retirement invokes the
  worker. Periodic scheduling for abandoned uploads is a follow-up.
  Operators can drain a bounded batch with
  `node supabase/operations/hosted_multiplayer_release.mjs --maintenance bjhyaqjimicxtgulvnrl`.
  Version 3 verifies the invoking database role and returned zero queued
  items in the final operator check.

## TestFlight and invite routing

On December 28 the refreshed build and upload lists for Kebab app
`6760504777` ended at build 97. Xcode then uploaded the Apple
Distribution-signed iOS Release build 1.0 (98) to team `CPAS7LJ7Q5`
as TestFlight Internal Only. App Store Connect reports the upload
**Complete** and the build **Ready to Test**, assigned to the existing
`kebab-beta` internal group. [Build 1.0 (98)](https://appstoreconnect.apple.com/teams/bac57de8-15c9-4e49-a501-eb98556b2659/apps/6760504777/testflight/ios/1e0542b8-e0d1-41bf-8d2c-1f9a3958e94e)

The archive source is client-only commit
`fe814de0d73ab79e234344270e32ff2137987a3e` in
`codex/multiplayer-testflight-98`, based on verified backend commit
`c1009747a5db697fbaa659df8c3dcea2a4b7c82b`. The packaged Release app
enables hosted multiplayer and Realtime with normal sign-in. The signed
IPA contains no synthetic QA sign-in bootstrap. The hosted backend
received no configuration, migration, or function changes.

All 263 Release tests passed, including the packaged multiplayer enablement
check. The local iPhone 17 simulator build launched to normal sign-in.
Installing the TestFlight-delivered binary from this session requires
Mac App Store authentication to download TestFlight or an eligible
connected Apple device. The App Store sign-in prompt remains open.
Release evidence is in
`/Users/seanforquer/Documents/Codex/Kebab-TestFlight-98-Evidence.pGc8FyMi`.
The upload did not enter App Store Review.

Invite links remain a follow-up for new-recipient onboarding. The current
web landing passes its local tests. A compatible authenticated free host with
privacy-preserving routing and a matching iOS Associated Domains entitlement
was unavailable. GitHub Pages project routing and the existing Supabase
function prefix cannot provide that root association for this release.
Direct sharing and activity between authenticated Kebab users work on the
hosted backend independently of the invite page.

## Run and verify from the worktree

Internal testers can select Kebab 1.0 (98) in TestFlight and sign in to two
existing Kebab accounts. For source-level QA, open `kebab/kebab.xcodeproj`
using the `kebab` Debug scheme. For an explicitly
authorized hosted QA session, set `KEBAB_MULTIPLAYER_SUPABASE_URL` to
`https://bjhyaqjimicxtgulvnrl.supabase.co` and set
`KEBAB_MULTIPLAYER_SUPABASE_KEY` to that project's publishable key. Use launch
arguments `-multiplayer_v1 YES`, `-multiplayer_production_qa YES`, and
`-multiplayer_realtime_v1 YES`. Sign in as two distinct Kebab accounts.
From a standalone entry, tap Share next to Resurface and enter the other
user's email. The recipient can open it from All or Activity Center,
reply in the thread, or use the entry menu to hide or leave.

For disposable loopback verification, start PostgreSQL with auth roles,
GoTrue, PostgREST and Mailpit using
`supabase/tests/multiplayer_local_services.mjs`. The default gateway is
`http://127.0.0.1:55440` with Mailpit at port 55443. Use
`KEBAB_LOCAL_GATEWAY_PORT` to start a second fixture set. Initialize legacy
tables using `multiplayer_local_baseline.sql`, `20260815_feed_pagination.sql`
and `20260819_entry_reminders.sql`. The original authorization fixture runs
after 20261228 and before the direct-share change. Apply the full release and
conflict patch using the `--sql` and `--patch-sql` output through
`psql --single-transaction`, then reload PostgREST and run
`node supabase/tests/multiplayer_live_test.mjs --verify-projections`. These
fixtures require the explicit disposable opt-in settings in each SQL file.

## Recovery

Pause new shares and onboarding claims by revoking authenticated execution
of `multiplayer_share_with_email(uuid,text,text,uuid)` and
`multiplayer_claim_onboarding(text,uuid)`. Pause new media access by
revoking authenticated execution of
`multiplayer_begin_media_upload(uuid,uuid,text,bigint,uuid)` and service-role
execution of `multiplayer_authorize_media_download(uuid,uuid)`. Issued
media URLs expire in at most 60 seconds. Restore the reviewed grants once
the issue is resolved. Preserve canonical rows, memberships and legacy
storage objects while paused. Rehearse any restore in an isolated database
before changing hosted data.
