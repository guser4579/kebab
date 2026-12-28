begin;

-- =============================================================================
-- Kebab multiplayer_v1: additive first-slice contract (UNAPPLIED)
-- =============================================================================
-- IMPORTANT: the checked-in migrations do not reconstruct the live Kebab
-- schema. Before this migration is applied anywhere, run the repository's
-- read-only _audit_introspect.sql against an APPROVED, disposable staging
-- project and reconcile every referenced column, trigger, policy, function,
-- grant, and storage bucket. Never use the production project as the first
-- migration target.
--
-- Demo defaults recorded for this vertical slice:
--   * only the share-context creator may invite or revoke;
--   * one explicitly identified recipient per invite;
--   * invites expire after 7 days;
--   * access requests expire after 30 days;
--   * hide retains access but removes the context from the user's All feed;
--   * leave and revoke remove access;
--   * authored shared content survives leave as authored rows/tombstones;
--   * notifications are generic event projections and never contain snippets.
--
-- Existing entries remain private because share_context_id defaults to NULL.
-- Existing private-entry insert/update/delete behavior is preserved. Shared
-- writes are forced through the SECURITY DEFINER RPCs below so authorship,
-- revisions, idempotency, activity, and notification behavior cannot be
-- bypassed by a client-side filter.
-- =============================================================================

create schema if not exists kebab_private;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.multiplayer_share_contexts (
  id             uuid primary key default gen_random_uuid(),
  root_entry_id  uuid not null unique references public.entries(id) on delete restrict,
  created_by     uuid not null references auth.users(id) on delete restrict,
  state          text not null default 'active'
                   check (state in ('active', 'closed')),
  revision       bigint not null default 0 check (revision >= 0),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create table if not exists public.multiplayer_share_members (
  context_id     uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  user_id        uuid not null references auth.users(id) on delete cascade,
  role           text not null default 'member' check (role in ('creator', 'member')),
  state          text not null default 'active' check (state in ('active', 'left', 'revoked')),
  invited_by     uuid references auth.users(id) on delete set null,
  joined_at      timestamptz not null default now(),
  hidden_at      timestamptz,
  left_at        timestamptz,
  revoked_at     timestamptz,
  last_seen_event_id uuid,
  primary key (context_id, user_id)
);

create index if not exists multiplayer_share_members_user_active_idx
  on public.multiplayer_share_members(user_id, context_id)
  where state = 'active';

create table if not exists public.multiplayer_entry_grants (
  entry_id       uuid not null references public.entries(id) on delete cascade,
  user_id        uuid not null references auth.users(id) on delete cascade,
  granted_by     uuid not null references auth.users(id) on delete restrict,
  created_at     timestamptz not null default now(),
  revoked_at     timestamptz,
  primary key (entry_id, user_id)
);

alter table public.entries
  add column if not exists share_context_id uuid,
  add column if not exists revision bigint not null default 0,
  add column if not exists updated_at timestamptz not null default now(),
  add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by uuid,
  add column if not exists mutation_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.entries'::regclass
      and conname = 'entries_share_context_id_fkey'
  ) then
    alter table public.entries
      add constraint entries_share_context_id_fkey
      foreign key (share_context_id)
      references public.multiplayer_share_contexts(id)
      on delete restrict;
    -- This RESTRICT is deliberate: the repository's existing delete_account()
    -- hard-deletes authored entries and must not cascade a shared root over
    -- other authors' replies. Account-deletion behavior for retained authored
    -- tombstones requires an explicit identity-retention decision before live
    -- deployment; until then, shared-account deletion fails safely.
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.entries'::regclass
      and conname = 'entries_revision_nonnegative'
  ) then
    alter table public.entries
      add constraint entries_revision_nonnegative check (revision >= 0);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.entries'::regclass
      and conname = 'entries_deleted_by_fkey'
  ) then
    alter table public.entries
      add constraint entries_deleted_by_fkey
      foreign key (deleted_by) references auth.users(id) on delete set null;
  end if;
end;
$$;

create index if not exists entries_share_context_idx
  on public.entries(share_context_id, created_at, id)
  where share_context_id is not null;

create unique index if not exists entries_author_mutation_uidx
  on public.entries(user_id, mutation_id)
  where mutation_id is not null;

create table if not exists public.multiplayer_invites (
  id                    uuid primary key default gen_random_uuid(),
  context_id            uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  created_by            uuid not null references auth.users(id) on delete cascade,
  recipient_user_id     uuid not null references auth.users(id) on delete cascade,
  token_hash            bytea not null unique,
  expires_at            timestamptz not null default (now() + interval '7 days'),
  revoked_at            timestamptz,
  accepted_at           timestamptz,
  accepted_by           uuid references auth.users(id) on delete set null,
  acceptance_mutation_id uuid,
  created_at            timestamptz not null default now(),
  check (expires_at > created_at)
);

create index if not exists multiplayer_invites_context_idx
  on public.multiplayer_invites(context_id, created_at desc);

create table if not exists public.multiplayer_entry_references (
  id              uuid primary key,
  source_entry_id uuid not null references public.entries(id) on delete cascade,
  target_entry_id uuid not null references public.entries(id) on delete cascade,
  created_by      uuid not null references auth.users(id) on delete cascade,
  mutation_id     uuid not null,
  created_at      timestamptz not null default now(),
  unique (created_by, mutation_id)
);

create table if not exists public.multiplayer_access_requests (
  id              uuid primary key default gen_random_uuid(),
  reference_id    uuid not null references public.multiplayer_entry_references(id) on delete cascade,
  requester_id    uuid not null references auth.users(id) on delete cascade,
  owner_id        uuid not null references auth.users(id) on delete cascade,
  state           text not null default 'pending'
                    check (state in ('pending', 'approved', 'denied', 'revoked', 'expired')),
  mutation_id     uuid not null,
  expires_at      timestamptz not null default (now() + interval '30 days'),
  resolved_at     timestamptz,
  created_at      timestamptz not null default now(),
  unique (requester_id, mutation_id),
  check (expires_at > created_at)
);

create unique index if not exists multiplayer_access_request_pending_uidx
  on public.multiplayer_access_requests(reference_id, requester_id)
  where state = 'pending';

create table if not exists public.multiplayer_activity_events (
  id                uuid primary key default gen_random_uuid(),
  context_id        uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  actor_id          uuid not null references auth.users(id) on delete cascade,
  kind              text not null check (kind in (
                      'entry_shared', 'invite_accepted', 'reply_added', 'entry_edited',
                      'entry_deleted', 'member_left', 'member_revoked',
                      'access_requested', 'access_request_approved', 'access_request_denied'
                    )),
  entry_id          uuid references public.entries(id) on delete set null,
  access_request_id uuid references public.multiplayer_access_requests(id) on delete set null,
  mutation_id       uuid not null,
  created_at        timestamptz not null default now(),
  unique (actor_id, mutation_id)
);

