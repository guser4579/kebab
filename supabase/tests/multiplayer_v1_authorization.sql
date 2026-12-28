-- =============================================================================
-- Kebab multiplayer_v1 deterministic A/B/C authorization matrix
-- =============================================================================
-- NEVER run this against production. This fixture inserts deterministic auth
-- users and content. It is intended only for a disposable local/staging
-- database after 20261228_multiplayer_v1.sql has been applied.
--
-- Safety is fail-closed:
--   1. the two SET LOCAL lines below are commented out, so a default run raises
--      before inserting anything;
--   2. all work is enclosed in one transaction; and
--   3. the final statement is ROLLBACK, never COMMIT.
--
-- To run on an explicitly approved disposable target, uncomment BOTH lines.
-- The repository's baseline migrations are incomplete, so first reconcile the
-- target schema with supabase/_audit_introspect.sql.
-- =============================================================================

begin;

-- set local kebab.allow_multiplayer_authorization_fixture = 'on';
-- set local kebab.multiplayer_fixture_target = 'disposable';

do $$
begin
  if current_setting('kebab.allow_multiplayer_authorization_fixture', true) is distinct from 'on'
     or current_setting('kebab.multiplayer_fixture_target', true) is distinct from 'disposable' then
    raise exception 'Refusing to run: enable both disposable-fixture safety switches';
  end if;
end;
$$;

-- Deterministic identities and objects.
-- A = creator/entry author, B = invitee/reply author, C = adversarial outsider.
insert into auth.users(
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-00000000000a',
   'authenticated', 'authenticated', 'multiplayer-a@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-00000000000b',
   'authenticated', 'authenticated', 'multiplayer-b@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-00000000000c',
   'authenticated', 'authenticated', 'multiplayer-c@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now())
on conflict (id) do nothing;

insert into public.entries(
  id, user_id, parent_id, root_id, depth, content, created_at,
  is_content_hidden, revision, updated_at
)
values
  ('10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-00000000000a',
   null, '10000000-0000-4000-8000-000000000001', 0,
   'A shared root', '2026-12-28 12:00:00+00', false, 0, '2026-12-28 12:00:00+00'),
  ('10000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-00000000000a',
   null, '10000000-0000-4000-8000-000000000002', 0,
   'A private linked target', '2026-12-28 12:01:00+00', false, 0, '2026-12-28 12:01:00+00'),
  ('10000000-0000-4000-8000-000000000003', '00000000-0000-4000-8000-00000000000a',
   '10000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 1,
   'A pre-existing reply', '2026-12-28 12:02:00+00', false, 0, '2026-12-28 12:02:00+00');

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);

-- Existing single-player direct writes remain valid for private rows.
insert into public.entries(
  id, user_id, parent_id, root_id, depth, content, created_at,
  is_content_hidden, revision, updated_at
) values (
  '10000000-0000-4000-8000-000000000005', '00000000-0000-4000-8000-00000000000a',
  null, '10000000-0000-4000-8000-000000000005', 0,
  'private regression', '2026-12-28 11:59:00+00', false, 0, '2026-12-28 11:59:00+00'
);
update public.entries set content = 'private regression edited'
where id = '10000000-0000-4000-8000-000000000005';
delete from public.entries where id = '10000000-0000-4000-8000-000000000005';
do $$
begin
  if exists (select 1 from public.entries where id = '10000000-0000-4000-8000-000000000005') then
    raise exception 'ASSERTION FAILED: private single-player delete regressed';
  end if;
end;
$$;

select set_config(
  'kebab.fixture.context_id',
  public.multiplayer_share_entry(
    '10000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001'
  )::text,
  true
);

-- Once shared, even A's direct update path is closed; the revision-aware RPC
-- below is the only supported edit route.
update public.entries set content = 'direct shared bypass'
where id = '10000000-0000-4000-8000-000000000001';
do $$
begin
  if exists (
    select 1 from public.entries
    where id = '10000000-0000-4000-8000-000000000001'
      and content = 'direct shared bypass'
  ) then
    raise exception 'ASSERTION FAILED: direct shared update bypassed revision RPC';
  end if;
