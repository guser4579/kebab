-- =============================================================================
-- Multiplayer v1 security/media/realtime hardening regression fixture
-- =============================================================================
-- NEVER run this against production. Apply migrations through
-- 20261231090000 to an approved disposable local/staging database first.
-- This fixture is fail-closed and rolls back every row it creates.

begin;

-- set local kebab.allow_multiplayer_security_fixture = 'on';
-- set local kebab.multiplayer_fixture_target = 'disposable';

do $$
begin
  if current_setting('kebab.allow_multiplayer_security_fixture', true) is distinct from 'on'
     or current_setting('kebab.multiplayer_fixture_target', true) is distinct from 'disposable' then
    raise exception 'Refusing to run: enable both disposable-fixture safety switches';
  end if;
end;
$$;

-- A = author, B = active recipient, C = outsider.
insert into auth.users(
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-00000000031a',
   'authenticated', 'authenticated', 'security-a@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-00000000031b',
   'authenticated', 'authenticated', 'security-b@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-00000000031c',
   'authenticated', 'authenticated', 'security-c@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now())
on conflict (id) do nothing;

insert into public.entries(
  id, user_id, parent_id, root_id, depth, content, created_at,
  is_content_hidden, revision, updated_at
)
values (
  '31000000-0000-4000-8000-000000000001',
  '00000000-0000-4000-8000-00000000031a',
  null, '31000000-0000-4000-8000-000000000001', 0,
  'Security fixture shared root', now(), false, 0, now()
);

-- Migration invariants: fail closed, private bucket, no unsafe public columns.
do $$
declare
  v_signal_columns text[];
begin
  if not exists (
    select 1 from storage.buckets
    where id = 'multiplayer-entry-files' and public = false
  ) then
    raise exception 'ASSERTION FAILED: multiplayer media bucket is not private';
  end if;
  if has_table_privilege('authenticated', 'public.multiplayer_media_transfers', 'SELECT')
     or has_table_privilege('authenticated', 'public.multiplayer_media_cleanup_queue', 'SELECT') then
    raise exception 'ASSERTION FAILED: application role can read media internals';
  end if;
  if has_function_privilege(
       'authenticated', 'public.multiplayer_authorize_media_upload(uuid,uuid)', 'EXECUTE'
     ) or has_function_privilege(
       'authenticated', 'public.multiplayer_complete_media_upload(uuid,uuid,uuid)', 'EXECUTE'
     ) or has_function_privilege(
       'authenticated', 'public.multiplayer_authorize_media_download(uuid,uuid)', 'EXECUTE'
     ) or has_function_privilege(
       'authenticated', 'public.multiplayer_run_security_cleanup()', 'EXECUTE'
     ) then
    raise exception 'ASSERTION FAILED: Edge/service RPC granted to application role';
  end if;
  select array_agg(c.column_name order by c.ordinal_position)
  into v_signal_columns
  from information_schema.columns c
  where c.table_schema = 'public' and c.table_name = 'multiplayer_realtime_signals';
  if v_signal_columns is distinct from array[
    'id', 'user_id', 'context_id', 'kind', 'subject_id',
    'created_at', 'expires_at'
  ]::text[] then
    raise exception 'ASSERTION FAILED: realtime signal gained a private payload column';
  end if;
end;
$$;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031a', true);

-- A shares directly to existing B. The token is hashed by the RPC and is not
-- copied into signals, notifications, or shared rows.
select set_config(
  'kebab.fixture.security_context_id',
  (public.multiplayer_share_with_email(
    '31000000-0000-4000-8000-000000000001',
    'security-b@example.invalid',
    'sssssssssssssssssssssssssssssssssssssssssss',
    '32000000-0000-4000-8000-000000000001'
  )->>'context_id'),
  true
);

do $$
begin
  if current_setting('kebab.fixture.security_context_id', true) is null then
    raise exception 'ASSERTION FAILED: direct share did not return a context';
  end if;
  if (select revision from public.entries
      where id = '31000000-0000-4000-8000-000000000001') <> 1 then
    raise exception 'ASSERTION FAILED: share revision boundary changed';
  end if;
end;
$$;

-- A prepares media. The application-facing result is deliberately opaque and
-- contains neither object_path nor bucket_id.
select set_config(
  'kebab.fixture.upload_one',
  (public.multiplayer_begin_media_upload(
    '31000000-0000-4000-8000-000000000001',
    '33000000-0000-4000-8000-000000000001',
    'image/jpeg', 128,
    '32000000-0000-4000-8000-000000000002'
  )->>'upload_id'),
  true
);

do $$
declare
  v_replay jsonb;
begin
  v_replay := public.multiplayer_begin_media_upload(
    '31000000-0000-4000-8000-000000000001',
    '33000000-0000-4000-8000-000000000001',
    'image/jpeg', 128,
    '32000000-0000-4000-8000-000000000002'
  );
  if v_replay ? 'object_path' or v_replay ? 'bucket_id'
     or v_replay->>'upload_id' is distinct from current_setting('kebab.fixture.upload_one') then
    raise exception 'ASSERTION FAILED: begin upload leaked a path or replay changed';
  end if;
  begin
    perform public.multiplayer_begin_media_upload(
      '31000000-0000-4000-8000-000000000001',
      '33000000-0000-4000-8000-000000000001',
      'image/png', 128,
      '32000000-0000-4000-8000-000000000002'
    );
    raise exception 'ASSERTION FAILED: changed upload reused a mutation receipt';
  exception when unique_violation then null;
  end;
  begin
    perform 1 from public.multiplayer_authorize_media_upload(
      '00000000-0000-4000-8000-00000000031a',
      current_setting('kebab.fixture.upload_one')::uuid
    );
    raise exception 'ASSERTION FAILED: app role executed Edge upload authorization';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects(name, bucket_id, owner_id)
    values ('forged/path', 'multiplayer-entry-files', auth.uid()::text);
    raise exception 'ASSERTION FAILED: app role wrote directly to private multiplayer storage';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- B and C cannot prepare media for A's entry.
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031b', true);
do $$
begin
  begin
    perform public.multiplayer_begin_media_upload(
      '31000000-0000-4000-8000-000000000001',
      '33000000-0000-4000-8000-000000000002',
      'image/jpeg', 128,
      '32000000-0000-4000-8000-000000000003'
    );
    raise exception 'ASSERTION FAILED: recipient prepared media for another author';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031c', true);
do $$
begin
  begin
    perform public.multiplayer_begin_media_upload(
      '31000000-0000-4000-8000-000000000001',
      '33000000-0000-4000-8000-000000000003',
      'image/jpeg', 128,
      '32000000-0000-4000-8000-000000000004'
    );
    raise exception 'ASSERTION FAILED: outsider prepared media for another author';
  exception when insufficient_privilege then null;
  end;
end;
$$;

-- Trusted Edge authorizes the transfer with the JWT-derived actor. It sees the
-- private path; the client never does. A local postgres insert simulates the
-- Edge Storage API after validating body length and media type.
reset role;
set local role service_role;
select set_config('kebab.fixture.media_bucket', a.bucket_id, true),
       set_config('kebab.fixture.media_path', a.object_path, true)
from public.multiplayer_authorize_media_upload(
  '00000000-0000-4000-8000-00000000031a',
  current_setting('kebab.fixture.upload_one')::uuid
) a;

do $$
begin
  if current_setting('kebab.fixture.media_bucket') <> 'multiplayer-entry-files'
     or current_setting('kebab.fixture.media_path') <>
       '00000000-0000-4000-8000-00000000031a/33000000-0000-4000-8000-000000000001/payload' then
    raise exception 'ASSERTION FAILED: Edge upload authorization is not normalized';
  end if;
end;
$$;

reset role;
insert into storage.objects(name, bucket_id, owner_id, metadata)
values (
  current_setting('kebab.fixture.media_path'),
  current_setting('kebab.fixture.media_bucket'),
  '00000000-0000-4000-8000-00000000031a',
  '{"size":127,"mimetype":"image/jpeg"}'::jsonb
);

set local role service_role;
do $$
begin
  begin
    perform public.multiplayer_complete_media_upload(
      '00000000-0000-4000-8000-00000000031a',
      current_setting('kebab.fixture.upload_one')::uuid,
      '32000000-0000-4000-8000-000000000005'
    );
    raise exception 'ASSERTION FAILED: finalize accepted the wrong stored size';
  exception when insufficient_privilege then null;
  end;
end;
$$;

reset role;
update storage.objects
set metadata = '{"size":128,"mimetype":"image/png"}'::jsonb
where bucket_id = current_setting('kebab.fixture.media_bucket')
  and name = current_setting('kebab.fixture.media_path');

set local role service_role;
do $$
begin
  begin
    perform public.multiplayer_complete_media_upload(
      '00000000-0000-4000-8000-00000000031a',
      current_setting('kebab.fixture.upload_one')::uuid,
      '32000000-0000-4000-8000-000000000005'
    );
    raise exception 'ASSERTION FAILED: finalize accepted the wrong stored media type';
  exception when insufficient_privilege then null;
  end;
end;
$$;

reset role;
update storage.objects
set metadata = '{"size":128,"mimetype":"image/jpeg"}'::jsonb
where bucket_id = current_setting('kebab.fixture.media_bucket')
  and name = current_setting('kebab.fixture.media_path');

set local role service_role;
select public.multiplayer_complete_media_upload(
  '00000000-0000-4000-8000-00000000031a',
  current_setting('kebab.fixture.upload_one')::uuid,
  '32000000-0000-4000-8000-000000000005'
);

do $$
begin
  if (select count(*) from public.multiplayer_authorize_media_download(
        '00000000-0000-4000-8000-00000000031a',
        '33000000-0000-4000-8000-000000000001'
      ) d where d.max_age_seconds = 300) <> 1
     or (select count(*) from public.multiplayer_authorize_media_download(
        '00000000-0000-4000-8000-00000000031b',
        '33000000-0000-4000-8000-000000000001'
      ) d where d.max_age_seconds = 300) <> 1
     or (select count(*) from public.multiplayer_authorize_media_download(
        '00000000-0000-4000-8000-00000000031c',
        '33000000-0000-4000-8000-000000000001'
      )) <> 0 then
    raise exception 'ASSERTION FAILED: media read authorization matrix is wrong';
  end if;
end;
$$;

-- B sees only B's generic invalidations; C sees none.
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031b', true);
do $$
begin
  if (select count(*) from public.multiplayer_realtime_signals) = 0 then
    raise exception 'ASSERTION FAILED: recipient received no generic invalidation';
  end if;
  if exists (
    select 1 from public.multiplayer_realtime_signals
    where user_id <> auth.uid()
  ) then
    raise exception 'ASSERTION FAILED: realtime RLS exposed another user signal';
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031c', true);
do $$
begin
  if exists (select 1 from public.multiplayer_realtime_signals) then
    raise exception 'ASSERTION FAILED: outsider received a realtime signal';
  end if;
end;
$$;

-- The payload guard rejects both URL leakage and unnormalized attachment JSON,
-- even when a privileged caller attempts to write directly.
reset role;
do $$
begin
  begin
    update public.entries
    set content = 'leak https://project.supabase.co/storage/v1/object/sign/entry-files/private'
    where id = '31000000-0000-4000-8000-000000000001';
    raise exception 'ASSERTION FAILED: storage URL entered shared content';
  exception when invalid_parameter_value then null;
  end;
  begin
    update public.entries
    set attachments = '[{"type":"image","url":"https://private.invalid/x"}]'::jsonb
    where id = '31000000-0000-4000-8000-000000000001';
    raise exception 'ASSERTION FAILED: attachment JSON entered a shared row';
  exception when invalid_parameter_value then null;
  end;
end;
$$;

-- Create a second prepared transfer, then age it to exercise service cleanup.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031a', true);
select public.multiplayer_append_reply(
  '31000000-0000-4000-8000-000000000002',
  current_setting('kebab.fixture.security_context_id')::uuid,
  '31000000-0000-4000-8000-000000000001',
  'A reply with an expired pending upload',
  '32000000-0000-4000-8000-000000000006'
);
select set_config(
  'kebab.fixture.upload_two',
  (public.multiplayer_begin_media_upload(
    '31000000-0000-4000-8000-000000000002',
    '33000000-0000-4000-8000-000000000002',
    'application/pdf', 64,
    '32000000-0000-4000-8000-000000000007'
  )->>'upload_id'),
  true
);

reset role;
update public.multiplayer_media_transfers
set created_at = now() - interval '1 hour', expires_at = now() - interval '1 minute'
where id = current_setting('kebab.fixture.upload_two')::uuid;

set local role service_role;
select public.multiplayer_run_security_cleanup();
reset role;
do $$
begin
  if not exists (
    select 1 from public.multiplayer_media_transfers
    where id = current_setting('kebab.fixture.upload_two')::uuid and state = 'expired'
  ) or not exists (
    select 1 from public.multiplayer_attachments
    where id = '33000000-0000-4000-8000-000000000002' and deleted_at is not null
  ) or not exists (
    select 1 from public.multiplayer_media_cleanup_queue
    where attachment_id = '33000000-0000-4000-8000-000000000002' and reason = 'expired'
  ) then
    raise exception 'ASSERTION FAILED: expired transfer was not revoked and queued';
  end if;
end;
$$;

-- A tombstones the root. Logical media authorization is revoked immediately;
-- physical removal remains a leased, retryable service operation.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031a', true);
select public.multiplayer_delete_entry(
  '31000000-0000-4000-8000-000000000001', 1,
  '32000000-0000-4000-8000-000000000008'
);

reset role;
do $$
begin
  if not exists (
    select 1 from public.entries
    where id = '31000000-0000-4000-8000-000000000001'
      and deleted_at is not null and deleted_by = '00000000-0000-4000-8000-00000000031a'
      and content = '' and attachments is null
  ) then
    raise exception 'ASSERTION FAILED: shared tombstone retained private payload';
  end if;
  if not exists (
    select 1 from public.multiplayer_media_cleanup_queue
    where attachment_id = '33000000-0000-4000-8000-000000000001'
      and reason = 'entry_tombstoned'
  ) then
    raise exception 'ASSERTION FAILED: tombstoned media was not queued';
  end if;
  begin
    update public.entries
    set deleted_at = null, deleted_by = null, content = 'resurrected secret'
    where id = '31000000-0000-4000-8000-000000000001';
    raise exception 'ASSERTION FAILED: privileged write resurrected tombstone';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.entries
    where id = '31000000-0000-4000-8000-000000000001';
    raise exception 'ASSERTION FAILED: privileged write hard-deleted a shared tombstone';
  exception when insufficient_privilege then null;
  end;
end;
$$;

set local role service_role;
do $$
begin
  if exists (
    select 1 from public.multiplayer_authorize_media_download(
      '00000000-0000-4000-8000-00000000031a',
      '33000000-0000-4000-8000-000000000001'
    )
  ) then
    raise exception 'ASSERTION FAILED: tombstoned media remained downloadable';
  end if;
end;
$$;

select set_config('kebab.fixture.cleanup_id', cleanup_id::text, true)
from public.multiplayer_media_cleanup_batch(1)
limit 1;
select public.multiplayer_media_cleanup_ack(
  current_setting('kebab.fixture.cleanup_id')::uuid, true, null
);

reset role;
do $$
begin
  if not exists (
    select 1 from public.multiplayer_media_cleanup_queue
    where id = current_setting('kebab.fixture.cleanup_id')::uuid
      and completed_at is not null and attempts = 1
  ) then
    raise exception 'ASSERTION FAILED: cleanup lease/ack contract failed';
  end if;
  if exists (
    select 1 from public.entries e
    where e.share_context_id is not null and (
      (e.attachments is not null and e.attachments not in ('null'::jsonb, '[]'::jsonb))
      or position('/storage/v1/object/' in lower(coalesce(e.content, ''))) > 0
    )
  ) then
    raise exception 'ASSERTION FAILED: shared fixture leaked a media payload';
  end if;
  if exists (select 1 from pg_catalog.pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_catalog.pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public'
         and tablename = 'multiplayer_realtime_signals'
     ) then
    raise exception 'ASSERTION FAILED: generic signal table is not in realtime publication';
  end if;
end;
$$;

-- A recipient-only account can still be removed by the legacy account path.
-- Cascading membership removal emits a generic invalidation to the remaining
-- active member without retaining the deleted user's signal rows.
select set_config(
  'kebab.fixture.a_membership_signals_before',
  (select count(*)::text from public.multiplayer_realtime_signals
   where user_id = '00000000-0000-4000-8000-00000000031a'
     and kind = 'membership_changed'),
  true
);
delete from auth.users where id = '00000000-0000-4000-8000-00000000031b';
do $$
begin
  if exists (
    select 1 from public.multiplayer_share_members
    where user_id = '00000000-0000-4000-8000-00000000031b'
  ) or (select count(*) from public.multiplayer_realtime_signals
        where user_id = '00000000-0000-4000-8000-00000000031a'
          and kind = 'membership_changed')
       <= current_setting('kebab.fixture.a_membership_signals_before')::bigint then
    raise exception 'ASSERTION FAILED: recipient account deletion did not invalidate membership';
  end if;
end;
$$;

-- Account retirement is fail-closed until Edge removes every legacy object.
-- The bounded service inventory excludes the new multiplayer bucket.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('link-preview-images', 'link-preview-images', true, 10485760, null)
on conflict (id) do nothing;
insert into storage.objects(name, bucket_id, owner_id, metadata)
values (
  'retirement-orphan-preview', 'link-preview-images',
  '00000000-0000-4000-8000-00000000031a',
  '{"size":1,"mimetype":"image/jpeg"}'::jsonb
);

set local role service_role;
do $$
begin
  if (select count(*) from public.multiplayer_account_storage_objects(
       '00000000-0000-4000-8000-00000000031a'
     )) <> 1 or exists (
    select 1 from public.multiplayer_account_storage_objects(
      '00000000-0000-4000-8000-00000000031a'
    ) where bucket_id = 'multiplayer-entry-files'
  ) then
    raise exception 'ASSERTION FAILED: legacy retirement inventory is not bounded by bucket/owner';
  end if;
end;
$$;

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031a', true);
do $$
begin
  begin
    perform public.multiplayer_prepare_account_deletion(
      '32000000-0000-4000-8000-000000000009'
    );
    raise exception 'ASSERTION FAILED: retirement ignored an owned legacy object';
  exception when sqlstate '55000' then null;
  end;
end;
$$;

reset role;
delete from storage.objects
where bucket_id = 'link-preview-images' and name = 'retirement-orphan-preview';

-- Give prepare one private legacy row to remove, in addition to the shared
-- reply it must tombstone without touching descendants owned by other users.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-00000000031a', true);
insert into public.entries(
  id, user_id, parent_id, root_id, depth, content, created_at,
  is_content_hidden, revision, updated_at
) values (
  '31000000-0000-4000-8000-000000000003',
  '00000000-0000-4000-8000-00000000031a',
  null, '31000000-0000-4000-8000-000000000003', 0,
  'Private row removed at retirement', now(), false, 0, now()
);

select set_config(
  'kebab.fixture.retirement_result',
  public.multiplayer_prepare_account_deletion(
    '32000000-0000-4000-8000-000000000009'
  )::text,
  true
);

do $$
declare
  v_retry jsonb;
begin
  v_retry := public.multiplayer_prepare_account_deletion(
    '32000000-0000-4000-8000-000000000009'
  );
  if v_retry is distinct from current_setting('kebab.fixture.retirement_result')::jsonb
     or not (v_retry->>'prepared')::boolean then
    raise exception 'ASSERTION FAILED: account prepare retry changed its result';
  end if;
  if exists (
    select 1 from public.multiplayer_get_thread(
      '31000000-0000-4000-8000-000000000001'
    )
  ) then
    raise exception 'ASSERTION FAILED: retired JWT retained shared read access';
  end if;
  begin
    insert into public.entries(
      id, user_id, parent_id, root_id, depth, content, created_at,
      is_content_hidden, revision, updated_at
    ) values (
      '31000000-0000-4000-8000-000000000004',
      '00000000-0000-4000-8000-00000000031a',
      null, '31000000-0000-4000-8000-000000000004', 0,
      'post-retirement write', now(), false, 0, now()
    );
    raise exception 'ASSERTION FAILED: retired JWT wrote a legacy entry';
  exception when insufficient_privilege then null;
  end;
end;
$$;

reset role;
do $$
begin
  begin
    update public.multiplayer_share_members
    set state = 'active', revoked_at = null, hidden_at = null
    where context_id = current_setting('kebab.fixture.security_context_id')::uuid
      and user_id = '00000000-0000-4000-8000-00000000031a';
    raise exception 'ASSERTION FAILED: privileged write reactivated a retired member';
  exception when insufficient_privilege then null;
  end;
  if exists (
    select 1 from public.entries
    where id = '31000000-0000-4000-8000-000000000003'
  ) or exists (
    select 1 from public.entries
    where user_id = '00000000-0000-4000-8000-00000000031a'
      and share_context_id is not null and (
        deleted_at is null or content <> '' or attachments is not null
      )
  ) or exists (
    select 1 from public.multiplayer_share_members
    where user_id = '00000000-0000-4000-8000-00000000031a' and state = 'active'
  ) then
    raise exception 'ASSERTION FAILED: prepare left account-owned data active';
  end if;
end;
$$;

set local role service_role;
do $$
begin
  begin
    perform public.multiplayer_finalize_account_retirement(
      '00000000-0000-4000-8000-00000000031a'
    );
    raise exception 'ASSERTION FAILED: finalize accepted a live Auth identity';
  exception when sqlstate '55000' then null;
  end;
end;
$$;

-- Simulate the one catalog property SQL relies on after the real GoTrue Admin
-- soft-delete call. GoTrue integration separately verifies credential/session
-- obfuscation and deletion.
reset role;
update auth.users set deleted_at = now()
where id = '00000000-0000-4000-8000-00000000031a';

set local role service_role;
select public.multiplayer_finalize_account_retirement(
  '00000000-0000-4000-8000-00000000031a'
);

reset role;
do $$
begin
  if not exists (
    select 1 from public.multiplayer_account_retirements
    where user_id = '00000000-0000-4000-8000-00000000031a'
      and finalized_at is not null
  ) then
    raise exception 'ASSERTION FAILED: soft-deleted retirement was not finalized';
  end if;
end;
$$;

rollback;