create index if not exists multiplayer_activity_context_created_idx
  on public.multiplayer_activity_events(context_id, created_at desc, id desc);

create table if not exists public.multiplayer_notifications (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references public.multiplayer_activity_events(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  read_at     timestamptz,
  created_at  timestamptz not null default now(),
  unique (event_id, user_id)
);

-- Deliberately no body/title/snippet/URL columns. Clients derive a generic,
-- localized label from the event kind only after the event remains authorized.
create index if not exists multiplayer_notifications_user_created_idx
  on public.multiplayer_notifications(user_id, created_at desc, id desc);

create table if not exists public.multiplayer_mutations (
  actor_id     uuid not null references auth.users(id) on delete cascade,
  mutation_id  uuid not null,
  operation    text not null,
  request_fingerprint bytea not null,
  result       jsonb not null,
  created_at   timestamptz not null default now(),
  primary key (actor_id, mutation_id)
);

-- ADD IF NOT EXISTS makes the fingerprint binding explicit for a disposable
-- database that may have received an earlier draft. SET NOT NULL intentionally
-- fails closed if unsafe pre-fingerprint receipts already exist; they cannot be
-- upgraded without the original request payloads and must not be trusted.
alter table public.multiplayer_mutations
  add column if not exists request_fingerprint bytea;
alter table public.multiplayer_mutations
  alter column request_fingerprint set not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.multiplayer_mutations'::regclass
      and conname = 'multiplayer_mutations_fingerprint_length'
  ) then
    alter table public.multiplayer_mutations
      add constraint multiplayer_mutations_fingerprint_length
      check (octet_length(request_fingerprint) = 32);
  end if;
end;
$$;

create table if not exists public.multiplayer_attachments (
  id           uuid primary key,
  entry_id     uuid not null references public.entries(id) on delete cascade,
  owner_id     uuid not null references auth.users(id) on delete cascade,
  object_path  text not null unique,
  mime_type    text not null,
  byte_size    bigint not null check (byte_size >= 0 and byte_size <= 52428800),
  mutation_id  uuid not null,
  created_at   timestamptz not null default now(),
  deleted_at   timestamptz,
  unique (owner_id, mutation_id)
);

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('multiplayer-entry-files', 'multiplayer-entry-files', false, 52428800, null)
on conflict (id) do nothing;

do $$
begin
  if not exists (
    select 1 from storage.buckets
    where id = 'multiplayer-entry-files' and name = 'multiplayer-entry-files'
      and public is false and file_size_limit = 52428800 and allowed_mime_types is null
  ) then
    raise exception 'Unexpected existing multiplayer storage bucket configuration';
  end if;
end;
$$;

-- Internal actor-aware predicate. It is never granted to application roles;
-- public.multiplayer_can_read_entry is the only callable wrapper.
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
  select p_actor is not null and exists (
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
              where g.entry_id = e.id
                and g.user_id = p_actor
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
          where m.context_id = e.share_context_id
            and m.user_id = p_actor
            and m.state = 'active'
            and c.state = 'active'
          )
        )
      )
  );
$$;