end;
$$;

-- A creates a one-recipient invite. The raw token exists only in this fixture
-- and function call; the database stores its SHA-256 digest.
select set_config('kebab.fixture.invite_expires_at', expires_at::text, true)
from public.multiplayer_create_invite(
  current_setting('kebab.fixture.context_id')::uuid,
  '00000000-0000-4000-8000-00000000000b',
  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000002'
);
do $$
begin
  if current_setting('kebab.fixture.invite_expires_at')::timestamptz
       not between now() + interval '6 days 23 hours'
               and now() + interval '7 days 1 hour' then
    raise exception 'ASSERTION FAILED: invite does not use the 7-day default';
  end if;
end;
$$;

-- A mutation replay is valid only for the exact canonical request. Reusing
-- create_invite's actor+mutation+operation with another token must fail.
do $$
begin
  begin
    perform 1 from public.multiplayer_create_invite(
      current_setting('kebab.fixture.context_id')::uuid,
      '00000000-0000-4000-8000-00000000000b',
      'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee',
      '20000000-0000-4000-8000-000000000002'
    );
    raise exception 'ASSERTION FAILED: changed invite payload reused mutation receipt';
  exception when unique_violation then null;
  end;
  begin
    perform 1 from public.multiplayer_create_invite(
      current_setting('kebab.fixture.context_id')::uuid,
      '00000000-0000-4000-8000-00000000000b',
      repeat('z', 42),
      '20000000-0000-4000-8000-000000000019'
    );
    raise exception 'ASSERTION FAILED: non-43-character invite token accepted';
  exception when invalid_parameter_value then null;
  end;
end;
$$;

-- C cannot redeem an invite addressed to B and learns no context metadata.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000c', true);
do $$
begin
  begin
    perform public.multiplayer_accept_invite(
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      '20000000-0000-4000-8000-000000000003'
    );
    raise exception 'ASSERTION FAILED: C accepted B invite';
  exception when insufficient_privilege then null;
  end;
  if exists (select 1 from public.entries where id = '10000000-0000-4000-8000-000000000001') then
    raise exception 'ASSERTION FAILED: C read shared root before membership';
  end if;
end;
$$;

-- B accepts. Retrying the exact mutation is idempotent and emits one event.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
select public.multiplayer_accept_invite(
  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000004'
);
select public.multiplayer_accept_invite(
  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  '20000000-0000-4000-8000-000000000004'
);

do $$
begin
  if (select count(*) from public.multiplayer_activity_events
      where kind = 'invite_accepted' and actor_id = '00000000-0000-4000-8000-00000000000b') <> 1 then
    raise exception 'ASSERTION FAILED: duplicate invite-accepted activity';
  end if;
  if not exists (select 1 from public.entries where id = '10000000-0000-4000-8000-000000000001') then
    raise exception 'ASSERTION FAILED: B cannot read shared root';
  end if;
  if (select count(*) from public.multiplayer_get_thread('10000000-0000-4000-8000-000000000001')) <> 2 then
    raise exception 'ASSERTION FAILED: existing thread context is not visible to B';
  end if;
  if (select count(*) from public.multiplayer_get_feed_page()) <> 1 then
    raise exception 'ASSERTION FAILED: shared root is not in B All feed';
  end if;
end;
$$;

-- Simulate an offline retry: the same client reply id + mutation is submitted
-- twice after reconnect. Exactly one entry, activity event, and notification
-- projection may exist.
select public.multiplayer_append_reply(
  '10000000-0000-4000-8000-000000000004',
  current_setting('kebab.fixture.context_id')::uuid,
  '10000000-0000-4000-8000-000000000001',
  'B offline reply',
  '20000000-0000-4000-8000-000000000005'
);
select public.multiplayer_append_reply(
  '10000000-0000-4000-8000-000000000004',
  current_setting('kebab.fixture.context_id')::uuid,
  '10000000-0000-4000-8000-000000000001',
  'B offline reply',
  '20000000-0000-4000-8000-000000000005'
);

