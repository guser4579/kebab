begin;

-- Multiplayer v1 security/media hardening.
--
-- This migration deliberately does not update or replace any legacy storage
-- bucket. Shared media uses only the private multiplayer-entry-files bucket and
-- remains unreachable through storage RLS. A trusted Edge function validates
-- the caller's JWT, calls the service_role-only authorization RPCs below, and
-- performs/signs the bounded transfer. Object paths and signed URLs are never
-- stored on entries, activity, notifications, or realtime rows.

revoke all on schema kebab_private from public, anon, authenticated;

do $$
begin
  if not exists (
    select 1 from storage.buckets b
    where b.id = 'multiplayer-entry-files' and b.public = false
  ) then
    raise exception 'multiplayer-entry-files must already exist and be private'
      using errcode = '55000';
  end if;
end;
$$;

-- Fail closed if a legacy/private object URL or attachment payload would cross
-- the sharing boundary. Normalized media metadata belongs only in
-- multiplayer_attachments and the private transfer tables below.
create or replace function kebab_private.multiplayer_has_legacy_media_reference(p_value text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select position('/storage/v1/object/' in lower(coalesce(p_value, ''))) > 0
      or coalesce(p_value, '') ~* 'https?://[^[:space:]"'']+/(entry-images|entry-files|link-preview-images)/';
$$;

create or replace function kebab_private.multiplayer_guard_shared_payload()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.share_context_id is not null then
    if new.attachments is not null and new.attachments not in ('null'::jsonb, '[]'::jsonb) then
      raise exception 'Shared attachment payloads must be normalized'
        using errcode = '22023';
    end if;
    if kebab_private.multiplayer_has_legacy_media_reference(new.content) then
      raise exception 'Shared content may not contain storage object URLs'
        using errcode = '22023';
    end if;
    if new.deleted_at is not null and (
      coalesce(new.content, '') <> ''
      or new.attachments is not null
      or new.deleted_by is null
    ) then
      raise exception 'Invalid shared tombstone' using errcode = '22023';
    end if;
  end if;

  if tg_op = 'UPDATE' and old.share_context_id is not null and old.deleted_at is not null then
    if new.deleted_at is null
       or new.deleted_at is distinct from old.deleted_at
       or new.deleted_by is distinct from old.deleted_by
       or coalesce(new.content, '') <> ''
       or new.attachments is not null
       or new.user_id is distinct from old.user_id
       or new.parent_id is distinct from old.parent_id
       or new.root_id is distinct from old.root_id
       or new.share_context_id is distinct from old.share_context_id
       or new.revision is distinct from old.revision
       or new.mutation_id is distinct from old.mutation_id then
      raise exception 'Shared tombstones are immutable' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

do $$
begin
  if exists (
    select 1 from public.entries e
    where e.share_context_id is not null
      and (
        (e.attachments is not null and e.attachments not in ('null'::jsonb, '[]'::jsonb))
        or kebab_private.multiplayer_has_legacy_media_reference(e.content)
        or (e.deleted_at is not null and (
          coalesce(e.content, '') <> '' or e.attachments is not null or e.deleted_by is null
        ))
      )
  ) then
    raise exception 'Existing shared rows violate the normalized payload boundary'
      using errcode = '55000';
  end if;
end;
$$;

create or replace trigger zz_multiplayer_guard_shared_payload
before insert or update of user_id, parent_id, root_id, share_context_id, content,
  attachments, deleted_at, deleted_by, revision, mutation_id
on public.entries
for each row execute function kebab_private.multiplayer_guard_shared_payload();

-- Physical deletion would cascade through replies and can erase another
-- author's contribution. Account deletion therefore fails transactionally for
-- an account that still owns shared rows until a separately approved retained-
-- identity schema can detach auth.users without misattributing authorship.
create or replace function kebab_private.multiplayer_prevent_shared_entry_hard_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.share_context_id is not null then
    raise exception 'Shared entries must be tombstoned, not physically deleted'
      using errcode = '42501';
  end if;
  return old;
end;
$$;

create or replace trigger multiplayer_prevent_shared_entry_hard_delete
before delete on public.entries
for each row execute function kebab_private.multiplayer_prevent_shared_entry_hard_delete();

revoke all on function kebab_private.multiplayer_has_legacy_media_reference(text)
  from public, anon, authenticated;
revoke all on function kebab_private.multiplayer_guard_shared_payload()
  from public, anon, authenticated;
revoke all on function kebab_private.multiplayer_prevent_shared_entry_hard_delete()
  from public, anon, authenticated;

-- Server-mediated private media lifecycle. There are intentionally no direct
-- application-role grants or permissive policies on either table.
create table if not exists public.multiplayer_media_transfers (
  id             uuid primary key default gen_random_uuid(),
  attachment_id  uuid not null unique
                   references public.multiplayer_attachments(id) on delete cascade,
  entry_id        uuid not null references public.entries(id) on delete cascade,
  owner_id        uuid not null references auth.users(id) on delete cascade,
  bucket_id       text not null default 'multiplayer-entry-files'
                   check (bucket_id = 'multiplayer-entry-files'),
  object_path     text not null unique,
  mime_type       text not null,
  byte_size       bigint not null check (byte_size >= 0 and byte_size <= 52428800),
  state           text not null default 'prepared'
                   check (state in ('prepared', 'uploading', 'complete', 'aborted', 'expired')),
  mutation_id     uuid not null,
  created_at      timestamptz not null default now(),
  expires_at      timestamptz not null default (now() + interval '15 minutes'),
  completed_at    timestamptz,
  unique (owner_id, mutation_id),
  check (expires_at > created_at)
);

create index if not exists multiplayer_media_transfers_expiry_idx
  on public.multiplayer_media_transfers(expires_at)
  where state in ('prepared', 'uploading');

create table if not exists public.multiplayer_media_cleanup_queue (
  id               uuid primary key default gen_random_uuid(),
  attachment_id    uuid references public.multiplayer_attachments(id) on delete set null,
  bucket_id         text not null check (bucket_id = 'multiplayer-entry-files'),
  object_path       text not null unique,
  reason            text not null
                     check (reason in ('aborted', 'expired', 'entry_tombstoned')),
  requested_at      timestamptz not null default now(),
  not_before        timestamptz not null default now(),
  leased_until      timestamptz,
  attempts          integer not null default 0 check (attempts >= 0),
  completed_at      timestamptz,
  last_error_code   text
);

create index if not exists multiplayer_media_cleanup_ready_idx
  on public.multiplayer_media_cleanup_queue(not_before, requested_at)
  where completed_at is null;

alter table public.multiplayer_media_transfers enable row level security;
alter table public.multiplayer_media_cleanup_queue enable row level security;
revoke all on public.multiplayer_media_transfers,
  public.multiplayer_media_cleanup_queue from public, anon, authenticated;

-- Realtime is an invalidation accelerator only. These rows carry no body,
-- invite token, email, object path, or URL. Clients must refetch authorized
-- canonical data after every signal.
create table if not exists public.multiplayer_realtime_signals (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users(id) on delete cascade,
  context_id  uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  kind        text not null
                check (kind in ('activity', 'content_changed', 'membership_changed')),
  subject_id  uuid,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null default (now() + interval '7 days'),
  check (expires_at > created_at)
);

create index if not exists multiplayer_realtime_signals_user_idx
  on public.multiplayer_realtime_signals(user_id, created_at desc, id desc);

alter table public.multiplayer_realtime_signals enable row level security;
do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_policies
    where schemaname = 'public' and tablename = 'multiplayer_realtime_signals'
      and policyname = 'multiplayer_realtime_signal_select'
  ) then
    create policy multiplayer_realtime_signal_select
      on public.multiplayer_realtime_signals for select to authenticated
      using (user_id = (select auth.uid()) and expires_at > now());
  end if;
  if not exists (
    select 1 from pg_catalog.pg_policies
    where schemaname = 'public' and tablename = 'multiplayer_realtime_signals'
      and policyname = 'multiplayer_realtime_signal_select'
      and permissive = 'PERMISSIVE'
      and cmd = 'SELECT'
      and 'authenticated' = any(roles)
      and coalesce(qual, '') like '%user_id%auth.uid%expires_at%now%'
  ) then
    raise exception 'Incompatible multiplayer realtime signal policy'
      using errcode = '55000';
  end if;
