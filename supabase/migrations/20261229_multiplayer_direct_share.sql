begin;

-- Additive live contract. Apply after 20261228_multiplayer_v1.sql on a
-- disposable, schema-reconciled Supabase project first.
create table if not exists public.multiplayer_onboarding_links (
  id uuid primary key default gen_random_uuid(),
  context_id uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  recipient_email text not null,
  token_hash bytea not null unique,
  expires_at timestamptz not null default (now() + interval '7 days'),
  claimed_by uuid references auth.users(id) on delete set null,
  revoked_at timestamptz
);
alter table public.multiplayer_onboarding_links enable row level security;
revoke all on public.multiplayer_onboarding_links from public, anon, authenticated;

-- The row also contains the viewer's personal hide and last-seen state.
-- The definer membership predicates continue to authorize context reads.
alter policy multiplayer_member_select on public.multiplayer_share_members
  using (user_id = (select auth.uid()));

-- Typed internal links are stripped of raw target IDs and preview metadata
-- before a legacy private thread becomes visible to another account.
create or replace function kebab_private.multiplayer_normalize_references(p_root uuid, p_owner uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_row record;
  v_item jsonb;
  v_match text[];
  v_target uuid;
  v_content text;
  v_link_pattern constant text :=
    'https://kebab[.]example/entry/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})';
begin
  for v_row in
    select e.id, e.content, e.attachments, e.is_content_hidden
    from public.entries e
    where e.id = p_root or e.root_id = p_root
    for update
  loop
    if v_row.is_content_hidden then
      raise exception 'Unhide the thread content before sharing' using errcode = '22023';
    end if;
    v_content := v_row.content;
    for v_match in select regexp_matches(v_content, v_link_pattern, 'gi') loop
      v_target := v_match[1]::uuid;
      if kebab_private.multiplayer_can_read_entry_as(v_target, p_owner) then
        insert into public.multiplayer_entry_references(id, source_entry_id, target_entry_id, created_by, mutation_id)
        select gen_random_uuid(), v_row.id, v_target, p_owner, gen_random_uuid()
        where not exists (select 1 from public.multiplayer_entry_references r
          where r.source_entry_id = v_row.id and r.target_entry_id = v_target);
      end if;
    end loop;
    v_content := regexp_replace(v_content, v_link_pattern || '[^[:space:])>]*', '[Kebab reference]', 'gi');
    for v_item in select value from jsonb_array_elements(coalesce(nullif(v_row.attachments, 'null'::jsonb), '[]'::jsonb))
    loop
      v_match := regexp_match(v_item->>'url', '^' || v_link_pattern || '$', 'i');
      if v_item->>'type' is distinct from 'link' or v_match is null then
        raise exception 'Only text and private Kebab references can be shared in this version' using errcode = '22023';
      end if;
      v_target := v_match[1]::uuid;
      if kebab_private.multiplayer_can_read_entry_as(v_target, p_owner) then
        insert into public.multiplayer_entry_references(id, source_entry_id, target_entry_id, created_by, mutation_id)
        select gen_random_uuid(), v_row.id, v_target, p_owner, gen_random_uuid()
        where not exists (select 1 from public.multiplayer_entry_references r
          where r.source_entry_id = v_row.id and r.target_entry_id = v_target);
      end if;
    end loop;
    if v_content is distinct from v_row.content or v_row.attachments is not null then
      update public.entries set content = v_content, attachments = null where id = v_row.id;
    end if;
  end loop;
end;
$$;
revoke all on function kebab_private.multiplayer_normalize_references(uuid, uuid)
  from public, anon, authenticated;

create or replace function public.multiplayer_share_with_email(
  p_entry_id uuid, p_email text, p_opaque_token text, p_mutation_id uuid
)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_email text := lower(btrim(p_email));
  v_recipient uuid;
  v_context uuid;
  v_event uuid;
  v_result jsonb;
  v_hash bytea;
  v_changed integer;
begin
  if v_actor is null then raise exception 'Sign in required' using errcode = '28000'; end if;
  if p_mutation_id is null or v_email is null or length(v_email) > 254
     or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'
     or p_opaque_token is null or p_opaque_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception 'Invalid sharing request' using errcode = '22023';
  end if;
  -- Serialize sharing of this root so retries and simultaneous grants see
  -- the committed receipt/member before deciding whether to emit activity.
  select share_context_id into v_context from public.entries
  where id = p_entry_id and user_id = v_actor and parent_id is null and deleted_at is null
  for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  v_hash := kebab_private.multiplayer_request_fingerprint(
    jsonb_build_object('entry_id', p_entry_id, 'email', v_email, 'token', p_opaque_token));
  v_result := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'share_with_email', v_hash);
  if v_result is not null then return v_result; end if;
  if exists (select 1 from auth.users u where u.id = v_actor and lower(u.email) = v_email) then
    raise exception 'Choose another person' using errcode = '22023';
  end if;
  if (select count(*) from public.multiplayer_mutations m
      where m.actor_id = v_actor and m.operation = 'share_with_email'
        and m.created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Sharing limit reached' using errcode = '54000';
  end if;
  if v_context is null then
    perform kebab_private.multiplayer_normalize_references(p_entry_id, v_actor);
    v_context := public.multiplayer_share_entry(p_entry_id, gen_random_uuid());
  end if;
  if not exists (select 1 from public.multiplayer_share_contexts c
    where c.id = v_context and c.created_by = v_actor and c.state = 'active') then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;
  select u.id into v_recipient from auth.users u
  where lower(u.email) = v_email and u.email_confirmed_at is not null and u.deleted_at is null
    and coalesce(u.is_anonymous, false) = false
  order by u.id limit 1;
  if v_recipient is null then
    update public.multiplayer_onboarding_links set revoked_at = now()
    where context_id = v_context and recipient_email = v_email and claimed_by is null and revoked_at is null;
    insert into public.multiplayer_onboarding_links(context_id, recipient_email, token_hash)
    values (v_context, v_email, extensions.digest(convert_to(p_opaque_token, 'UTF8'), 'sha256'));
    v_result := jsonb_build_object('outcome', 'onboarding', 'context_id', v_context);
  else
    update public.multiplayer_onboarding_links set revoked_at = now()
    where context_id = v_context and recipient_email = v_email and claimed_by is null and revoked_at is null;
    insert into public.multiplayer_share_members(context_id, user_id, invited_by)
    values (v_context, v_recipient, v_actor)
    on conflict (context_id, user_id) do update set
      state = 'active', invited_by = excluded.invited_by, joined_at = now(),
      hidden_at = null, left_at = null, revoked_at = null
    where public.multiplayer_share_members.state <> 'active';
    get diagnostics v_changed = row_count;
    if v_changed > 0 then
      v_event := kebab_private.multiplayer_event(v_context, v_actor, 'entry_shared', p_entry_id, null, p_mutation_id);
      insert into public.multiplayer_notifications(event_id, user_id) values (v_event, v_recipient);
    end if;
    v_result := jsonb_build_object('outcome', 'shared', 'context_id', v_context);
  end if;
  return kebab_private.multiplayer_record(v_actor, p_mutation_id, 'share_with_email', v_hash, v_result);
end;
$$;

create or replace function public.multiplayer_claim_onboarding(p_opaque_token text, p_mutation_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_link public.multiplayer_onboarding_links%rowtype;
  v_context public.multiplayer_share_contexts%rowtype;
  v_hash bytea;
  v_result jsonb;
  v_event uuid;
  v_changed integer;
begin
  if v_actor is null or p_mutation_id is null or p_opaque_token is null
     or p_opaque_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception 'Link unavailable' using errcode = '42501';
  end if;
  select l.* into v_link from public.multiplayer_onboarding_links l
  join auth.users u on u.id = v_actor and lower(u.email) = l.recipient_email
    and u.email_confirmed_at is not null and u.deleted_at is null and coalesce(u.is_anonymous, false) = false
  where l.token_hash = extensions.digest(convert_to(p_opaque_token, 'UTF8'), 'sha256')
    and l.revoked_at is null and l.expires_at > now() for update of l;
  if not found then raise exception 'Link unavailable' using errcode = '42501'; end if;
  select * into v_context from public.multiplayer_share_contexts c
  where c.id = v_link.context_id and c.state = 'active';
  if not found then raise exception 'Link unavailable' using errcode = '42501'; end if;
  v_hash := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('token', p_opaque_token));
  v_result := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'claim_onboarding', v_hash);
  if v_link.claimed_by is not null then
    if v_link.claimed_by = v_actor and public.multiplayer_is_active_member(v_context.id) then
      perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'claim_onboarding', v_hash,
        jsonb_build_object('entry_id', v_context.root_entry_id));
      return v_context.root_entry_id;
    end if;
    raise exception 'Link unavailable' using errcode = '42501';
  end if;
  if v_result is not null then raise exception 'Link unavailable' using errcode = '42501'; end if;
  insert into public.multiplayer_share_members(context_id, user_id, invited_by)
  values (v_context.id, v_actor, v_context.created_by)
  on conflict (context_id, user_id) do update set
    state = 'active', invited_by = excluded.invited_by, joined_at = now(),
    hidden_at = null, left_at = null, revoked_at = null
  where public.multiplayer_share_members.state = 'left';
  get diagnostics v_changed = row_count;
  if not public.multiplayer_is_active_member(v_context.id) then
    raise exception 'Link unavailable' using errcode = '42501';
  end if;
  update public.multiplayer_onboarding_links set claimed_by = v_actor where id = v_link.id;
  if v_changed > 0 then
    v_event := kebab_private.multiplayer_event(v_context.id, v_context.created_by,
      'entry_shared', v_context.root_entry_id, null, gen_random_uuid());
    insert into public.multiplayer_notifications(event_id, user_id) values (v_event, v_actor);
  end if;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'claim_onboarding', v_hash,
    jsonb_build_object('entry_id', v_context.root_entry_id));
  return v_context.root_entry_id;