do $$
begin
  begin
    perform public.multiplayer_append_reply(
      '10000000-0000-4000-8000-000000000004',
      current_setting('kebab.fixture.context_id')::uuid,
      '10000000-0000-4000-8000-000000000001',
      'B changed the replay payload',
      '20000000-0000-4000-8000-000000000005'
    );
    raise exception 'ASSERTION FAILED: changed reply payload reused mutation receipt';
  exception when unique_violation then null;
  end;
end;
$$;

do $$
begin
  if (select count(*) from public.entries where id = '10000000-0000-4000-8000-000000000004') <> 1 then
    raise exception 'ASSERTION FAILED: offline retry duplicated B reply';
  end if;
  if (select count(*) from public.multiplayer_activity_events
      where kind = 'reply_added' and entry_id = '10000000-0000-4000-8000-000000000004') <> 1 then
    raise exception 'ASSERTION FAILED: offline retry duplicated reply activity';
  end if;
end;
$$;

-- B cannot edit or delete A's root.
do $$
begin
  begin
    perform public.multiplayer_update_entry(
      '10000000-0000-4000-8000-000000000001', 1, 'B rewrote A',
      '20000000-0000-4000-8000-000000000006'
    );
    raise exception 'ASSERTION FAILED: B edited A root';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.multiplayer_delete_entry(
      '10000000-0000-4000-8000-000000000001', 1,
      '20000000-0000-4000-8000-000000000007'
    );
    raise exception 'ASSERTION FAILED: B deleted A root';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- A performs one revision-aware edit; the same old expected revision then
-- fails with serialization_failure rather than overwriting newer intent.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
do $$
begin
  if (select count(*)
      from public.multiplayer_notifications n
      join public.multiplayer_activity_events ev on ev.id = n.event_id
      where n.user_id = '00000000-0000-4000-8000-00000000000a'
        and ev.kind in ('invite_accepted', 'reply_added')) <> 2 then
    raise exception 'ASSERTION FAILED: A did not receive generic invite/reply notifications';
  end if;
end;
$$;
select public.multiplayer_update_entry(
  '10000000-0000-4000-8000-000000000001', 1, 'A revised root',
  '20000000-0000-4000-8000-000000000008'
);
do $$
begin
  begin
    perform public.multiplayer_update_entry(
      '10000000-0000-4000-8000-000000000001', 1, 'A stale overwrite',
      '20000000-0000-4000-8000-000000000009'
    );
    raise exception 'ASSERTION FAILED: stale revision overwrote newer content';
  exception when serialization_failure then null;
  end;
end;
$$;

-- Register shared attachment metadata. B can see/sign through entry access; C
-- cannot enumerate metadata or satisfy the storage SELECT predicate.
select public.multiplayer_register_attachment(
  '40000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-00000000000a/40000000-0000-4000-8000-000000000001/fixture.pdf',
  'application/pdf', 128,
  '20000000-0000-4000-8000-00000000000a'
);
insert into storage.objects(bucket_id, name, owner_id)
values (
  'multiplayer-entry-files',
  '00000000-0000-4000-8000-00000000000a/40000000-0000-4000-8000-000000000001/fixture.pdf',
  '00000000-0000-4000-8000-00000000000a'
);

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
do $$
begin
  if (select count(*) from public.multiplayer_attachments
      where id = '40000000-0000-4000-8000-000000000001') <> 1 then
    raise exception 'ASSERTION FAILED: B cannot authorize shared attachment';
  end if;
  if not exists (
    select 1 from storage.objects
    where bucket_id = 'multiplayer-entry-files'
      and name = '00000000-0000-4000-8000-00000000000a/40000000-0000-4000-8000-000000000001/fixture.pdf'
  ) then
    raise exception 'ASSERTION FAILED: B cannot read shared storage object metadata';
  end if;