revoke all on function kebab_private.multiplayer_can_read_entry_as(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.multiplayer_can_read_entry(p_entry_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select kebab_private.multiplayer_can_read_entry_as(p_entry_id, auth.uid());
$$;

revoke all on function public.multiplayer_can_read_entry(uuid) from public, anon;
grant execute on function public.multiplayer_can_read_entry(uuid) to authenticated, service_role;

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
  select p_actor is not null and exists (
    select 1
    from public.multiplayer_share_members m
    join public.multiplayer_share_contexts c on c.id = m.context_id
    where m.context_id = p_context_id
      and m.user_id = p_actor
      and m.state = 'active'
      and c.state = 'active'
  );
$$;

revoke all on function kebab_private.multiplayer_is_active_member_as(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.multiplayer_is_active_member(p_context_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select kebab_private.multiplayer_is_active_member_as(p_context_id, auth.uid());
$$;

revoke all on function public.multiplayer_is_active_member(uuid) from public, anon;
grant execute on function public.multiplayer_is_active_member(uuid) to authenticated, service_role;

create or replace function public.multiplayer_can_delete_attachment_object(p_object_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.multiplayer_attachments a
    where a.object_path = p_object_path and a.owner_id = auth.uid()
  );
$$;

revoke all on function public.multiplayer_can_delete_attachment_object(text) from public, anon;
grant execute on function public.multiplayer_can_delete_attachment_object(text)
  to authenticated, service_role;

-- RLS ------------------------------------------------------------------------

alter table public.multiplayer_share_contexts enable row level security;
alter table public.multiplayer_share_members enable row level security;
alter table public.multiplayer_entry_grants enable row level security;
alter table public.multiplayer_invites enable row level security;
alter table public.multiplayer_entry_references enable row level security;
alter table public.multiplayer_access_requests enable row level security;
alter table public.multiplayer_activity_events enable row level security;
alter table public.multiplayer_notifications enable row level security;
alter table public.multiplayer_mutations enable row level security;
alter table public.multiplayer_attachments enable row level security;

do $$
begin
  create policy multiplayer_entry_select on public.entries
    for select to authenticated
    using (public.multiplayer_can_read_entry(id));
exception when duplicate_object then null;
end;
$$;

-- Existing owner policies are permissive. These restrictive guards preserve
-- their private-row behavior while preventing direct shared mutations from
-- bypassing the revision/idempotency RPCs. Table owners used by the DEFINER
-- RPCs bypass RLS; do not FORCE RLS on entries without redesigning that path.
do $$
begin
  create policy multiplayer_entry_select_guard on public.entries
    as restrictive for select to authenticated
    using (share_context_id is null or public.multiplayer_can_read_entry(id));
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_direct_insert_private_only on public.entries
    as restrictive for insert to authenticated
    with check (share_context_id is null);
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_direct_update_private_only on public.entries
    as restrictive for update to authenticated
    using (share_context_id is null)
    with check (share_context_id is null);
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_direct_delete_private_only on public.entries
    as restrictive for delete to authenticated
    using (share_context_id is null);
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_context_select on public.multiplayer_share_contexts
    for select to authenticated
    using (public.multiplayer_is_active_member(id));
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_member_select on public.multiplayer_share_members
    for select to authenticated
    using (
      user_id = (select auth.uid())
      or public.multiplayer_is_active_member(context_id)
    );
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_grant_select on public.multiplayer_entry_grants
    for select to authenticated
    using (user_id = (select auth.uid()) or public.multiplayer_can_read_entry(entry_id));
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_event_select on public.multiplayer_activity_events
    for select to authenticated
    using (public.multiplayer_is_active_member(context_id));
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_notification_select on public.multiplayer_notifications
    for select to authenticated
    using (
      user_id = (select auth.uid())
      and exists (
        select 1
        from public.multiplayer_activity_events ev
        where ev.id = event_id
          and public.multiplayer_is_active_member(ev.context_id)
      )
    );
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_attachment_select on public.multiplayer_attachments
    for select to authenticated
    using (deleted_at is null and public.multiplayer_can_read_entry(entry_id));
exception when duplicate_object then null;
end;
$$;

-- Direct writes to the collaboration tables are intentionally absent. Every
-- write is mediated by an RPC below. Reference, request, invite, notification,
-- and mutation tables also have no direct SELECT grant when their raw rows
-- contain private target IDs, token hashes, or replay receipts.
revoke all on table
  public.multiplayer_share_contexts,
  public.multiplayer_share_members,
  public.multiplayer_entry_grants,
  public.multiplayer_invites,
  public.multiplayer_entry_references,
  public.multiplayer_access_requests,
  public.multiplayer_activity_events,
  public.multiplayer_notifications,
  public.multiplayer_mutations,
  public.multiplayer_attachments
from public, anon;

revoke insert, update, delete, truncate, references, trigger on table
  public.multiplayer_share_contexts,
  public.multiplayer_share_members,
  public.multiplayer_entry_grants,
  public.multiplayer_invites,
  public.multiplayer_entry_references,
  public.multiplayer_access_requests,
  public.multiplayer_activity_events,
  public.multiplayer_notifications,
  public.multiplayer_mutations,
  public.multiplayer_attachments
from authenticated;

grant select on table
  public.multiplayer_share_contexts,
  public.multiplayer_share_members,
  public.multiplayer_entry_grants,
  public.multiplayer_activity_events,
  public.multiplayer_notifications,
  public.multiplayer_attachments
to authenticated;

-- Storage authorization follows the owning entry, never the URL. Paths are
-- registered before upload through multiplayer_register_attachment(). A
-- revoked user cannot mint a new signed URL. Already-minted URLs remain valid
-- until their short client-selected TTL expires, so clients must use a short
-- TTL and purge URL/file caches immediately on revocation.
do $$
begin
  create policy multiplayer_files_select on storage.objects
    for select to authenticated
    using (
      bucket_id = 'multiplayer-entry-files'
      and exists (
        select 1 from public.multiplayer_attachments a
        where a.object_path = name
          and a.deleted_at is null
          and public.multiplayer_can_read_entry(a.entry_id)
      )
    );
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_files_insert on storage.objects
    for insert to authenticated
    with check (
      bucket_id = 'multiplayer-entry-files'
      and exists (
        select 1 from public.multiplayer_attachments a
        where a.object_path = name
          and a.owner_id = (select auth.uid())
          and a.deleted_at is null
      )
    );
exception when duplicate_object then null;
end;
$$;

do $$
begin
  create policy multiplayer_files_delete on storage.objects
    for delete to authenticated
    using (
      bucket_id = 'multiplayer-entry-files'
      and public.multiplayer_can_delete_attachment_object(name)
    );
exception when duplicate_object then null;
end;
$$;

-- Idempotency helpers ---------------------------------------------------------

-- jsonb text has deterministic key ordering and normalized scalar rendering.
-- Hash the complete semantic request (never server time) so replaying the same
-- actor/mutation/operation with different arguments is rejected rather than
-- being mistaken for a successful retry. Sensitive invite tokens are present
-- only inside this one-way digest input and are never stored in plaintext.
create or replace function kebab_private.multiplayer_request_fingerprint(p_payload jsonb)
returns bytea
language sql
immutable
set search_path = ''
as $$
  select extensions.digest(
    convert_to(coalesce(p_payload, 'null'::jsonb)::text, 'UTF8'),
    'sha256'
  );
$$;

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
  select operation, request_fingerprint, result
  into v_operation, v_request_fingerprint, v_result
  from public.multiplayer_mutations
  where actor_id = p_actor and mutation_id = p_mutation_id;

  if found and (
    v_operation <> p_operation
    or v_request_fingerprint is distinct from p_request_fingerprint
  ) then
    raise exception 'Mutation id already used for a different request' using errcode = '23505';
  end if;
  return v_result;
end;
$$;

create or replace function kebab_private.multiplayer_record(
  p_actor uuid,
  p_mutation_id uuid,
  p_operation text,
  p_request_fingerprint bytea,
  p_result jsonb
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_operation text;
  v_request_fingerprint bytea;
  v_result jsonb;
begin
  insert into public.multiplayer_mutations(
    actor_id, mutation_id, operation, request_fingerprint, result
  ) values (
    p_actor, p_mutation_id, p_operation, p_request_fingerprint, p_result
  )
  on conflict (actor_id, mutation_id) do nothing;

  select operation, request_fingerprint, result
  into strict v_operation, v_request_fingerprint, v_result
  from public.multiplayer_mutations
  where actor_id = p_actor and mutation_id = p_mutation_id;

  if v_operation <> p_operation
     or v_request_fingerprint is distinct from p_request_fingerprint then
    raise exception 'Mutation id already used for a different request' using errcode = '23505';
  end if;
  return v_result;
end;
$$;

create or replace function kebab_private.multiplayer_event(
  p_context_id uuid,
  p_actor uuid,
  p_kind text,
  p_entry_id uuid,
  p_access_request_id uuid,
  p_mutation_id uuid
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  insert into public.multiplayer_activity_events(
    context_id, actor_id, kind, entry_id, access_request_id, mutation_id
  ) values (
    p_context_id, p_actor, p_kind, p_entry_id, p_access_request_id, p_mutation_id
  )
  on conflict (actor_id, mutation_id) do nothing
  returning id into v_id;

  if v_id is null then
    select id into strict v_id from public.multiplayer_activity_events
    where actor_id = p_actor and mutation_id = p_mutation_id and kind = p_kind;
  end if;
  return v_id;
end;
$$;

revoke all on function kebab_private.multiplayer_request_fingerprint(jsonb)
  from public, anon, authenticated;
revoke all on function kebab_private.multiplayer_replay(uuid, uuid, text, bytea)
  from public, anon, authenticated;
revoke all on function kebab_private.multiplayer_record(uuid, uuid, text, bytea, jsonb)
  from public, anon, authenticated;
revoke all on function kebab_private.multiplayer_event(uuid, uuid, text, uuid, uuid, uuid)
  from public, anon, authenticated;

-- Sharing and membership -----------------------------------------------------

create or replace function public.multiplayer_share_entry(
  p_entry_id uuid,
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
  v_context uuid;
  v_replay jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'share_entry',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('entry_id', p_entry_id)
    )
  );
  if v_replay is not null then return (v_replay->>'context_id')::uuid; end if;

  select share_context_id into v_context
  from public.entries
  where id = p_entry_id
    and user_id = v_actor
    and parent_id is null
    and deleted_at is null
  for update;
  if not found then raise exception 'Entry not found' using errcode = 'P0002'; end if;

  if v_context is null then
    if exists (
      select 1 from public.entries e
      where (e.id = p_entry_id or e.root_id = p_entry_id)
        and e.user_id <> v_actor
    ) then
      raise exception 'V1 can share only an entirely creator-authored existing thread'
        using errcode = '42501';
    end if;
    if exists (
      select 1 from public.entries e
      where (e.id = p_entry_id or e.root_id = p_entry_id)
        and e.attachments is not null
        and jsonb_typeof(e.attachments) = 'array'
        and jsonb_array_length(e.attachments) > 0
    ) then
      -- Legacy image references may point at the existing public bucket. Never
      -- convert them into shared content implicitly; migrate bytes and metadata
      -- to multiplayer-entry-files under an approved staging plan first.
      raise exception 'Legacy attachments must be migrated to private multiplayer storage before sharing'
        using errcode = '55000';
    end if;

    v_context := gen_random_uuid();
    insert into public.multiplayer_share_contexts(id, root_entry_id, created_by)
    values (v_context, p_entry_id, v_actor);

    insert into public.multiplayer_share_members(context_id, user_id, role, state, invited_by)
    values (v_context, v_actor, 'creator', 'active', v_actor);

    -- The existing owned conversational subtree becomes one collaboration
    -- boundary without copying or changing any author's immutable user_id.
    update public.entries
    set share_context_id = v_context,
        revision = revision + 1,
        updated_at = now(),
        mutation_id = case when id = p_entry_id then p_mutation_id else mutation_id end
    where id = p_entry_id or root_id = p_entry_id;
  else
    if not exists (
      select 1 from public.multiplayer_share_contexts
      where id = v_context and root_entry_id = p_entry_id and created_by = v_actor
    ) then
      raise exception 'Entry is already in another share context' using errcode = '42501';
    end if;
  end if;

  perform kebab_private.multiplayer_event(
    v_context, v_actor, 'entry_shared', p_entry_id, null, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'share_entry',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('entry_id', p_entry_id)
    ),
    jsonb_build_object('context_id', v_context)
  );
  return v_context;
end;
$$;

create or replace function public.multiplayer_create_invite(
  p_context_id uuid,
  p_recipient_user_id uuid,
  p_opaque_token text,
  p_mutation_id uuid
)
returns table(invite_id uuid, expires_at timestamptz)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
  v_id uuid;
  v_expiry timestamptz;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  if p_recipient_user_id is null or p_recipient_user_id = v_actor then
    raise exception 'A distinct recipient is required' using errcode = '22023';
  end if;
  if p_opaque_token is null or p_opaque_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception 'Opaque token must be exactly 43 base64url characters' using errcode = '22023';
  end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'create_invite',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'context_id', p_context_id,
      'recipient_user_id', p_recipient_user_id,
      'opaque_token', p_opaque_token
    ))
  );
  if v_replay is not null then
    invite_id := (v_replay->>'invite_id')::uuid;
    expires_at := (v_replay->>'expires_at')::timestamptz;
    return next;
    return;
  end if;

  if not exists (
    select 1 from public.multiplayer_share_contexts c
    where c.id = p_context_id and c.created_by = v_actor and c.state = 'active'
  ) then
    raise exception 'Only the active context creator may invite' using errcode = '42501';
  end if;

  v_id := gen_random_uuid();
  v_expiry := now() + interval '7 days';
  insert into public.multiplayer_invites(
    id, context_id, created_by, recipient_user_id, token_hash, expires_at
  ) values (
    v_id, p_context_id, v_actor, p_recipient_user_id,
    extensions.digest(convert_to(p_opaque_token, 'UTF8'), 'sha256'), v_expiry
  );

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'create_invite',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'context_id', p_context_id,
      'recipient_user_id', p_recipient_user_id,
      'opaque_token', p_opaque_token
    )),
    jsonb_build_object('invite_id', v_id, 'expires_at', v_expiry)
  );
  invite_id := v_id;
  expires_at := v_expiry;
  return next;
