begin;

-- Multiplayer account retirement is two phase:
--   1. the authenticated Edge flow physically purges legacy Storage objects,
--      then calls multiplayer_prepare_account_deletion with the user's JWT;
--   2. Edge calls GoTrue Admin delete with should_soft_delete=true and then
--      calls the service-only finalize check below.
--
-- Supabase soft deletion retains the minimum auth.users row required by the
-- immutable author foreign keys, while obfuscating credentials/identifiers and
-- deleting sessions. The retirement boundary below blocks an already-issued
-- JWT immediately; it does not rely on JWT expiration.

create table if not exists public.multiplayer_account_retirements (
  user_id       uuid primary key references auth.users(id) on delete restrict,
  mutation_id   uuid not null,
  prepared_at   timestamptz not null default now(),
  finalized_at  timestamptz,
  result         jsonb not null default '{}'::jsonb
);

alter table public.multiplayer_account_retirements enable row level security;
revoke all on public.multiplayer_account_retirements from public, anon, authenticated;

do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_attribute
    where attrelid = 'public.multiplayer_account_retirements'::regclass
      and attname = 'user_id' and atttypid = 'uuid'::regtype
      and attnotnull and not attisdropped
  ) or not exists (
    select 1 from pg_catalog.pg_attribute
    where attrelid = 'public.multiplayer_account_retirements'::regclass
      and attname = 'mutation_id' and atttypid = 'uuid'::regtype
      and attnotnull and not attisdropped
  ) or not exists (
    select 1 from pg_catalog.pg_attribute
    where attrelid = 'public.multiplayer_account_retirements'::regclass
      and attname = 'result' and atttypid = 'jsonb'::regtype
      and attnotnull and not attisdropped
  ) or not exists (
    select 1 from pg_catalog.pg_constraint
    where conrelid = 'public.multiplayer_account_retirements'::regclass
      and contype = 'p' and conkey = array[
        (select attnum::smallint from pg_catalog.pg_attribute
         where attrelid = 'public.multiplayer_account_retirements'::regclass
           and attname = 'user_id' and not attisdropped)
      ]::smallint[]
  ) then
    raise exception 'Incompatible multiplayer_account_retirements relation'
      using errcode = '55000';
  end if;
end;
$$;

create or replace function public.multiplayer_account_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and exists (
      select 1 from auth.users u
      where u.id = auth.uid() and u.deleted_at is null
    )
    and not exists (
      select 1 from public.multiplayer_account_retirements r
      where r.user_id = auth.uid()
    );
$$;

revoke all on function public.multiplayer_account_active() from public, anon;
grant execute on function public.multiplayer_account_active() to authenticated, service_role;

-- Deny direct legacy reads/writes immediately after preparation, including in
-- the interval before a stateless access JWT expires. Existing permissive
-- policies remain unchanged for every non-retired account.
do $$
declare
  v_relation text;
begin
  foreach v_relation in array array[
    'entries', 'collections', 'collection_entries', 'collection_members',
    'profiles', 'entry_reminders', 'multiplayer_share_contexts',
    'multiplayer_share_members', 'multiplayer_entry_grants',
    'multiplayer_activity_events', 'multiplayer_notifications',
    'multiplayer_attachments', 'multiplayer_realtime_signals'
  ]
  loop
    if to_regclass('public.' || v_relation) is null then
      raise exception 'Account retirement prerequisite missing: public.%', v_relation
        using errcode = '55000';
    end if;
    if not exists (
      select 1 from pg_catalog.pg_policies
      where schemaname = 'public' and tablename = v_relation
        and policyname = 'multiplayer_active_account_boundary'
    ) then
      execute format(
        'create policy multiplayer_active_account_boundary on public.%I '
        'as restrictive for all to authenticated '
        'using (public.multiplayer_account_active()) '
        'with check (public.multiplayer_account_active())',
        v_relation
      );
    end if;
    if not exists (
      select 1 from pg_catalog.pg_policies
      where schemaname = 'public' and tablename = v_relation
        and policyname = 'multiplayer_active_account_boundary'
        and permissive = 'RESTRICTIVE'
        and 'authenticated' = any(roles)
        and coalesce(qual, '') like '%multiplayer_account_active%'
        and coalesce(with_check, '') like '%multiplayer_account_active%'
    ) then
      raise exception 'Incompatible active-account policy on public.%', v_relation
        using errcode = '55000';
    end if;
  end loop;
end;
$$;