end;
$$;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000c', true);
do $$
begin
  if exists (select 1 from public.multiplayer_attachments
             where id = '40000000-0000-4000-8000-000000000001') then
    raise exception 'ASSERTION FAILED: C enumerated shared attachment metadata';
  end if;
  if exists (
    select 1 from storage.objects
    where bucket_id = 'multiplayer-entry-files'
      and name = '00000000-0000-4000-8000-00000000000a/40000000-0000-4000-8000-000000000001/fixture.pdf'
  ) then
    raise exception 'ASSERTION FAILED: C read shared storage object metadata';
  end if;
end;
$$;

-- A adds a reference to A's private target. B receives only locked + opaque
-- reference id, never target id/title/body/attachment metadata, and may create
-- a 30-day request without gaining access.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
select public.multiplayer_create_reference(
  '30000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000002',
  '20000000-0000-4000-8000-00000000000b'
);

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
do $$
declare
  v_state text;
  v_target uuid;
begin
  select access_state, target_entry_id into v_state, v_target
  from public.multiplayer_resolve_references('10000000-0000-4000-8000-000000000001');
  if v_state <> 'locked' or v_target is not null then
    raise exception 'ASSERTION FAILED: private reference leaked its target';
  end if;
  if exists (select 1 from public.entries where id = '10000000-0000-4000-8000-000000000002') then
    raise exception 'ASSERTION FAILED: B read private target through reference';
  end if;
end;
$$;
select public.multiplayer_request_access(
  '30000000-0000-4000-8000-000000000001',
  '20000000-0000-4000-8000-00000000000c'
);
do $$
begin
  if exists (select 1 from public.entries where id = '10000000-0000-4000-8000-000000000002') then
    raise exception 'ASSERTION FAILED: requesting access implicitly granted access';
  end if;
  if not exists (
    select 1 from public.multiplayer_list_access_requests()
    where direction = 'outgoing' and state = 'pending'
      and expires_at between now() + interval '29 days 23 hours'
                         and now() + interval '30 days 1 hour'
  ) then
    raise exception 'ASSERTION FAILED: access request does not use the 30-day default';
  end if;
end;
$$;

-- Generic-notification schema: no private content or URL-bearing columns.
do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'multiplayer_notifications'
      and column_name in ('title', 'body', 'snippet', 'content', 'url', 'preview_url')
  ) then
    raise exception 'ASSERTION FAILED: notification table can carry private snippets';
  end if;
end;
$$;

-- B owns B's reply and deletion leaves a content-free tombstone visible to A.
select public.multiplayer_delete_entry(
  '10000000-0000-4000-8000-000000000004', 0,
  '20000000-0000-4000-8000-00000000000d'
);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
do $$
begin
  if not exists (
    select 1 from public.entries
    where id = '10000000-0000-4000-8000-000000000004'
      and user_id = '00000000-0000-4000-8000-00000000000b'
      and deleted_at is not null and content = '' and attachments is null
  ) then
    raise exception 'ASSERTION FAILED: B tombstone not preserved for A';
  end if;
end;
$$;

-- Hide removes the root from B's feed but keeps direct/thread access.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
select public.multiplayer_set_hidden(
  current_setting('kebab.fixture.context_id')::uuid, true,
  '20000000-0000-4000-8000-00000000000e'
);
do $$
begin
  if (select count(*) from public.multiplayer_get_feed_page()) <> 0 then
    raise exception 'ASSERTION FAILED: hidden context remains in B feed';
  end if;
  if not exists (select 1 from public.entries where id = '10000000-0000-4000-8000-000000000001') then
    raise exception 'ASSERTION FAILED: hide incorrectly removed B access';
  end if;
end;
$$;

-- Leave removes all context access, including B's own authored reply. Authored
-- history remains intact for active A.
select public.multiplayer_set_hidden(
  current_setting('kebab.fixture.context_id')::uuid, false,
  '20000000-0000-4000-8000-00000000000f'
);
select public.multiplayer_leave_context(
  current_setting('kebab.fixture.context_id')::uuid,
  '20000000-0000-4000-8000-000000000010'
);
do $$
begin
  if exists (select 1 from public.entries
             where id in ('10000000-0000-4000-8000-000000000001',
                          '10000000-0000-4000-8000-000000000004')) then
    raise exception 'ASSERTION FAILED: leaver retained context access';
  end if;
  if exists (select 1 from public.multiplayer_notifications) then
    raise exception 'ASSERTION FAILED: leaver retained notification access';
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
do $$
begin
  if not exists (select 1 from public.entries
                 where id = '10000000-0000-4000-8000-000000000004'
                   and user_id = '00000000-0000-4000-8000-00000000000b') then
    raise exception 'ASSERTION FAILED: leave destroyed B authored history';
  end if;