end;
$$;

create or replace function public.multiplayer_feed_visibility(p_entry_ids uuid[])
returns table(id uuid, visible boolean)
language sql stable set search_path = '' as $$
  select e.id,
    case when e.share_context_id is null then e.user_id = auth.uid()
      else exists (select 1 from public.multiplayer_share_members m
        where m.context_id = e.share_context_id and m.user_id = auth.uid()
          and m.state = 'active' and m.hidden_at is null) end
  from public.entries e where e.id = any(p_entry_ids) and e.parent_id is null
    and public.multiplayer_can_read_entry(e.id);
$$;

-- Owner collection views retain their existing order and membership. Join
-- canonical collaboration metadata so those views cannot use legacy writes.
create or replace function public.multiplayer_get_scoped_feed_page(
  p_collection_id uuid, p_include_subs boolean, p_limit integer,
  p_before_order_at timestamptz default null, p_before_id uuid default null
)
returns setof jsonb language sql stable set search_path = '' as $$
  select to_jsonb(p) || jsonb_build_object(
    'share_context_id', e.share_context_id, 'revision', e.revision,
    'updated_at', e.updated_at, 'deleted_at', e.deleted_at, 'deleted_by', e.deleted_by,
    'mutation_id', e.mutation_id
  )
  from public.get_feed_page(p_collection_id, p_include_subs, p_limit, p_before_order_at, p_before_id) p
  join public.entries e on e.id = p.id
  where p_collection_id is not null and e.user_id = auth.uid()
  order by p.feed_order_at desc, p.id desc;