do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'multiplayer_active_account_storage_boundary'
  ) then
    create policy multiplayer_active_account_storage_boundary
    on storage.objects
    as restrictive for all to authenticated
    using (public.multiplayer_account_active())
    with check (public.multiplayer_account_active());
  end if;
  if not exists (
    select 1 from pg_catalog.pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'multiplayer_active_account_storage_boundary'
      and permissive = 'RESTRICTIVE'
      and 'authenticated' = any(roles)
      and coalesce(qual, '') like '%multiplayer_account_active%'
      and coalesce(with_check, '') like '%multiplayer_account_active%'
  ) then
    raise exception 'Incompatible active-account storage policy'
      using errcode = '55000';
  end if;
end;
$$;

-- Close the race between SQL preparation and the server-side Auth call. No
-- RPC or privileged path may reactivate a retired/soft-deleted member or grant.
create or replace function kebab_private.multiplayer_guard_retired_principal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_table_name = 'multiplayer_share_members' then
    if new.state = 'active' and (
      exists (select 1 from public.multiplayer_account_retirements r where r.user_id = new.user_id)
      or exists (select 1 from auth.users u where u.id = new.user_id and u.deleted_at is not null)
    ) then
      raise exception 'Retired account cannot receive active membership'
        using errcode = '42501';
    end if;
  elsif tg_table_name = 'multiplayer_entry_grants' then
    if new.revoked_at is null and (
      exists (
        select 1 from public.multiplayer_account_retirements r
        where r.user_id in (new.user_id, new.granted_by)
      )
      or exists (
        select 1 from auth.users u
        where u.id in (new.user_id, new.granted_by) and u.deleted_at is not null
      )
    ) then
      raise exception 'Retired account cannot receive active grants'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create or replace trigger multiplayer_guard_retired_member
before insert or update of user_id, state
on public.multiplayer_share_members
for each row execute function kebab_private.multiplayer_guard_retired_principal();

create or replace trigger multiplayer_guard_retired_grant
before insert or update of user_id, granted_by, revoked_at
on public.multiplayer_entry_grants
for each row execute function kebab_private.multiplayer_guard_retired_principal();

revoke all on function kebab_private.multiplayer_guard_retired_principal()
from public, anon, authenticated;