end;
$$;

-- Expired and explicitly revoked invites cannot be accepted. Use reset role
-- only to age the disposable fixture row; application roles cannot do this.
select * from public.multiplayer_create_invite(
  current_setting('kebab.fixture.context_id')::uuid,
  '00000000-0000-4000-8000-00000000000b',
  'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
  '20000000-0000-4000-8000-000000000011'
);
reset role;
update public.multiplayer_invites
set created_at = now() - interval '8 days', expires_at = now() - interval '1 second'
where token_hash = extensions.digest(
  convert_to('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', 'UTF8'), 'sha256'
);
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
do $$
begin
  begin
    perform public.multiplayer_accept_invite(
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      '20000000-0000-4000-8000-000000000012'
    );
    raise exception 'ASSERTION FAILED: expired invite accepted';
  exception when invalid_parameter_value then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
select set_config('kebab.fixture.revoked_invite_id', invite_id::text, true)
from public.multiplayer_create_invite(
  current_setting('kebab.fixture.context_id')::uuid,
  '00000000-0000-4000-8000-00000000000b',
  'ccccccccccccccccccccccccccccccccccccccccccc',
  '20000000-0000-4000-8000-000000000013'
);
select public.multiplayer_revoke_invite(
  current_setting('kebab.fixture.revoked_invite_id')::uuid,
  '20000000-0000-4000-8000-000000000014'
);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
do $$
begin
  begin
    perform public.multiplayer_accept_invite(
      'ccccccccccccccccccccccccccccccccccccccccccc',
      '20000000-0000-4000-8000-000000000015'
    );
    raise exception 'ASSERTION FAILED: revoked invite accepted';
  exception when invalid_parameter_value then null;
  end;
end;
$$;

-- Reinvite B, then creator revocation removes entries, attachments, activity,
-- and notifications on B's next authorized read.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
select * from public.multiplayer_create_invite(
  current_setting('kebab.fixture.context_id')::uuid,
  '00000000-0000-4000-8000-00000000000b',
  'ddddddddddddddddddddddddddddddddddddddddddd',
  '20000000-0000-4000-8000-000000000016'
);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
select public.multiplayer_accept_invite(
  'ddddddddddddddddddddddddddddddddddddddddddd',
  '20000000-0000-4000-8000-000000000017'
);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000a', true);
select public.multiplayer_revoke_member(
  current_setting('kebab.fixture.context_id')::uuid,
  '00000000-0000-4000-8000-00000000000b',
  '20000000-0000-4000-8000-000000000018'
);
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000b', true);
do $$
begin
  if exists (select 1 from public.entries
             where id = '10000000-0000-4000-8000-000000000001') then
    raise exception 'ASSERTION FAILED: revoked B retained root access';
  end if;
  if exists (select 1 from public.multiplayer_attachments) then
    raise exception 'ASSERTION FAILED: revoked B retained attachment metadata';
  end if;
  if exists (select 1 from public.multiplayer_activity_events)
     or exists (select 1 from public.multiplayer_notifications) then
    raise exception 'ASSERTION FAILED: revoked B retained activity/notifications';
  end if;
end;
$$;

-- C remains unable to read any shared/private object throughout.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000000c', true);
do $$
begin
  if exists (select 1 from public.entries
             where id in ('10000000-0000-4000-8000-000000000001',
                          '10000000-0000-4000-8000-000000000002',
                          '10000000-0000-4000-8000-000000000004')) then
    raise exception 'ASSERTION FAILED: outsider C read protected content';
  end if;
end;
$$;

rollback;