end;
$$;
revoke all on public.multiplayer_realtime_signals from public, anon, authenticated;
grant select on public.multiplayer_realtime_signals to authenticated;

create or replace function kebab_private.multiplayer_emit_content_signal(
  p_entry_id uuid,
  p_context_id uuid
)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id)
  select m.user_id, p_context_id, 'content_changed', p_entry_id
  from public.multiplayer_share_members m
  where m.context_id = p_context_id and m.state = 'active';
$$;

create or replace function kebab_private.multiplayer_signal_entry_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.share_context_id is not null and (
    tg_op = 'INSERT'
    or new.revision is distinct from old.revision
    or new.deleted_at is distinct from old.deleted_at
    or new.share_context_id is distinct from old.share_context_id
  ) then
    perform kebab_private.multiplayer_emit_content_signal(new.id, new.share_context_id);
  end if;
  return new;
end;
$$;

create or replace function kebab_private.multiplayer_signal_notification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_context uuid;
begin
  select e.context_id into v_context
  from public.multiplayer_activity_events e
  where e.id = new.event_id;
  if v_context is not null then
    insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id)
    values (new.user_id, v_context, 'activity', new.id);
  end if;
  return new;
end;
$$;

create or replace function kebab_private.multiplayer_signal_membership()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id)
    select m.user_id, old.context_id, 'membership_changed', null::uuid
    from public.multiplayer_share_members m
    where m.context_id = old.context_id and m.state = 'active'
      and m.user_id <> old.user_id
      and exists (
        select 1 from public.multiplayer_share_contexts c where c.id = old.context_id
      );
    return old;
  end if;
  insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id)
  select distinct target.user_id, new.context_id, 'membership_changed', null::uuid
  from (
    select new.user_id
    union all
    select m.user_id from public.multiplayer_share_members m
    where m.context_id = new.context_id and m.state = 'active'
  ) target;
  return new;
