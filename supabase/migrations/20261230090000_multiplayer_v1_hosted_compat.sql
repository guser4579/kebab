begin;

-- =============================================================================
-- Kebab multiplayer v1: hosted-baseline compatibility and deadline repair
-- =============================================================================
-- Reconciled against the read-only 2026-12-28 production catalog (PostgreSQL
-- 17.6). This migration is ordered after the unpublished 20261228/20261229
-- multiplayer migrations. It does not replace any legacy Kebab object or row.
--
-- Safety properties:
--   * all work is transactional and lock acquisition fails quickly;
--   * the only backfill targets the newly introduced onboarding-link table;
--   * access is re-authorized before an old mutation receipt may be replayed;
--   * expired access requests are materialized before a replacement is made;
--   * a second mutation while the same request is live reuses that request and
--     does not emit duplicate activity or notifications; and
--   * fail-closed pre/postconditions reject an incompatible baseline.
--
-- No remote migration is applied by this file merely existing in the repo.
-- =============================================================================

set local lock_timeout = '5s';
set local statement_timeout = '2min';

do $$
begin
  if to_regclass('public.entries') is null
     or to_regclass('public.multiplayer_onboarding_links') is null
     or to_regclass('public.multiplayer_access_requests') is null
     or to_regprocedure(
       'public.get_feed_page(uuid,boolean,integer,timestamp with time zone,uuid)'
     ) is null then
    raise exception
      'Kebab hosted compatibility precondition failed: reconcile the legacy baseline and apply 20261228/20261229 first'
      using errcode = '55000';
  end if;

  if not exists (
    select 1
    from pg_attribute
    where attrelid = 'public.entries'::regclass
      and attname = 'share_context_id'
      and atttypid = 'uuid'::regtype
      and not attisdropped
  ) or not exists (
    select 1
    from pg_attribute
    where attrelid = 'public.entries'::regclass
      and attname = 'revision'
      and atttypid = 'bigint'::regtype
      and attnotnull
      and not attisdropped
  ) then
    raise exception
      'Kebab hosted compatibility precondition failed: multiplayer entry columns have an incompatible shape'
      using errcode = '55000';
  end if;
end;
$$;

-- 20261229 introduced this table. Add the missing creation anchor without
-- rewriting any legacy row. Seven days is the recorded v1 onboarding deadline.
alter table public.multiplayer_onboarding_links
  add column if not exists created_at timestamptz;

do $$
begin
  if not exists (
    select 1
    from pg_attribute
    where attrelid = 'public.multiplayer_onboarding_links'::regclass
      and attname = 'created_at'
      and atttypid = 'timestamptz'::regtype
      and not attisdropped
  ) then
    raise exception 'multiplayer_onboarding_links.created_at must be timestamptz'
      using errcode = '55000';
  end if;
end;
$$;

alter table public.multiplayer_onboarding_links
  alter column created_at set default now();

update public.multiplayer_onboarding_links
set created_at = expires_at - interval '7 days'
where created_at is null;

alter table public.multiplayer_onboarding_links
  alter column created_at set not null;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.multiplayer_onboarding_links'::regclass
      and conname = 'multiplayer_onboarding_links_expiry_after_creation'
  ) then
    alter table public.multiplayer_onboarding_links
      add constraint multiplayer_onboarding_links_expiry_after_creation
      check (expires_at > created_at) not valid;
  end if;
end;
$$;

alter table public.multiplayer_onboarding_links
  validate constraint multiplayer_onboarding_links_expiry_after_creation;

-- These partial indexes support bounded expiry reconciliation without using a
-- volatile clock expression in an index predicate.
create index if not exists multiplayer_invites_live_expiry_idx
  on public.multiplayer_invites(expires_at, id)
  where revoked_at is null and accepted_at is null;

create index if not exists multiplayer_onboarding_links_live_expiry_idx
  on public.multiplayer_onboarding_links(expires_at, id)
  where revoked_at is null and claimed_by is null;

create index if not exists multiplayer_access_requests_pending_expiry_idx
  on public.multiplayer_access_requests(expires_at, id)
  where state = 'pending';

