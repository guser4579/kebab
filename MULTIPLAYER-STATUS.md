# Kebab multiplayer v1

December 28, 2026 · `codex/multiplayer-v1`

Kebab uses its regular iOS feed, composer, entry and comment screens for sharing.
Enter the recipient’s email from the share button below a standalone entry.
A verified existing account receives active membership and one Activity Center
item immediately. An unregistered email receives a seven-day onboarding link
that opens the shared entry after the recipient signs in with that verified email.

## Run in Xcode

Open `kebab/kebab.xcodeproj` in this worktree with the `kebab` Debug scheme.
In **Edit Scheme → Run → Arguments**, add `-multiplayer_v1 YES` and set these
environment variables for the local or approved staging project.

| Variable | Value for the disposable local services |
| --- | --- |
| `KEBAB_MULTIPLAYER_SUPABASE_URL` | `http://127.0.0.1:55440` |
| `KEBAB_MULTIPLAYER_SUPABASE_KEY` | The anonymous key printed by the local gateway |

Keep simulator signing set to **Sign to Run Locally** so the Supabase SDK can
store the session in Keychain. Sign in separately as `avery@kebab.example`
and `blake@kebab.example` using the codes from local Mailpit
(`http://127.0.0.1:55443`). Use the seeded picnic entry or create a text entry.
Tap **Share entry** next to **Resurface entry**, enter Blake’s email and tap
**Share**. On Blake’s simulator open **All** or the bell in the app header,
then open the shared thread. All refreshes on foreground entry and every
15 seconds while the app is active. The recipient’s action menu has
**Hide from All** and **Leave shared entry**.

The feature requires an explicit alternate backend in Debug. The production
project cannot be selected by the multiplayer flag, and the release scheme
continues to use the single-player routes. Both the mock and its launch flag
have been removed.

## Disposable local backend

Requires PostgreSQL 18 with pgcrypto, PostgREST, GoTrue, Mailpit, and Node.
The tests were run with PostgreSQL 18.6, PostgREST 16.5, and GoTrue from
Supabase Auth revision `bd9b93f`. Run everything below from the worktree root.
Use a new local cluster listening only on loopback port 55438. The GoTrue
database must be called `postgres` and its setup administrator `postgres`.
The paths in the first command are examples for Homebrew PostgreSQL.

```sh
fixture="$(mktemp -d /tmp/kebab-multiplayer.XXXXXXXX)"
pgbin=/opt/homebrew/opt/postgresql@18/bin
"$pgbin/initdb" -D "$fixture/db" -A trust -U postgres
"$pgbin/pg_ctl" -D "$fixture/db" -l "$fixture/postgres.log" \
  -o "-h 127.0.0.1 -k $fixture -p 55438" start
db='postgresql://postgres@127.0.0.1:55438/postgres?sslmode=disable'
"$pgbin/psql" -X -v ON_ERROR_STOP=1 "$db" -c \
  'create schema auth; create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls; create role authenticator login noinherit; grant anon, authenticated to authenticator; grant usage on schema auth to anon, authenticated, service_role;'
node supabase/tests/multiplayer_local_services.mjs /absolute/path/to/gotrue
```

The foreground Node process starts real GoTrue, PostgREST, and Mailpit
processes. In another terminal, open the worktree root and apply only to the
explicit loopback connection below. The fixture baseline supplies the small
part of the legacy schema that the checked-in migrations do not reconstruct.
The original authorization matrix runs before the direct-share migration
because that later migration removes client access to the old acceptance
endpoints.

```sh
db='postgresql://postgres@127.0.0.1:55438/postgres?sslmode=disable'
PGOPTIONS='-c kebab.multiplayer_fixture_target=disposable -c kebab.allow_multiplayer_authorization_fixture=on' \
  /opt/homebrew/opt/postgresql@18/bin/psql -X -v ON_ERROR_STOP=1 "$db" \
  -f supabase/tests/multiplayer_local_baseline.sql \
  -f supabase/migrations/20260815_feed_pagination.sql \
  -f supabase/migrations/20260819_entry_reminders.sql \
  -f supabase/migrations/20261228_multiplayer_v1.sql \
  -f supabase/tests/multiplayer_v1_authorization.sql \
  -f supabase/migrations/20261229_multiplayer_direct_share.sql \
  -c "notify pgrst, 'reload schema';"
node supabase/tests/multiplayer_live_test.mjs
node supabase/tests/multiplayer_live_test.mjs --seed-ui
npm --prefix multiplayer-web test
```

## Milestones and validation

- **Schema and authorization.** `20261228_multiplayer_v1.sql` defines the
  collaboration context, member state, canonical entry revisions, tombstones,
  references, access requests, activity and mutation receipts.
  `20261229_multiplayer_direct_share.sql` adds email-bound onboarding claims,
  atomic direct sharing, generic inbox rows, per-viewer feed visibility,
  canonical metadata in collection reads, and shared-owner resurface.
  It prevents old clients from inserting context-less shared replies and seals
  the new attachment bucket for client delivery. The original SQL matrix
  passed on local PostgreSQL with its expiry fixture corrected.
- **iOS integration.** The share control uses the supplied SVG and the
  resurface action’s sizing and alignment. The flame glyph and counter
  treatments are hidden throughout the UI. Existing reaction counts and
  client/backend methods remain available. Shared author actions and replies use
  the authenticated RPCs, and offline replies use the existing on-disk outbox
  and stable IDs. Shared rows are memory-only in the feed and excluded from the
  private search corpus. Open threads refresh access while active.
- **Live API verification.** The HTTP test passes with real GoTrue-issued
  tokens, PostgREST, and PostgreSQL. Coverage includes immediate grants,
  outsider denial, typed reference redaction, access requests, replay and
  revision conflicts, author-only tombstones, preserved descendants,
  hide/leave/revoke, generic notifications, and automatic onboarding claims.
- **Simulator and regressions.** The signed Debug build passed 260 Swift tests
  in 16 suites. Using two separate iPhone 17 simulators and real email OTPs,
  Avery shared from the entry action row and Blake received it in All and
  Activity Center. The activity item opened a thread with the pre-existing
  comment and a locked reference. With PostgREST paused, Blake’s comment was
  present on disk in the outbox. After relaunch and service recovery there was
  one matching entry, one reply event, and no pending outbox record. Avery’s
  Activity Center linked to the exact reply. The web landing tests passed.
- **Staging boundary.** The database ran only on loopback with fixture data.
  Staging must reconcile the actual legacy schema, policies and triggers,
  account-deletion retention, storage, approved HTTPS domain and AASA.
  Shared uploads and downloads await a server-bounded delivery mechanism.
  Hosted onboarding and post-install continuation await the deployment domain.