end;
$$;

create or replace function public.multiplayer_accept_invite(
  p_opaque_token text,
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
  v_invite public.multiplayer_invites%rowtype;
  v_event uuid;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  if p_opaque_token is null or p_opaque_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception 'Invite is invalid or unavailable' using errcode = '22023';
  end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'accept_invite',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('opaque_token', p_opaque_token)
    )
  );
  if v_replay is not null then return (v_replay->>'context_id')::uuid; end if;

  select * into v_invite
  from public.multiplayer_invites
  where token_hash = extensions.digest(convert_to(coalesce(p_opaque_token, ''), 'UTF8'), 'sha256')
  for update;
  if not found then raise exception 'Invite is invalid or unavailable' using errcode = 'P0002'; end if;
  if v_invite.recipient_user_id <> v_actor then
    raise exception 'Invite is invalid or unavailable' using errcode = '42501';
  end if;
  if v_invite.revoked_at is not null or v_invite.expires_at <= now() then
    raise exception 'Invite is invalid or unavailable' using errcode = '22023';
  end if;

  if v_invite.accepted_at is not null then
    if v_invite.accepted_by <> v_actor or not exists (
      select 1 from public.multiplayer_share_members
      where context_id = v_invite.context_id and user_id = v_actor and state = 'active'
    ) then
      raise exception 'Invite is no longer active' using errcode = '42501';
    end if;
  else
    insert into public.multiplayer_share_members(
      context_id, user_id, role, state, invited_by, joined_at,
      hidden_at, left_at, revoked_at
    ) values (
      v_invite.context_id, v_actor, 'member', 'active', v_invite.created_by, now(),
      null, null, null
    )
    on conflict (context_id, user_id) do update
    set state = 'active', invited_by = excluded.invited_by, joined_at = now(),
        hidden_at = null, left_at = null, revoked_at = null;

    update public.multiplayer_invites
    set accepted_at = now(), accepted_by = v_actor,
        acceptance_mutation_id = p_mutation_id
    where id = v_invite.id;

    v_event := kebab_private.multiplayer_event(
      v_invite.context_id, v_actor, 'invite_accepted', null, null, p_mutation_id
    );
    insert into public.multiplayer_notifications(event_id, user_id)
    values (v_event, v_invite.created_by)
    on conflict (event_id, user_id) do nothing;
  end if;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'accept_invite',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('opaque_token', p_opaque_token)
    ),
    jsonb_build_object('context_id', v_invite.context_id)
  );
  return v_invite.context_id;
end;
$$;