end;
$$;

create or replace trigger multiplayer_signal_entry_change
after insert or update of revision, deleted_at, share_context_id
on public.entries
for each row execute function kebab_private.multiplayer_signal_entry_change();

create or replace trigger multiplayer_signal_notification
after insert on public.multiplayer_notifications
for each row execute function kebab_private.multiplayer_signal_notification();

create or replace trigger multiplayer_signal_membership
after insert or delete or update of state, hidden_at, left_at, revoked_at
on public.multiplayer_share_members
for each row execute function kebab_private.multiplayer_signal_membership();

revoke all on function kebab_private.multiplayer_emit_content_signal(uuid, uuid),
  kebab_private.multiplayer_signal_entry_change(),
  kebab_private.multiplayer_signal_notification(),
  kebab_private.multiplayer_signal_membership()
from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_catalog.pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_catalog.pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'multiplayer_realtime_signals'
     ) then
    alter publication supabase_realtime add table public.multiplayer_realtime_signals;
  end if;
end;
$$;

-- Client prepares an upload without receiving a storage path or URL.
create or replace function public.multiplayer_begin_media_upload(
  p_entry_id uuid,
  p_attachment_id uuid,
  p_mime_type text,
  p_byte_size bigint,
  p_mutation_id uuid
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_entry public.entries%rowtype;
  v_upload_id uuid := extensions.gen_random_uuid();
  v_object_path text;
  v_expires_at timestamptz := now() + interval '15 minutes';
  v_fingerprint bytea;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_attachment_id is null or p_mutation_id is null or p_entry_id is null
     or p_byte_size is null or p_byte_size < 0 or p_byte_size > 52428800
     or p_mime_type is null or length(p_mime_type) > 255
     or p_mime_type !~ '^[A-Za-z0-9][A-Za-z0-9!#$&^_.+-]*/[A-Za-z0-9][A-Za-z0-9!#$&^_.+-]*$' then
    raise exception 'Invalid media upload request' using errcode = '22023';
  end if;

  v_fingerprint := kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
    'entry_id', p_entry_id, 'attachment_id', p_attachment_id,
    'mime_type', lower(p_mime_type), 'byte_size', p_byte_size
  ));
  v_result := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'begin_media_upload', v_fingerprint
  );
  if v_result is not null then return v_result; end if;

  select e.* into v_entry from public.entries e
  where e.id = p_entry_id and e.user_id = v_actor
    and e.share_context_id is not null and e.deleted_at is null
  for update;
  if not found or not exists (
    select 1 from public.multiplayer_share_members m
    where m.context_id = v_entry.share_context_id
      and m.user_id = v_actor and m.state = 'active'
  ) then
    raise exception 'Only an active author may attach shared media'
      using errcode = '42501';
  end if;

  v_object_path := lower(v_actor::text) || '/' || lower(p_attachment_id::text) || '/payload';
  insert into public.multiplayer_attachments(
    id, entry_id, owner_id, object_path, mime_type, byte_size, mutation_id
  ) values (
    p_attachment_id, p_entry_id, v_actor, v_object_path,
    lower(p_mime_type), p_byte_size, p_mutation_id
  );
  insert into public.multiplayer_media_transfers(
    id, attachment_id, entry_id, owner_id, bucket_id, object_path,
    mime_type, byte_size, mutation_id, expires_at
  ) values (
    v_upload_id, p_attachment_id, p_entry_id, v_actor,
    'multiplayer-entry-files', v_object_path, lower(p_mime_type),
    p_byte_size, p_mutation_id, v_expires_at
  );

  v_result := jsonb_build_object(
    'upload_id', v_upload_id,
    'attachment_id', p_attachment_id,
    'expires_at', v_expires_at
  );
  return kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'begin_media_upload', v_fingerprint, v_result
  );