-- A pending row previously stayed in state=pending after its 30-day deadline,
-- so the partial unique index blocked any replacement request. Lock the typed
-- reference to serialize contenders, materialize expiry, and reuse an existing
-- live request without duplicating access-requested activity. Authorization is
-- checked before receipt replay: leaving a context, deletion, or a later grant
-- must not let an old receipt bypass current access state.
create or replace function public.multiplayer_request_access(
  p_reference_id uuid,
  p_mutation_id uuid
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
  v_fingerprint bytea;
  v_ref public.multiplayer_entry_references%rowtype;
  v_owner uuid;
  v_context uuid;
  v_request uuid;
  v_event uuid;
begin
  if v_actor is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  if p_mutation_id is null then
    raise exception 'Mutation id is required' using errcode = '22004';
  end if;

  v_fingerprint := kebab_private.multiplayer_request_fingerprint(
    jsonb_build_object('reference_id', p_reference_id)
  );

  select * into v_ref
  from public.multiplayer_entry_references
  where id = p_reference_id
  for update;
  if not found
     or not kebab_private.multiplayer_can_read_entry_as(v_ref.source_entry_id, v_actor) then
    raise exception 'Reference not found' using errcode = 'P0002';
  end if;
  if kebab_private.multiplayer_can_read_entry_as(v_ref.target_entry_id, v_actor) then
    raise exception 'Target is already accessible' using errcode = '22023';
  end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'request_access', v_fingerprint
  );
  if v_replay is not null then
    return (v_replay->>'request_id')::uuid;
  end if;

  update public.multiplayer_access_requests
  set state = 'expired',
      resolved_at = coalesce(resolved_at, expires_at)
  where reference_id = p_reference_id
    and requester_id = v_actor
    and state = 'pending'
    and expires_at <= now();

  select id into v_request
  from public.multiplayer_access_requests
  where reference_id = p_reference_id
    and requester_id = v_actor
    and state = 'pending'
    and expires_at > now()
  order by created_at desc, id desc
  limit 1
  for update;

  if found then
    perform kebab_private.multiplayer_record(
      v_actor, p_mutation_id, 'request_access', v_fingerprint,
      jsonb_build_object('request_id', v_request)
    );
    return v_request;
  end if;

  select user_id into strict v_owner
  from public.entries
  where id = v_ref.target_entry_id;

  select share_context_id into strict v_context
  from public.entries
  where id = v_ref.source_entry_id;
  if v_context is null then
    raise exception 'Source is not shared' using errcode = '22023';
  end if;

  v_request := gen_random_uuid();
  insert into public.multiplayer_access_requests(
    id, reference_id, requester_id, owner_id, mutation_id
  ) values (
    v_request, p_reference_id, v_actor, v_owner, p_mutation_id
  );

  v_event := kebab_private.multiplayer_event(
    v_context, v_actor, 'access_requested', null, v_request, p_mutation_id
  );
  insert into public.multiplayer_notifications(event_id, user_id)
  values (v_event, v_owner)
  on conflict (event_id, user_id) do nothing;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'request_access', v_fingerprint,
    jsonb_build_object('request_id', v_request)
  );
  return v_request;
end;
$$;

-- CREATE OR REPLACE preserves ACLs. Re-state the boundary so recovery from a
-- partial draft also remains explicit and fail-closed.
revoke all on function public.multiplayer_request_access(uuid, uuid)
  from public, anon;
grant execute on function public.multiplayer_request_access(uuid, uuid)
  to authenticated, service_role;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.multiplayer_onboarding_links'::regclass
      and conname = 'multiplayer_onboarding_links_expiry_after_creation'
      and convalidated
  ) or to_regclass('public.multiplayer_access_requests_pending_expiry_idx') is null
     or to_regclass('public.multiplayer_onboarding_links_live_expiry_idx') is null
     or to_regclass('public.multiplayer_invites_live_expiry_idx') is null then
    raise exception 'Kebab hosted compatibility postcondition failed'
      using errcode = '55000';
  end if;
end;
$$;

commit;
