-- =============================================================================
-- Kebab multiplayer hosted-compatibility regression fixture
-- =============================================================================
-- NEVER run this against production. It is intended only for a disposable
-- loopback/UNIX-socket database restored from the sanitized hosted schema and
-- migrated through 20261230090000_multiplayer_v1_hosted_compat.sql.
--
-- Safety is fail-closed:
--   * both opt-in SET LOCAL lines are commented out by default;
--   * every deterministic fixture row is enclosed in this transaction; and
--   * the final statement is ROLLBACK, never COMMIT.
-- =============================================================================

begin;

-- set local kebab.allow_multiplayer_hosted_compat_fixture = 'on';
-- set local kebab.multiplayer_fixture_target = 'disposable';

do $$
begin
  if current_setting('kebab.allow_multiplayer_hosted_compat_fixture', true)
       is distinct from 'on'
     or current_setting('kebab.multiplayer_fixture_target', true)
       is distinct from 'disposable' then
    raise exception 'Refusing to run: enable both disposable-fixture safety switches';
  end if;
end;
$$;

-- Catalog reconciliation: the live hosted signature is load-bearing for
-- 20261229, while the deadline objects are owned by 20261230.
do $$
begin
  if to_regprocedure(
       'public.get_feed_page(uuid,boolean,integer,timestamp with time zone,uuid)'
     ) is null then
    raise exception 'ASSERTION FAILED: hosted legacy feed signature is absent';
  end if;
  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'multiplayer_onboarding_links'
      and column_name = 'created_at'
      and data_type = 'timestamp with time zone'
      and is_nullable = 'NO'
  ) then
    raise exception 'ASSERTION FAILED: onboarding creation deadline anchor is absent';
  end if;
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.multiplayer_onboarding_links'::regclass
      and conname = 'multiplayer_onboarding_links_expiry_after_creation'
      and convalidated
  ) then
    raise exception 'ASSERTION FAILED: onboarding expiry constraint is absent';
  end if;
  if to_regclass('public.multiplayer_invites_live_expiry_idx') is null
     or to_regclass('public.multiplayer_onboarding_links_live_expiry_idx') is null
     or to_regclass('public.multiplayer_access_requests_pending_expiry_idx') is null then
    raise exception 'ASSERTION FAILED: a deadline reconciliation index is absent';
  end if;
end;
$$;

-- D = creator/target owner, E = existing-account recipient/requester,
-- F = onboarding recipient. These identities do not overlap the v1 A/B/C
-- authorization matrix.
insert into auth.users(
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  ('00000000-0000-0000-0000-000000000000',
   '30000000-0000-4000-8000-00000000000d',
   'authenticated', 'authenticated', 'compat-d@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '30000000-0000-4000-8000-00000000000e',
   'authenticated', 'authenticated', 'compat-e@example.invalid', '', now(),
   '{"provider":"email","providers":["email"]}', '{}', now(), now())
on conflict (id) do nothing;

insert into public.entries(
  id, user_id, parent_id, root_id, depth, content, created_at,
  is_content_hidden, revision, updated_at
)
values
  ('31000000-0000-4000-8000-000000000001',
   '30000000-0000-4000-8000-00000000000d', null,
   '31000000-0000-4000-8000-000000000001', 0,
   'compat shared root', '2026-12-30 09:00:00+00', false, 0,
   '2026-12-30 09:00:00+00'),
  ('31000000-0000-4000-8000-000000000002',
   '30000000-0000-4000-8000-00000000000d', null,
   '31000000-0000-4000-8000-000000000002', 0,
   'compat private reference target', '2026-12-30 09:01:00+00', false, 0,
   '2026-12-30 09:01:00+00');

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000d',
  true
);

-- Legacy direct private CRUD remains valid after all compatibility DDL.
insert into public.entries(
  id, user_id, parent_id, root_id, depth, content, created_at,
  is_content_hidden, revision, updated_at
)
values (
  '31000000-0000-4000-8000-000000000003',
  '30000000-0000-4000-8000-00000000000d', null,
  '31000000-0000-4000-8000-000000000003', 0,
  'legacy private write', '2026-12-30 08:59:00+00', false, 0,
  '2026-12-30 08:59:00+00'
);
update public.entries
set content = 'legacy private write updated'
where id = '31000000-0000-4000-8000-000000000003';
delete from public.entries
where id = '31000000-0000-4000-8000-000000000003';

do $$
begin
  if exists (
    select 1 from public.entries
    where id = '31000000-0000-4000-8000-000000000003'
  ) then
    raise exception 'ASSERTION FAILED: legacy private CRUD regressed';
  end if;
end;
$$;

select set_config(
  'kebab.compat.context_id',
  (public.multiplayer_share_with_email(
    '31000000-0000-4000-8000-000000000001',
    'compat-e@example.invalid',
    repeat('d', 43),
    '33000000-0000-4000-8000-000000000001'
  )->>'context_id'),
  true
);