create or replace function public.multiplayer_revoke_invite(
  p_invite_id uuid,
  p_mutation_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'revoke_invite',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('invite_id', p_invite_id)
    )
  );
  if v_replay is not null then return true; end if;

  update public.multiplayer_invites i
  set revoked_at = coalesce(revoked_at, now())
  where i.id = p_invite_id and i.created_by = v_actor
    and exists (
      select 1 from public.multiplayer_share_contexts c
      where c.id = i.context_id and c.created_by = v_actor
    );
  if not found then raise exception 'Invite not found' using errcode = 'P0002'; end if;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'revoke_invite',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('invite_id', p_invite_id)
    ),
    jsonb_build_object('revoked', true)
  );
  return true;
end;
$$;

create or replace function public.multiplayer_set_hidden(
  p_context_id uuid,
  p_hidden boolean,
  p_mutation_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  if p_hidden is null then raise exception 'Hidden state is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'set_hidden',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'context_id', p_context_id,
      'hidden', p_hidden
    ))
  );
  if v_replay is not null then return (v_replay->>'hidden')::boolean; end if;

  update public.multiplayer_share_members
  set hidden_at = case when p_hidden then now() else null end
  where context_id = p_context_id and user_id = v_actor and state = 'active';
  if not found then raise exception 'Active membership not found' using errcode = '42501'; end if;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'set_hidden',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'context_id', p_context_id,
      'hidden', p_hidden
    )),
    jsonb_build_object('hidden', p_hidden)
  );
  return p_hidden;
end;
$$;

create or replace function public.multiplayer_leave_context(
  p_context_id uuid,
  p_mutation_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'leave_context',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('context_id', p_context_id)
    )
  );
  if v_replay is not null then return true; end if;

  update public.multiplayer_share_members
  set state = 'left', left_at = now(), hidden_at = null
  where context_id = p_context_id and user_id = v_actor
    and role = 'member' and state = 'active';
  if not found then raise exception 'Active non-creator membership not found' using errcode = '42501'; end if;

  perform kebab_private.multiplayer_event(
    p_context_id, v_actor, 'member_left', null, null, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'leave_context',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('context_id', p_context_id)
    ),
    jsonb_build_object('left', true)
  );
  return true;
end;
$$;

create or replace function public.multiplayer_revoke_member(
  p_context_id uuid,
  p_user_id uuid,
  p_mutation_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'revoke_member',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'context_id', p_context_id,
      'user_id', p_user_id
    ))
  );
  if v_replay is not null then return true; end if;

  if not exists (
    select 1 from public.multiplayer_share_contexts
    where id = p_context_id and created_by = v_actor and state = 'active'
  ) then
    raise exception 'Only the active context creator may revoke' using errcode = '42501';
  end if;

  update public.multiplayer_share_members
  set state = 'revoked', revoked_at = now(), hidden_at = null
  where context_id = p_context_id and user_id = p_user_id and role = 'member';
  if not found then raise exception 'Member not found' using errcode = 'P0002'; end if;

  update public.multiplayer_invites set revoked_at = coalesce(revoked_at, now())
  where context_id = p_context_id and recipient_user_id = p_user_id;

  perform kebab_private.multiplayer_event(
    p_context_id, v_actor, 'member_revoked', null, null, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'revoke_member',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'context_id', p_context_id,
      'user_id', p_user_id
    )),
    jsonb_build_object('revoked', true)
  );
  return true;
end;
$$;

-- Shared entry/reply mutations -----------------------------------------------

create or replace function public.multiplayer_append_reply(
  p_entry_id uuid,
  p_context_id uuid,
  p_parent_id uuid,
  p_content text,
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
  v_root uuid;
  v_depth integer;
  v_event uuid;
  v_existing public.entries%rowtype;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_entry_id is null or p_mutation_id is null then
    raise exception 'Entry and mutation ids are required' using errcode = '22004';
  end if;
  if p_content is null or btrim(p_content) = '' then
    raise exception 'Reply content is required' using errcode = '22023';
  end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'append_reply',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'entry_id', p_entry_id,
      'context_id', p_context_id,
      'parent_id', p_parent_id,
      'content', p_content
    ))
  );
  if v_replay is not null then return (v_replay->>'entry_id')::uuid; end if;

  if not exists (
    select 1 from public.multiplayer_share_members m
    join public.multiplayer_share_contexts c on c.id = m.context_id
    where m.context_id = p_context_id and m.user_id = v_actor
      and m.state = 'active' and c.state = 'active'
  ) then
    raise exception 'Active membership required' using errcode = '42501';
  end if;

  select c.root_entry_id, parent.depth + 1
  into v_root, v_depth
  from public.multiplayer_share_contexts c
  join public.entries parent on parent.id = p_parent_id
  where c.id = p_context_id
    and parent.share_context_id = c.id
    and parent.deleted_at is null;
  if not found then raise exception 'Parent not found in share context' using errcode = 'P0002'; end if;

  insert into public.entries(
    id, user_id, parent_id, root_id, depth, content, is_content_hidden,
    share_context_id, revision, updated_at, mutation_id
  ) values (
    p_entry_id, v_actor, p_parent_id, v_root, v_depth, p_content, false,
    p_context_id, 0, now(), p_mutation_id
  )
  on conflict do nothing;

  select * into v_existing from public.entries where id = p_entry_id;
  if not found
     or v_existing.user_id <> v_actor
     or v_existing.parent_id <> p_parent_id
     or v_existing.root_id <> v_root
     or v_existing.share_context_id <> p_context_id
     or v_existing.content <> p_content then
    raise exception 'Entry id conflicts with another reply' using errcode = '23505';
  end if;

  v_event := kebab_private.multiplayer_event(
    p_context_id, v_actor, 'reply_added', p_entry_id, null, p_mutation_id
  );
  insert into public.multiplayer_notifications(event_id, user_id)
  select v_event, m.user_id
  from public.multiplayer_share_members m
  where m.context_id = p_context_id and m.state = 'active' and m.user_id <> v_actor
  on conflict (event_id, user_id) do nothing;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'append_reply',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'entry_id', p_entry_id,
      'context_id', p_context_id,
      'parent_id', p_parent_id,
      'content', p_content
    )),
    jsonb_build_object('entry_id', p_entry_id)
  );
  return p_entry_id;
end;
$$;