$$;

create or replace function public.multiplayer_activity_inbox()
returns table(id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz)
language sql stable set search_path = '' as $$
  select n.id, a.kind,
    case when public.multiplayer_can_read_entry(a.entry_id) then a.entry_id end,
    n.created_at, n.read_at
  from public.multiplayer_notifications n
  join public.multiplayer_activity_events a on a.id = n.event_id
  where n.user_id = auth.uid()
  order by n.created_at desc, n.id desc limit 100;
$$;

create or replace function public.multiplayer_resurface_entry(p_entry_id uuid, p_mutation_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_hash bytea := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('entry_id', p_entry_id));
  v_result jsonb;
  v_count integer;
begin
  if v_actor is null or p_mutation_id is null then raise exception 'Invalid request' using errcode = '42501'; end if;
  perform 1 from public.entries e where e.id = p_entry_id and e.user_id = v_actor
    and e.share_context_id is not null and e.parent_id is null and e.deleted_at is null
    and e.pinned_at is null and public.multiplayer_is_active_member(e.share_context_id) for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  v_result := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'resurface_shared', v_hash);
  if v_result is not null then return (v_result->>'count')::integer; end if;
  update public.entries e set resurface_count = e.resurface_count + 1, last_resurfaced_at = now()
    where e.id = p_entry_id returning e.resurface_count into v_count;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'resurface_shared', v_hash,
    jsonb_build_object('count', v_count));
  return v_count;