-- Internal authorization also denies retired and Auth-soft-deleted actors so
-- SECURITY DEFINER read projections cannot bypass the direct-table boundary.
create or replace function kebab_private.multiplayer_can_read_entry_as(
  p_entry_id uuid,
  p_actor uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_actor is not null
    and exists (select 1 from auth.users u where u.id = p_actor and u.deleted_at is null)
    and not exists (
      select 1 from public.multiplayer_account_retirements retired
      where retired.user_id = p_actor
    )
    and exists (
      select 1
      from public.entries e
      where e.id = p_entry_id
        and (
          (
            e.share_context_id is null
            and (
              e.user_id = p_actor
              or exists (
                select 1 from public.multiplayer_entry_grants g
                where g.entry_id = e.id and g.user_id = p_actor
                  and g.revoked_at is null
              )
            )
          )
          or (
            e.share_context_id is not null
            and exists (
              select 1
              from public.multiplayer_share_members m
              join public.multiplayer_share_contexts c on c.id = m.context_id
              where m.context_id = e.share_context_id and m.user_id = p_actor
                and m.state = 'active' and c.state = 'active'
            )
          )
        )
    );
$$;

create or replace function kebab_private.multiplayer_is_active_member_as(
  p_context_id uuid,
  p_actor uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_actor is not null
    and exists (select 1 from auth.users u where u.id = p_actor and u.deleted_at is null)
    and not exists (
      select 1 from public.multiplayer_account_retirements retired
      where retired.user_id = p_actor
    )
    and exists (
      select 1
      from public.multiplayer_share_members m
      join public.multiplayer_share_contexts c on c.id = m.context_id
      where m.context_id = p_context_id and m.user_id = p_actor
        and m.state = 'active' and c.state = 'active'
    );
$$;

-- All mutation RPCs route through this receipt lookup before writing. Refuse a
-- retired actor even when an old successful receipt exists.
create or replace function kebab_private.multiplayer_replay(
  p_actor uuid,
  p_mutation_id uuid,
  p_operation text,
  p_request_fingerprint bytea
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_operation text;
  v_request_fingerprint bytea;
  v_result jsonb;
begin
  if p_actor is null
     or not exists (select 1 from auth.users u where u.id = p_actor and u.deleted_at is null)
     or exists (
       select 1 from public.multiplayer_account_retirements retired
       where retired.user_id = p_actor
     ) then
    raise exception 'Account unavailable' using errcode = '42501';
  end if;

  select operation, request_fingerprint, result
  into v_operation, v_request_fingerprint, v_result
  from public.multiplayer_mutations
  where actor_id = p_actor and mutation_id = p_mutation_id;

  if found and (
    v_operation <> p_operation
    or v_request_fingerprint is distinct from p_request_fingerprint
  ) then
    raise exception 'Mutation id already used for a different request'
      using errcode = '23505';
  end if;
  return v_result;
end;
$$;

revoke all on function kebab_private.multiplayer_can_read_entry_as(uuid, uuid),
  kebab_private.multiplayer_is_active_member_as(uuid, uuid),
  kebab_private.multiplayer_replay(uuid, uuid, text, bytea)
from public, anon, authenticated;

-- Service-only, bounded legacy inventory. Edge repeatedly deletes the returned
-- exact paths through the Storage API until the result is empty. The new
-- multiplayer bucket is deliberately excluded; its objects use the 31 cleanup
-- queue and are logically revoked by tombstoning.
create or replace function public.multiplayer_account_storage_objects(p_user_id uuid)
returns table(bucket_id text, object_path text)
language sql
stable
security definer
set search_path = ''
as $$
  select object_row.bucket_id, object_row.name
  from storage.objects object_row
  where p_user_id is not null and (
    (
      object_row.bucket_id in ('entry-images', 'entry-files')
      and split_part(object_row.name, '/', 1) = lower(p_user_id::text)
      and length(object_row.name) > 37
    )
    or (
      object_row.bucket_id = 'link-preview-images'
      and object_row.owner_id = p_user_id::text
    )
  )
  order by object_row.bucket_id, object_row.name
  limit 1000;
$$;

create or replace function public.multiplayer_prepare_account_deletion(p_mutation_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_email text;
  v_existing public.multiplayer_account_retirements%rowtype;
  v_shared_tombstones integer := 0;
  v_private_entries integer := 0;
  v_memberships integer := 0;
  v_grants integer := 0;
  v_cleanup_items integer := 0;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then
    raise exception 'Mutation id is required' using errcode = '22004';
  end if;

  -- Serialize with another prepare and with GoTrue soft deletion.
  select lower(u.email) into v_email
  from auth.users u where u.id = v_actor
  for update;
  if not found then raise exception 'Account unavailable' using errcode = '42501'; end if;

  select r.* into v_existing
  from public.multiplayer_account_retirements r
  where r.user_id = v_actor
  for update;
  if found then return v_existing.result; end if;
  if exists (select 1 from auth.users u where u.id = v_actor and u.deleted_at is not null) then
    raise exception 'Account unavailable' using errcode = '42501';
  end if;

  -- Prevent an already-running entry/member/grant write from crossing the
  -- prepare commit. These brief table locks cover absent-row races that cannot
  -- be serialized with a per-user row lock; post-commit trigger/RLS guards
  -- reject every later write by or to the retired principal.
  lock table public.entries,
    public.multiplayer_share_members,
    public.multiplayer_entry_grants
  in share row exclusive mode;

  -- Lock all authored rows before introducing the retirement boundary.
  perform 1 from public.entries e where e.user_id = v_actor for update;
  insert into public.multiplayer_account_retirements(user_id, mutation_id)
  values (v_actor, p_mutation_id);

  if exists (
    select 1 from public.multiplayer_account_storage_objects(v_actor) limit 1
  ) then
    raise exception 'Legacy storage must be purged before account retirement'
      using errcode = '55000';
  end if;

  -- Immediate logical media revocation and cleanup enqueue are performed by
  -- the 20261231090000 tombstone trigger for each shared authored row.
  update public.entries e
  set content = '', attachments = null,
      deleted_at = now(), deleted_by = v_actor,
      revision = e.revision + 1, updated_at = now()
  where e.user_id = v_actor and e.share_context_id is not null
    and e.deleted_at is null;
  get diagnostics v_shared_tombstones = row_count;

  update public.multiplayer_entry_grants g
  set revoked_at = coalesce(g.revoked_at, now())
  where g.revoked_at is null
    and (g.user_id = v_actor or g.granted_by = v_actor);
  get diagnostics v_grants = row_count;

  update public.multiplayer_access_requests request
  set state = 'revoked', resolved_at = now()
  where request.state = 'pending'
    and (request.requester_id = v_actor or request.owner_id = v_actor);

  update public.multiplayer_invites invite
  set revoked_at = coalesce(invite.revoked_at, now())
  where invite.revoked_at is null
    and (invite.created_by = v_actor or invite.recipient_user_id = v_actor);

  update public.multiplayer_onboarding_links link
  set revoked_at = coalesce(link.revoked_at, now()),
      recipient_email = case
        when v_email is not null and lower(link.recipient_email) = v_email then
          'retired+' || encode(extensions.digest(
            convert_to(v_actor::text, 'UTF8'), 'sha256'
          ), 'hex') || '@invalid'
        else link.recipient_email
      end
  where (
    link.revoked_at is null and link.context_id in (
      select context.id from public.multiplayer_share_contexts context
      where context.created_by = v_actor
    )
  ) or (v_email is not null and lower(link.recipient_email) = v_email);

  update public.multiplayer_share_members member
  set state = 'revoked', revoked_at = coalesce(member.revoked_at, now()),
      hidden_at = coalesce(member.hidden_at, now())
  where member.user_id = v_actor and member.state <> 'revoked';
  get diagnostics v_memberships = row_count;

  update public.multiplayer_share_contexts context
  set state = 'closed', updated_at = now()
  where context.created_by = v_actor and context.state = 'active'
    and not exists (
      select 1 from public.multiplayer_share_members member
      where member.context_id = context.id and member.state = 'active'
    );

  delete from public.multiplayer_notifications notification
  where notification.user_id = v_actor;
  delete from public.multiplayer_realtime_signals signal
  where signal.user_id = v_actor;
  delete from public.multiplayer_entry_references reference
  where reference.created_by = v_actor;

  -- Shared rows remain as minimal immutable tombstones. Legacy private data is
  -- removed through its established cascades without touching collaborator
  -- rows. The shared hard-delete guard fails closed if an invalid mixed subtree
  -- would otherwise cascade across the boundary.
  delete from public.entries e
  where e.user_id = v_actor and e.share_context_id is null;
  get diagnostics v_private_entries = row_count;
  delete from public.entry_reminders reminder where reminder.user_id = v_actor;
  delete from public.collections collection where collection.created_by = v_actor;
  delete from public.collection_members member where member.user_id = v_actor;
  delete from public.profiles profile where profile.id = v_actor;
  delete from public.multiplayer_mutations mutation where mutation.actor_id = v_actor;

  select count(*) into v_cleanup_items
  from public.multiplayer_media_cleanup_queue queue
  join public.multiplayer_media_transfers transfer
    on transfer.object_path = queue.object_path
  where transfer.owner_id = v_actor and queue.completed_at is null;

  v_result := jsonb_build_object(
    'prepared', true,
    'shared_tombstones', v_shared_tombstones,
    'private_entries_removed', v_private_entries,
    'memberships_revoked', v_memberships,
    'grants_revoked', v_grants,
    'media_cleanup_pending', v_cleanup_items,
    'requires_auth_soft_delete', true
  );
  update public.multiplayer_account_retirements
  set result = v_result where user_id = v_actor;
  return v_result;
end;
$$;

-- Edge calls this only after GoTrue Admin soft deletion succeeds. It verifies
-- the retained identity and the complete logical-retirement boundary.
create or replace function public.multiplayer_finalize_account_retirement(p_user_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_retirement public.multiplayer_account_retirements%rowtype;
begin
  if p_user_id is null then raise exception 'Invalid account' using errcode = '22023'; end if;
  select retirement.* into v_retirement
  from public.multiplayer_account_retirements retirement
  where retirement.user_id = p_user_id
  for update;
  if not found then raise exception 'Retirement unavailable' using errcode = 'P0002'; end if;

  if not exists (
    select 1 from auth.users u where u.id = p_user_id and u.deleted_at is not null
  ) or exists (
    select 1 from public.entries e
    where e.user_id = p_user_id and (
      e.share_context_id is null or e.deleted_at is null
      or coalesce(e.content, '') <> '' or e.attachments is not null
    )
  ) or exists (
    select 1 from public.multiplayer_share_members member
    where member.user_id = p_user_id and member.state = 'active'
  ) or exists (
    select 1 from public.multiplayer_entry_grants grant_row
    where grant_row.revoked_at is null
      and (grant_row.user_id = p_user_id or grant_row.granted_by = p_user_id)
  ) or exists (
    select 1 from public.multiplayer_access_requests request
    where request.state = 'pending'
      and (request.requester_id = p_user_id or request.owner_id = p_user_id)
  ) or exists (
    select 1 from public.profiles profile where profile.id = p_user_id
  ) or exists (
    select 1 from public.multiplayer_account_storage_objects(p_user_id) limit 1
  ) then
    raise exception 'Account retirement is incomplete' using errcode = '55000';
  end if;

  update public.multiplayer_account_retirements
  set finalized_at = coalesce(finalized_at, now())
  where user_id = p_user_id
  returning * into v_retirement;
  return v_retirement.result || jsonb_build_object(
    'finalized', true, 'finalized_at', v_retirement.finalized_at
  );
end;
$$;

revoke all on function public.multiplayer_prepare_account_deletion(uuid),
  public.multiplayer_finalize_account_retirement(uuid),
  public.multiplayer_account_storage_objects(uuid)
from public, anon, authenticated;
grant execute on function public.multiplayer_prepare_account_deletion(uuid)
  to authenticated;
grant execute on function public.multiplayer_finalize_account_retirement(uuid)
  to service_role;
grant execute on function public.multiplayer_account_storage_objects(uuid)
  to service_role;

commit;