create or replace function public.multiplayer_update_entry(
  p_entry_id uuid,
  p_expected_revision bigint,
  p_content text,
  p_mutation_id uuid
)
returns bigint
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
  v_entry public.entries%rowtype;
  v_revision bigint;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  if p_expected_revision is null or p_content is null or btrim(p_content) = '' then
    raise exception 'Expected revision and content are required' using errcode = '22023';
  end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'update_entry',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'entry_id', p_entry_id,
      'expected_revision', p_expected_revision,
      'content', p_content
    ))
  );
  if v_replay is not null then return (v_replay->>'revision')::bigint; end if;

  select * into v_entry from public.entries where id = p_entry_id for update;
  if not found or v_entry.share_context_id is null then
    raise exception 'Shared entry not found' using errcode = 'P0002';
  end if;
  if v_entry.user_id <> v_actor then
    raise exception 'Only the author may edit this entry' using errcode = '42501';
  end if;
  if v_entry.deleted_at is not null then
    raise exception 'Deleted content cannot be edited' using errcode = '55000';
  end if;
  if not exists (
    select 1 from public.multiplayer_share_members
    where context_id = v_entry.share_context_id and user_id = v_actor and state = 'active'
  ) then
    raise exception 'Active membership required' using errcode = '42501';
  end if;
  if v_entry.revision <> p_expected_revision then
    raise exception 'Stale revision' using errcode = '40001';
  end if;

  update public.entries
  set content = p_content, revision = revision + 1,
      updated_at = now(), mutation_id = p_mutation_id
  where id = p_entry_id
  returning revision into v_revision;

  perform kebab_private.multiplayer_event(
    v_entry.share_context_id, v_actor, 'entry_edited', p_entry_id, null, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'update_entry',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'entry_id', p_entry_id,
      'expected_revision', p_expected_revision,
      'content', p_content
    )),
    jsonb_build_object('revision', v_revision)
  );
  return v_revision;
end;
$$;

create or replace function public.multiplayer_delete_entry(
  p_entry_id uuid,
  p_expected_revision bigint,
  p_mutation_id uuid
)
returns bigint
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
  v_entry public.entries%rowtype;
  v_revision bigint;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null or p_expected_revision is null then
    raise exception 'Mutation id and expected revision are required' using errcode = '22004';
  end if;

  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'delete_entry',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'entry_id', p_entry_id,
      'expected_revision', p_expected_revision
    ))
  );
  if v_replay is not null then return (v_replay->>'revision')::bigint; end if;

  select * into v_entry from public.entries where id = p_entry_id for update;
  if not found or v_entry.share_context_id is null then
    raise exception 'Shared entry not found' using errcode = 'P0002';
  end if;
  if v_entry.user_id <> v_actor then
    raise exception 'Only the author may delete this entry' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.multiplayer_share_members
    where context_id = v_entry.share_context_id and user_id = v_actor and state = 'active'
  ) then
    raise exception 'Active membership required' using errcode = '42501';
  end if;
  if v_entry.revision <> p_expected_revision then
    raise exception 'Stale revision' using errcode = '40001';
  end if;

  if v_entry.deleted_at is null then
    update public.entries
    set content = '', attachments = null, deleted_at = now(), deleted_by = v_actor,
        revision = revision + 1, updated_at = now(), mutation_id = p_mutation_id
    where id = p_entry_id
    returning revision into v_revision;

    update public.multiplayer_attachments
    set deleted_at = coalesce(deleted_at, now())
    where entry_id = p_entry_id;
  else
    v_revision := v_entry.revision;
  end if;

  perform kebab_private.multiplayer_event(
    v_entry.share_context_id, v_actor, 'entry_deleted', p_entry_id, null, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'delete_entry',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'entry_id', p_entry_id,
      'expected_revision', p_expected_revision
    )),
    jsonb_build_object('revision', v_revision)
  );
  return v_revision;
end;
$$;

create or replace function public.multiplayer_register_attachment(
  p_attachment_id uuid,
  p_entry_id uuid,
  p_object_path text,
  p_mime_type text,
  p_byte_size bigint,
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
  v_context uuid;
  v_expected_prefix text;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_attachment_id is null or p_mutation_id is null then
    raise exception 'Attachment and mutation ids are required' using errcode = '22004';
  end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'register_attachment',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'attachment_id', p_attachment_id,
      'entry_id', p_entry_id,
      'object_path', p_object_path,
      'mime_type', p_mime_type,
      'byte_size', p_byte_size
    ))
  );
  if v_replay is not null then return (v_replay->>'attachment_id')::uuid; end if;

  select share_context_id into v_context from public.entries
  where id = p_entry_id and user_id = v_actor and deleted_at is null;
  if not found or v_context is null then
    raise exception 'Only the author may attach to active shared content' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.multiplayer_share_members
    where context_id = v_context and user_id = v_actor and state = 'active'
  ) then
    raise exception 'Active membership required' using errcode = '42501';
  end if;

  v_expected_prefix := lower(v_actor::text) || '/' || lower(p_attachment_id::text) || '/';
  if p_object_path is null or left(lower(p_object_path), length(v_expected_prefix)) <> v_expected_prefix
     or position('..' in p_object_path) > 0 or length(p_object_path) > 512 then
    raise exception 'Invalid attachment object path' using errcode = '22023';
  end if;
  if p_mime_type is null or length(p_mime_type) > 255
     or p_byte_size is null or p_byte_size < 0 or p_byte_size > 52428800 then
    raise exception 'Invalid attachment metadata' using errcode = '22023';
  end if;

  insert into public.multiplayer_attachments(
    id, entry_id, owner_id, object_path, mime_type, byte_size, mutation_id
  ) values (
    p_attachment_id, p_entry_id, v_actor, p_object_path, p_mime_type, p_byte_size, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'register_attachment',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'attachment_id', p_attachment_id,
      'entry_id', p_entry_id,
      'object_path', p_object_path,
      'mime_type', p_mime_type,
      'byte_size', p_byte_size
    )),
    jsonb_build_object('attachment_id', p_attachment_id)
  );
  return p_attachment_id;
end;
$$;

-- Private references and access requests -------------------------------------

create or replace function public.multiplayer_create_reference(
  p_reference_id uuid,
  p_source_entry_id uuid,
  p_target_entry_id uuid,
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
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_reference_id is null or p_mutation_id is null then
    raise exception 'Reference and mutation ids are required' using errcode = '22004';
  end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'create_reference',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'reference_id', p_reference_id,
      'source_entry_id', p_source_entry_id,
      'target_entry_id', p_target_entry_id
    ))
  );
  if v_replay is not null then return (v_replay->>'reference_id')::uuid; end if;

  if not exists (
    select 1 from public.entries
    where id = p_source_entry_id and user_id = v_actor and deleted_at is null
  ) then
    raise exception 'Only the source author may add a reference' using errcode = '42501';
  end if;
  if not kebab_private.multiplayer_can_read_entry_as(p_target_entry_id, v_actor) then
    raise exception 'Target is not accessible' using errcode = '42501';
  end if;

  insert into public.multiplayer_entry_references(
    id, source_entry_id, target_entry_id, created_by, mutation_id
  ) values (
    p_reference_id, p_source_entry_id, p_target_entry_id, v_actor, p_mutation_id
  );
  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'create_reference',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'reference_id', p_reference_id,
      'source_entry_id', p_source_entry_id,
      'target_entry_id', p_target_entry_id
    )),
    jsonb_build_object('reference_id', p_reference_id)
  );
  return p_reference_id;
end;
$$;