select public.multiplayer_create_reference(
  '32000000-0000-4000-8000-000000000001',
  '31000000-0000-4000-8000-000000000001',
  '31000000-0000-4000-8000-000000000002',
  '33000000-0000-4000-8000-000000000002'
);

-- E creates a pending access request.
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000e',
  true
);
select set_config(
  'kebab.compat.expired_request_id',
  public.multiplayer_request_access(
    '32000000-0000-4000-8000-000000000001',
    '33000000-0000-4000-8000-000000000003'
  )::text,
  true
);

-- Move only the new multiplayer request outside its deadline, preserving the
-- expiry-after-creation constraint. A new mutation must materialize it as
-- expired and create a replacement.
reset role;
update public.multiplayer_access_requests
set created_at = now() - interval '31 days',
    expires_at = now() - interval '1 day'
where id = current_setting('kebab.compat.expired_request_id')::uuid;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000e',
  true
);
select set_config(
  'kebab.compat.live_request_id',
  public.multiplayer_request_access(
    '32000000-0000-4000-8000-000000000001',
    '33000000-0000-4000-8000-000000000004'
  )::text,
  true
);

-- A third mutation while the replacement is still live reuses it and emits no
-- third access-requested activity event.
do $$
declare
  v_reused uuid;
begin
  v_reused := public.multiplayer_request_access(
    '32000000-0000-4000-8000-000000000001',
    '33000000-0000-4000-8000-000000000005'
  );
  if v_reused <> current_setting('kebab.compat.live_request_id')::uuid then
    raise exception 'ASSERTION FAILED: live request was not resource-idempotent';
  end if;
end;
$$;

reset role;
do $$
begin
  if (select count(*) from public.multiplayer_access_requests
      where reference_id = '32000000-0000-4000-8000-000000000001'
        and requester_id = '30000000-0000-4000-8000-00000000000e'
        and state = 'expired') <> 1 then
    raise exception 'ASSERTION FAILED: old request was not materialized as expired';
  end if;
  if (select count(*) from public.multiplayer_access_requests
      where reference_id = '32000000-0000-4000-8000-000000000001'
        and requester_id = '30000000-0000-4000-8000-00000000000e'
        and state = 'pending') <> 1 then
    raise exception 'ASSERTION FAILED: replacement pending request is not unique';
  end if;
  if (select count(*) from public.multiplayer_activity_events
      where actor_id = '30000000-0000-4000-8000-00000000000e'
        and kind = 'access_requested') <> 2 then
    raise exception 'ASSERTION FAILED: request reuse duplicated or lost activity';
  end if;
end;
$$;

-- Receipt replay is never an authorization bypass. Once E leaves the context,
-- retrying the exact live-request mutation must fail before replay.
update public.multiplayer_share_members
set state = 'left', left_at = now()
where context_id = current_setting('kebab.compat.context_id')::uuid
  and user_id = '30000000-0000-4000-8000-00000000000e';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000e',
  true
);
do $$
begin
  begin
    perform public.multiplayer_request_access(
      '32000000-0000-4000-8000-000000000001',
      '33000000-0000-4000-8000-000000000004'
    );
    raise exception 'ASSERTION FAILED: inaccessible request replay bypassed authorization';
  exception when no_data_found then
    null;
  end;
end;
$$;

-- Create an onboarding link for absent F, then create F and claim it once.
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000d',
  true
);
select public.multiplayer_share_with_email(
  '31000000-0000-4000-8000-000000000001',
  'compat-f@example.invalid',
  repeat('e', 43),
  '33000000-0000-4000-8000-000000000006'
);

reset role;
insert into auth.users(
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values (
  '00000000-0000-0000-0000-000000000000',
  '30000000-0000-4000-8000-00000000000f',
  'authenticated', 'authenticated', 'compat-f@example.invalid', '', now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
)
on conflict (id) do nothing;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000f',
  true
);
select public.multiplayer_claim_onboarding(
  repeat('e', 43),
  '33000000-0000-4000-8000-000000000007'
);

-- Revocation wins over the same mutation receipt. The replay cannot reclaim or
-- rediscover the root after its membership and link have been revoked.
reset role;
update public.multiplayer_share_members
set state = 'revoked', revoked_at = now()
where context_id = current_setting('kebab.compat.context_id')::uuid
  and user_id = '30000000-0000-4000-8000-00000000000f';
update public.multiplayer_onboarding_links
set revoked_at = now()
where recipient_email = 'compat-f@example.invalid';

set local role authenticated;
select set_config(
  'request.jwt.claim.sub',
  '30000000-0000-4000-8000-00000000000f',
  true
);
do $$
begin
  begin
    perform public.multiplayer_claim_onboarding(
      repeat('e', 43),
      '33000000-0000-4000-8000-000000000007'
    );
    raise exception 'ASSERTION FAILED: revoked onboarding receipt bypassed authorization';
  exception when insufficient_privilege then
    null;
  end;
end;
$$;

rollback;