end;
$$;

-- Disable the first-slice policies and require bounded server-side delivery
-- for the multiplayer bucket. Legacy bucket policies continue to apply.
alter policy multiplayer_files_select on storage.objects using (false);
alter policy multiplayer_files_insert on storage.objects with check (false);
alter policy multiplayer_files_delete on storage.objects using (false);
do $$
begin
  create policy multiplayer_files_require_server_delivery on storage.objects
    as restrictive for all to anon, authenticated
    using (bucket_id <> 'multiplayer-entry-files') with check (bucket_id <> 'multiplayer-entry-files');
exception when duplicate_object then null;
end;
$$;
revoke select on public.multiplayer_attachments from authenticated;
revoke execute on function public.multiplayer_register_attachment(uuid, uuid, text, text, bigint, uuid)
  from authenticated;

create or replace function public.multiplayer_resolve_references(p_source_entry_id uuid)
returns table(reference_id uuid, access_state text, target_entry_id uuid)
language sql stable security definer set search_path = '' as $$
  select r.id,
    case when access.allowed then 'available'::text else 'locked'::text end,
    case when access.allowed then r.target_entry_id end
  from public.multiplayer_entry_references r
  join public.entries source on source.id = r.source_entry_id and source.deleted_at is null
  cross join lateral (
    select kebab_private.multiplayer_can_read_entry_as(r.target_entry_id, auth.uid()) as allowed
  ) access
  where r.source_entry_id = p_source_entry_id
    and kebab_private.multiplayer_can_read_entry_as(r.source_entry_id, auth.uid())
  order by r.created_at, r.id;
$$;

-- An old private-write client cannot append a context-less child to a
-- shared thread. Locking the canonical root also serializes share vs append.
create or replace function kebab_private.multiplayer_guard_entry_boundary()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_root_context uuid;
begin
  if new.parent_id is not null and new.share_context_id is null then
    select root.share_context_id into v_root_context from public.entries root
    join public.entries parent on root.id = coalesce(parent.root_id, parent.id)
    where parent.id = new.parent_id for key share of root;
    if v_root_context is not null or exists (select 1 from public.entries
      where id = new.parent_id and share_context_id is not null) then
      raise exception 'Use the shared reply endpoint' using errcode = '42501';
    end if;
  end if;
  if new.share_context_id is not null and new.content ~* 'https://kebab[.]example/entry/' then
    raise exception 'Share private entry links as typed references' using errcode = '22023';
  end if;
  return new;
end;
$$;
create or replace trigger z_multiplayer_guard_entry_boundary before insert or update of parent_id, root_id, share_context_id, content
on public.entries for each row execute function kebab_private.multiplayer_guard_entry_boundary();
revoke all on function kebab_private.multiplayer_guard_entry_boundary() from public, anon, authenticated;

-- Existing-account sharing never exposes the former manual-accept flow.
revoke execute on function public.multiplayer_create_invite(uuid, uuid, text, uuid),
  public.multiplayer_accept_invite(text, uuid), public.multiplayer_share_entry(uuid, uuid) from authenticated;
revoke all on function public.multiplayer_share_with_email(uuid, text, text, uuid),
  public.multiplayer_claim_onboarding(text, uuid), public.multiplayer_feed_visibility(uuid[]),
  public.multiplayer_activity_inbox(), public.multiplayer_resurface_entry(uuid, uuid),
  public.multiplayer_get_scoped_feed_page(uuid, boolean, integer, timestamptz, uuid) from public, anon;
grant execute on function public.multiplayer_share_with_email(uuid, text, text, uuid),
  public.multiplayer_claim_onboarding(text, uuid), public.multiplayer_feed_visibility(uuid[]),
  public.multiplayer_activity_inbox(), public.multiplayer_resurface_entry(uuid, uuid),
  public.multiplayer_get_scoped_feed_page(uuid, boolean, integer, timestamptz, uuid) to authenticated;

commit;