create or replace function public.multiplayer_resolve_references(p_source_entry_id uuid)
returns table(reference_id uuid, access_state text, target_entry_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id,
         case
           when kebab_private.multiplayer_can_read_entry_as(r.target_entry_id, auth.uid())
             then 'available'::text
           else 'locked'::text
         end,
         case
           when kebab_private.multiplayer_can_read_entry_as(r.target_entry_id, auth.uid())
             then r.target_entry_id
           else null::uuid
         end
  from public.multiplayer_entry_references r
  where r.source_entry_id = p_source_entry_id
    and kebab_private.multiplayer_can_read_entry_as(r.source_entry_id, auth.uid())
  order by r.created_at, r.id;
$$;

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
  v_ref public.multiplayer_entry_references%rowtype;
  v_owner uuid;
  v_context uuid;
  v_request uuid;
  v_event uuid;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'request_access',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('reference_id', p_reference_id)
    )
  );
  if v_replay is not null then return (v_replay->>'request_id')::uuid; end if;

  select * into v_ref from public.multiplayer_entry_references where id = p_reference_id;
  if not found
     or not kebab_private.multiplayer_can_read_entry_as(v_ref.source_entry_id, v_actor) then
    raise exception 'Reference not found' using errcode = 'P0002';
  end if;
  if kebab_private.multiplayer_can_read_entry_as(v_ref.target_entry_id, v_actor) then
    raise exception 'Target is already accessible' using errcode = '22023';
  end if;

  select user_id into strict v_owner from public.entries where id = v_ref.target_entry_id;
  select share_context_id into strict v_context from public.entries where id = v_ref.source_entry_id;
  if v_context is null then raise exception 'Source is not shared' using errcode = '22023'; end if;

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
    v_actor, p_mutation_id, 'request_access',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('reference_id', p_reference_id)
    ),
    jsonb_build_object('request_id', v_request)
  );
  return v_request;
end;
$$;

create or replace function public.multiplayer_list_access_requests()
returns table(
  request_id uuid,
  reference_id uuid,
  direction text,
  state text,
  expires_at timestamptz,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.reference_id,
         case when r.owner_id = auth.uid() then 'incoming' else 'outgoing' end,
         case when r.state = 'pending' and r.expires_at <= now() then 'expired' else r.state end,
         r.expires_at, r.created_at
  from public.multiplayer_access_requests r
  where r.owner_id = auth.uid() or r.requester_id = auth.uid()
  order by r.created_at desc, r.id desc;
$$;

create or replace function public.multiplayer_resolve_access_request(
  p_request_id uuid,
  p_approve boolean,
  p_mutation_id uuid
)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
  v_request public.multiplayer_access_requests%rowtype;
  v_ref public.multiplayer_entry_references%rowtype;
  v_context uuid;
  v_state text;
  v_event uuid;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  if p_approve is null then raise exception 'Approval decision is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'resolve_access_request',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'request_id', p_request_id,
      'approve', p_approve
    ))
  );
  if v_replay is not null then return v_replay->>'state'; end if;

  select * into v_request from public.multiplayer_access_requests
  where id = p_request_id for update;
  if not found or v_request.owner_id <> v_actor then
    raise exception 'Access request unavailable' using errcode = '42501';
  end if;
  if v_request.state <> 'pending' or v_request.expires_at <= now() then
    raise exception 'Access request is no longer pending' using errcode = '55000';
  end if;
  select * into strict v_ref from public.multiplayer_entry_references
  where id = v_request.reference_id;

  select source.share_context_id into strict v_context
  from public.entries source where source.id = v_ref.source_entry_id
  for share;

  if p_approve then
    perform 1
    from public.entries target
    join public.entries source on source.id = v_ref.source_entry_id
    join public.multiplayer_share_members member
      on member.context_id = source.share_context_id and member.user_id = v_request.requester_id
    join public.multiplayer_share_contexts context
      on context.id = member.context_id and context.state = 'active'
    where target.id = v_ref.target_entry_id and target.user_id = v_actor
      and target.share_context_id is null and target.deleted_at is null
      and source.deleted_at is null and member.state = 'active'
    for share of target, member, context;
    if not found then
      raise exception 'Access request is no longer available' using errcode = '55000';
    end if;
  end if;

  v_state := case when p_approve then 'approved' else 'denied' end;
  update public.multiplayer_access_requests
  set state = v_state, resolved_at = now()
  where id = p_request_id;

  if p_approve then
    insert into public.multiplayer_entry_grants(entry_id, user_id, granted_by, revoked_at)
    values (v_ref.target_entry_id, v_request.requester_id, v_actor, null)
    on conflict (entry_id, user_id) do update
    set granted_by = excluded.granted_by, created_at = now(), revoked_at = null;
  end if;

  v_event := kebab_private.multiplayer_event(
    v_context, v_actor,
    case when p_approve then 'access_request_approved' else 'access_request_denied' end,
    null, p_request_id, p_mutation_id
  );
  insert into public.multiplayer_notifications(event_id, user_id)
  values (v_event, v_request.requester_id)
  on conflict (event_id, user_id) do nothing;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'resolve_access_request',
    kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
      'request_id', p_request_id,
      'approve', p_approve
    )),
    jsonb_build_object('state', v_state)
  );
  return v_state;
end;
$$;

-- Notifications --------------------------------------------------------------

create or replace function public.multiplayer_mark_notification_read(
  p_notification_id uuid,
  p_mutation_id uuid
)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_replay jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null then raise exception 'Mutation id is required' using errcode = '22004'; end if;
  v_replay := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'mark_notification_read',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('notification_id', p_notification_id)
    )
  );
  if v_replay is not null then return true; end if;

  update public.multiplayer_notifications n
  set read_at = coalesce(read_at, now())
  where n.id = p_notification_id and n.user_id = v_actor
    and exists (
      select 1 from public.multiplayer_activity_events ev
      join public.multiplayer_share_members m on m.context_id = ev.context_id
      where ev.id = n.event_id and m.user_id = v_actor and m.state = 'active'
    );
  if not found then raise exception 'Notification not found' using errcode = 'P0002'; end if;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'mark_notification_read',
    kebab_private.multiplayer_request_fingerprint(
      jsonb_build_object('notification_id', p_notification_id)
    ),
    jsonb_build_object('read', true)
  );
  return true;
end;
$$;

-- Multiplayer read contracts -------------------------------------------------
-- These are additive, versioned reads. Existing clients continue using the
-- current get_feed_page and direct thread queries until multiplayer_v1 is on.