end;
$$;

-- Edge-only. The Edge function must validate the caller's JWT and pass that
-- exact auth user id as p_actor_id. Client roles cannot execute this function.
create or replace function public.multiplayer_authorize_media_upload(
  p_actor_id uuid,
  p_upload_id uuid
)
returns table(
  bucket_id text,
  object_path text,
  mime_type text,
  byte_size bigint,
  expires_at timestamptz
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_transfer public.multiplayer_media_transfers%rowtype;
begin
  if p_actor_id is null or p_upload_id is null then
    raise exception 'Upload unavailable' using errcode = '42501';
  end if;
  select t.* into v_transfer
  from public.multiplayer_media_transfers t
  join public.entries e on e.id = t.entry_id
  where t.id = p_upload_id and t.owner_id = p_actor_id
    and t.state in ('prepared', 'uploading') and t.expires_at > now()
    and e.user_id = p_actor_id and e.deleted_at is null
    and kebab_private.multiplayer_can_read_entry_as(e.id, p_actor_id)
  for update of t;
  if not found then raise exception 'Upload unavailable' using errcode = '42501'; end if;
  update public.multiplayer_media_transfers t set state = 'uploading'
  where t.id = v_transfer.id and t.state = 'prepared';
  return query select v_transfer.bucket_id, v_transfer.object_path,
    v_transfer.mime_type, v_transfer.byte_size, v_transfer.expires_at;
end;
$$;

-- Edge-only finalize. Before calling, Edge must inspect the stored object and
-- reject/delete it unless size and media type match the authorization record.
create or replace function public.multiplayer_complete_media_upload(
  p_actor_id uuid,
  p_upload_id uuid,
  p_mutation_id uuid
)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_transfer public.multiplayer_media_transfers%rowtype;
  v_fingerprint bytea;
  v_result jsonb;
begin
  if p_actor_id is null or p_upload_id is null or p_mutation_id is null then
    raise exception 'Upload unavailable' using errcode = '42501';
  end if;
  v_fingerprint := kebab_private.multiplayer_request_fingerprint(
    jsonb_build_object('upload_id', p_upload_id)
  );
  v_result := kebab_private.multiplayer_replay(
    p_actor_id, p_mutation_id, 'complete_media_upload', v_fingerprint
  );
  if v_result is not null then return (v_result->>'attachment_id')::uuid; end if;

  select t.* into v_transfer
  from public.multiplayer_media_transfers t
  join public.entries e on e.id = t.entry_id
  where t.id = p_upload_id and t.owner_id = p_actor_id
    and t.state in ('prepared', 'uploading') and t.expires_at > now()
    and e.user_id = p_actor_id and e.deleted_at is null
    and kebab_private.multiplayer_can_read_entry_as(e.id, p_actor_id)
  for update of t;
  if not found or not exists (
    select 1 from storage.objects o
    where o.bucket_id = v_transfer.bucket_id and o.name = v_transfer.object_path
      and coalesce(o.metadata->>'size', '') ~ '^[0-9]{1,20}$'
      and (o.metadata->>'size')::numeric = v_transfer.byte_size::numeric
      and lower(btrim(coalesce(o.metadata->>'mimetype', ''))) = v_transfer.mime_type
  ) then
    raise exception 'Upload unavailable' using errcode = '42501';
  end if;

  update public.multiplayer_media_transfers
  set state = 'complete', completed_at = now()
  where id = v_transfer.id;
  perform kebab_private.multiplayer_emit_content_signal(
    v_transfer.entry_id,
    (select e.share_context_id from public.entries e where e.id = v_transfer.entry_id)
  );
  perform kebab_private.multiplayer_record(
    p_actor_id, p_mutation_id, 'complete_media_upload', v_fingerprint,
    jsonb_build_object('attachment_id', v_transfer.attachment_id)
  );
  return v_transfer.attachment_id;
end;
$$;

-- Edge-only read authorization. Edge may return a freshly signed URL or proxy
-- the object, but the resulting authorization must not exceed max_age_seconds.
create or replace function public.multiplayer_authorize_media_download(
  p_actor_id uuid,
  p_attachment_id uuid
)
returns table(
  bucket_id text,
  object_path text,
  mime_type text,
  byte_size bigint,
  max_age_seconds integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select t.bucket_id, t.object_path, t.mime_type, t.byte_size, 300
  from public.multiplayer_media_transfers t
  join public.multiplayer_attachments a on a.id = t.attachment_id
  join public.entries e on e.id = t.entry_id
  where p_actor_id is not null
    and t.attachment_id = p_attachment_id
    and t.state = 'complete'
    and a.deleted_at is null
    and e.deleted_at is null
    and kebab_private.multiplayer_can_read_entry_as(e.id, p_actor_id);
$$;

create or replace function public.multiplayer_abort_media_upload(
  p_upload_id uuid,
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
  v_transfer public.multiplayer_media_transfers%rowtype;
  v_fingerprint bytea;
  v_result jsonb;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_upload_id is null or p_mutation_id is null then
    raise exception 'Invalid abort request' using errcode = '22023';
  end if;
  v_fingerprint := kebab_private.multiplayer_request_fingerprint(
    jsonb_build_object('upload_id', p_upload_id)
  );
  v_result := kebab_private.multiplayer_replay(
    v_actor, p_mutation_id, 'abort_media_upload', v_fingerprint
  );
  if v_result is not null then return (v_result->>'attachment_id')::uuid; end if;

  select t.* into v_transfer from public.multiplayer_media_transfers t
  where t.id = p_upload_id and t.owner_id = v_actor
    and t.state in ('prepared', 'uploading')
  for update;
  if not found then raise exception 'Upload unavailable' using errcode = '42501'; end if;

  update public.multiplayer_media_transfers set state = 'aborted'
  where id = v_transfer.id;
  update public.multiplayer_attachments set deleted_at = coalesce(deleted_at, now())
  where id = v_transfer.attachment_id;
  insert into public.multiplayer_media_cleanup_queue(
    attachment_id, bucket_id, object_path, reason
  ) values (
    v_transfer.attachment_id, v_transfer.bucket_id, v_transfer.object_path, 'aborted'
  )
  on conflict (object_path) do update set
    reason = excluded.reason, requested_at = now(), not_before = now(),
    leased_until = null, completed_at = null, last_error_code = null;

  perform kebab_private.multiplayer_record(
    v_actor, p_mutation_id, 'abort_media_upload', v_fingerprint,
    jsonb_build_object('attachment_id', v_transfer.attachment_id)
  );
  return v_transfer.attachment_id;
end;
$$;

-- Immediate logical revocation precedes asynchronous object deletion.
create or replace function kebab_private.multiplayer_after_entry_tombstone()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.deleted_at is null and new.deleted_at is not null then
    update public.multiplayer_attachments a
    set deleted_at = coalesce(a.deleted_at, now())
    where a.entry_id = new.id;

    update public.multiplayer_media_transfers t
    set state = 'expired'
    where t.entry_id = new.id and t.state in ('prepared', 'uploading');

    insert into public.multiplayer_media_cleanup_queue(
      attachment_id, bucket_id, object_path, reason
    )
    select t.attachment_id, t.bucket_id, t.object_path, 'entry_tombstoned'
    from public.multiplayer_media_transfers t
    where t.entry_id = new.id
    on conflict (object_path) do update set
      reason = excluded.reason, requested_at = now(), not_before = now(),
      leased_until = null, completed_at = null, last_error_code = null;

    update public.multiplayer_access_requests ar
    set state = 'revoked', resolved_at = now()
    where ar.state = 'pending' and exists (
      select 1 from public.multiplayer_entry_references r
      where r.id = ar.reference_id
        and (r.source_entry_id = new.id or r.target_entry_id = new.id)
    );
  end if;
  return new;
end;
$$;

create or replace trigger multiplayer_after_entry_tombstone
after update of deleted_at on public.entries
for each row execute function kebab_private.multiplayer_after_entry_tombstone();

revoke all on function kebab_private.multiplayer_after_entry_tombstone()
  from public, anon, authenticated;

-- Scheduled service-role maintenance. This does not delete storage objects;
-- workers lease only normalized paths from the private multiplayer bucket.
create or replace function public.multiplayer_run_security_cleanup()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_expired_transfers integer := 0;
  v_expired_requests integer := 0;
  v_expired_invites integer := 0;
  v_expired_onboarding integer := 0;
  v_deleted_signals integer := 0;
begin
  update public.multiplayer_media_transfers
  set state = 'expired'
  where state in ('prepared', 'uploading') and expires_at <= now();
  get diagnostics v_expired_transfers = row_count;

  update public.multiplayer_attachments a
  set deleted_at = coalesce(a.deleted_at, now())
  where a.deleted_at is null and exists (
    select 1 from public.multiplayer_media_transfers t
    where t.attachment_id = a.id and t.state = 'expired'
  );
  insert into public.multiplayer_media_cleanup_queue(
    attachment_id, bucket_id, object_path, reason
  )
  select t.attachment_id, t.bucket_id, t.object_path, 'expired'
  from public.multiplayer_media_transfers t
  where t.state = 'expired'
  on conflict (object_path) do nothing;

  update public.multiplayer_access_requests
  set state = 'expired', resolved_at = now()
  where state = 'pending' and expires_at <= now();
  get diagnostics v_expired_requests = row_count;

  update public.multiplayer_invites
  set revoked_at = now()
  where revoked_at is null and accepted_at is null and expires_at <= now();
  get diagnostics v_expired_invites = row_count;

  update public.multiplayer_onboarding_links
  set revoked_at = now()
  where revoked_at is null and claimed_by is null and expires_at <= now();
  get diagnostics v_expired_onboarding = row_count;

  delete from public.multiplayer_realtime_signals where expires_at <= now();
  get diagnostics v_deleted_signals = row_count;

  return jsonb_build_object(
    'expired_transfers', v_expired_transfers,
    'expired_access_requests', v_expired_requests,
    'expired_invites', v_expired_invites,
    'expired_onboarding_links', v_expired_onboarding,
    'deleted_realtime_signals', v_deleted_signals
  );
end;
$$;

create or replace function public.multiplayer_media_cleanup_batch(p_limit integer default 50)
returns table(cleanup_id uuid, bucket_id text, object_path text)
language sql
volatile
security definer
set search_path = ''
as $$
  with candidates as (
    select q.id
    from public.multiplayer_media_cleanup_queue q
    where q.completed_at is null
      and q.not_before <= now()
      and (q.leased_until is null or q.leased_until <= now())
    order by q.requested_at, q.id
    for update skip locked
    limit least(greatest(coalesce(p_limit, 50), 1), 100)
  ), leased as (
    update public.multiplayer_media_cleanup_queue q
    set leased_until = now() + interval '5 minutes',
        attempts = q.attempts + 1,
        last_error_code = null
    from candidates c
    where q.id = c.id
    returning q.id, q.bucket_id, q.object_path
  )
  select l.id, l.bucket_id, l.object_path from leased l;
$$;

create or replace function public.multiplayer_media_cleanup_ack(
  p_cleanup_id uuid,
  p_removed boolean,
  p_error_code text default null
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if p_cleanup_id is null or p_removed is null
     or (not p_removed and (
       p_error_code is null or p_error_code !~ '^[A-Za-z0-9_.-]{1,64}$'
     )) then
    raise exception 'Invalid cleanup acknowledgement' using errcode = '22023';
  end if;
  update public.multiplayer_media_cleanup_queue
  set completed_at = case when p_removed then now() else null end,
      leased_until = null,
      last_error_code = case when p_removed then null else p_error_code end,
      not_before = case when p_removed then not_before else now() + interval '5 minutes' end
  where id = p_cleanup_id and completed_at is null;
  if not found then raise exception 'Cleanup item unavailable' using errcode = 'P0002'; end if;
end;
$$;

-- Application roles receive only opaque lifecycle entry points. Storage paths,
-- finalization, signing authorization, and cleanup are service-role-only.
revoke all on function public.multiplayer_begin_media_upload(uuid, uuid, text, bigint, uuid),
  public.multiplayer_abort_media_upload(uuid, uuid),
  public.multiplayer_authorize_media_upload(uuid, uuid),
  public.multiplayer_complete_media_upload(uuid, uuid, uuid),
  public.multiplayer_authorize_media_download(uuid, uuid),
  public.multiplayer_run_security_cleanup(),
  public.multiplayer_media_cleanup_batch(integer),
  public.multiplayer_media_cleanup_ack(uuid, boolean, text)
from public, anon, authenticated;

grant execute on function public.multiplayer_begin_media_upload(uuid, uuid, text, bigint, uuid),
  public.multiplayer_abort_media_upload(uuid, uuid)
to authenticated;

grant execute on function public.multiplayer_authorize_media_upload(uuid, uuid),
  public.multiplayer_complete_media_upload(uuid, uuid, uuid),
  public.multiplayer_authorize_media_download(uuid, uuid),
  public.multiplayer_run_security_cleanup(),
  public.multiplayer_media_cleanup_batch(integer),
  public.multiplayer_media_cleanup_ack(uuid, boolean, text)
to service_role;

commit;