create or replace function public.multiplayer_get_feed_page(
  p_limit integer default 75,
  p_before_order_at timestamptz default null,
  p_before_id uuid default null
)
returns table (
  id uuid,
  user_id uuid,
  parent_id uuid,
  root_id uuid,
  depth integer,
  content text,
  created_at timestamptz,
  pinned_at timestamptz,
  is_content_hidden boolean,
  comment_count bigint,
  resurface_count integer,
  fire_count integer,
  attachments jsonb,
  collection_id uuid,
  collection_name text,
  collection_parent_id uuid,
  collection_parent_name text,
  share_context_id uuid,
  revision bigint,
  updated_at timestamptz,
  deleted_at timestamptz,
  deleted_by uuid,
  feed_order_at timestamptz
)
language sql
stable
set search_path = ''
as $$
  with page as (
    select
      e.id, e.user_id, e.parent_id, e.root_id, e.depth, e.content,
      e.created_at, e.pinned_at, e.is_content_hidden,
      e.resurface_count, e.fire_count, e.attachments,
      c.id as collection_id, c.name as collection_name,
      c.parent_id as collection_parent_id,
      e.share_context_id, e.revision, e.updated_at, e.deleted_at, e.deleted_by,
      coalesce(e.last_resurfaced_at, e.created_at) as feed_order_at
    from public.entries e
    left join public.collection_entries ce on ce.entry_id = e.id
    left join public.collections c on c.id = ce.collection_id
    where e.parent_id is null
      and public.multiplayer_can_read_entry(e.id)
      and (
        (e.share_context_id is null and e.user_id = auth.uid())
        or exists (
          select 1 from public.multiplayer_share_members m
          where m.context_id = e.share_context_id
            and m.user_id = auth.uid()
            and m.state = 'active'
            and m.hidden_at is null
        )
      )
      and (
        p_before_order_at is null or p_before_id is null
        or (coalesce(e.last_resurfaced_at, e.created_at), e.id)
             < (p_before_order_at, p_before_id)
      )
    order by coalesce(e.last_resurfaced_at, e.created_at) desc, e.id desc
    limit least(greatest(coalesce(p_limit, 75), 1), 200)
  )
  select
    p.id, p.user_id, p.parent_id, p.root_id, p.depth,
    case when p.deleted_at is null then p.content else '' end,
    p.created_at, p.pinned_at, p.is_content_hidden,
    (
      select count(*) from public.entries ch
      where ch.root_id = p.id
        and ch.parent_id is not null
        and public.multiplayer_can_read_entry(ch.id)
    ),
    p.resurface_count, p.fire_count,
    case when p.deleted_at is null then p.attachments else null end,
    p.collection_id, p.collection_name, p.collection_parent_id,
    parent.name, p.share_context_id, p.revision, p.updated_at,
    p.deleted_at, p.deleted_by, p.feed_order_at
  from page p
  left join public.collections parent on parent.id = p.collection_parent_id
  order by p.feed_order_at desc, p.id desc;
$$;

create or replace function public.multiplayer_get_thread(p_root_entry_id uuid)
returns table (
  id uuid,
  user_id uuid,
  parent_id uuid,
  root_id uuid,
  depth integer,
  content text,
  created_at timestamptz,
  pinned_at timestamptz,
  is_content_hidden boolean,
  resurface_count integer,
  fire_count integer,
  attachments jsonb,
  share_context_id uuid,
  revision bigint,
  updated_at timestamptz,
  deleted_at timestamptz,
  deleted_by uuid
)
language sql
stable
set search_path = ''
as $$
  select e.id, e.user_id, e.parent_id, e.root_id, e.depth,
         case when e.deleted_at is null then e.content else '' end,
         e.created_at, e.pinned_at, e.is_content_hidden,
         e.resurface_count, e.fire_count,
         case when e.deleted_at is null then e.attachments else null end,
         e.share_context_id, e.revision, e.updated_at, e.deleted_at, e.deleted_by
  from public.entries e
  where (e.id = p_root_entry_id or e.root_id = p_root_entry_id)
    and public.multiplayer_can_read_entry(e.id)
  order by e.created_at, e.id;
$$;

-- Function grants ------------------------------------------------------------

revoke all on function public.multiplayer_share_entry(uuid, uuid) from public, anon;
revoke all on function public.multiplayer_create_invite(uuid, uuid, text, uuid) from public, anon;
revoke all on function public.multiplayer_accept_invite(text, uuid) from public, anon;
revoke all on function public.multiplayer_revoke_invite(uuid, uuid) from public, anon;
revoke all on function public.multiplayer_set_hidden(uuid, boolean, uuid) from public, anon;
revoke all on function public.multiplayer_leave_context(uuid, uuid) from public, anon;
revoke all on function public.multiplayer_revoke_member(uuid, uuid, uuid) from public, anon;
revoke all on function public.multiplayer_append_reply(uuid, uuid, uuid, text, uuid) from public, anon;
revoke all on function public.multiplayer_update_entry(uuid, bigint, text, uuid) from public, anon;
revoke all on function public.multiplayer_delete_entry(uuid, bigint, uuid) from public, anon;
revoke all on function public.multiplayer_register_attachment(uuid, uuid, text, text, bigint, uuid) from public, anon;
revoke all on function public.multiplayer_create_reference(uuid, uuid, uuid, uuid) from public, anon;
revoke all on function public.multiplayer_resolve_references(uuid) from public, anon;
revoke all on function public.multiplayer_request_access(uuid, uuid) from public, anon;
revoke all on function public.multiplayer_list_access_requests() from public, anon;
revoke all on function public.multiplayer_resolve_access_request(uuid, boolean, uuid) from public, anon;
revoke all on function public.multiplayer_mark_notification_read(uuid, uuid) from public, anon;
revoke all on function public.multiplayer_get_feed_page(integer, timestamptz, uuid) from public, anon;
revoke all on function public.multiplayer_get_thread(uuid) from public, anon;

grant execute on function public.multiplayer_share_entry(uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_create_invite(uuid, uuid, text, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_accept_invite(text, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_revoke_invite(uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_set_hidden(uuid, boolean, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_leave_context(uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_revoke_member(uuid, uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_append_reply(uuid, uuid, uuid, text, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_update_entry(uuid, bigint, text, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_delete_entry(uuid, bigint, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_register_attachment(uuid, uuid, text, text, bigint, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_create_reference(uuid, uuid, uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_resolve_references(uuid) to authenticated, service_role;
grant execute on function public.multiplayer_request_access(uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_list_access_requests() to authenticated, service_role;
grant execute on function public.multiplayer_resolve_access_request(uuid, boolean, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_mark_notification_read(uuid, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_get_feed_page(integer, timestamptz, uuid) to authenticated, service_role;
grant execute on function public.multiplayer_get_thread(uuid) to authenticated, service_role;

-- Never expose token hashes, raw reference targets, private request targets,
-- or mutation receipts through PostgREST, even when future grants drift.
revoke all on table
  public.multiplayer_invites,
  public.multiplayer_entry_references,
  public.multiplayer_access_requests,
  public.multiplayer_mutations
from authenticated;

commit;
