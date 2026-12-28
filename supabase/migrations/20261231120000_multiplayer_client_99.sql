begin;
set local lock_timeout = '5s';

create table if not exists public.multiplayer_viewer_resurfaces (
  context_id uuid not null,
  user_id uuid not null,
  resurfaced_at timestamptz not null,
  resurface_count integer not null check (resurface_count > 0),
  primary key (context_id, user_id),
  foreign key (context_id, user_id) references public.multiplayer_share_members(context_id, user_id) on delete cascade
);
alter table public.multiplayer_viewer_resurfaces enable row level security;
revoke all on public.multiplayer_viewer_resurfaces from public, anon, authenticated;
grant select on public.multiplayer_viewer_resurfaces to authenticated;
do $$
begin
  create policy multiplayer_viewer_resurface_select on public.multiplayer_viewer_resurfaces
    for select to authenticated using (user_id = (select auth.uid()) and public.multiplayer_is_active_member(context_id));
exception when duplicate_object then null;
end;
$$;

create or replace function public.multiplayer_resurface_for_viewer(p_entry_id uuid, p_mutation_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_entry public.entries%rowtype;
  v_hash bytea := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('entry_id', p_entry_id));
  v_receipt jsonb;
  v_count integer;
begin
  if not public.multiplayer_account_active() or p_mutation_id is null then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;
  -- Keep the existing author resurface for unpinned roots. A pinned root
  -- retains its pin and uses the viewer projection, like a recipient's root.
  if exists (select 1 from public.entries where id = p_entry_id and user_id = v_actor and pinned_at is null) then
    return public.multiplayer_resurface_entry(p_entry_id, p_mutation_id);
  end if;
  select * into v_entry from public.entries
  where id = p_entry_id and parent_id is null and deleted_at is null
    and share_context_id is not null for share;
  if not found or not kebab_private.multiplayer_is_active_member_as(v_entry.share_context_id, v_actor) then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;
  perform 1 from public.multiplayer_share_members
  where context_id = v_entry.share_context_id and user_id = v_actor and state = 'active'
  for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  v_receipt := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'personal_resurface', v_hash);
  if v_receipt is not null then return (v_receipt->>'count')::integer; end if;
  insert into public.multiplayer_viewer_resurfaces(context_id, user_id, resurfaced_at, resurface_count)
  values (v_entry.share_context_id, v_actor, clock_timestamp(), 1)
  on conflict (context_id, user_id) do update
    set resurface_count = public.multiplayer_viewer_resurfaces.resurface_count + 1,
        resurfaced_at = excluded.resurfaced_at
  returning resurface_count into v_count;
  update public.multiplayer_share_members set hidden_at = null
  where context_id = v_entry.share_context_id and user_id = v_actor and hidden_at is not null;
  v_count := v_count + v_entry.resurface_count;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'personal_resurface', v_hash,
    jsonb_build_object('count', v_count));
  insert into public.multiplayer_realtime_signals(user_id, context_id, kind)
  values (v_actor, v_entry.share_context_id, 'content_changed');
  return v_count;
end;
$$;

-- Retain the existing feed contract, including cursor type and column order.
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
      e.resurface_count + coalesce(viewer.resurface_count, 0) as resurface_count,
      e.fire_count, e.attachments,
      c.id as collection_id, c.name as collection_name,
      c.parent_id as collection_parent_id,
      e.share_context_id, e.revision, e.updated_at, e.deleted_at, e.deleted_by,
      greatest(coalesce(e.last_resurfaced_at, e.created_at), viewer.resurfaced_at) as feed_order_at
    from public.entries e
    left join public.multiplayer_viewer_resurfaces viewer
      on viewer.context_id = e.share_context_id and viewer.user_id = auth.uid()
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
        or (greatest(coalesce(e.last_resurfaced_at, e.created_at), viewer.resurfaced_at), e.id)
             < (p_before_order_at, p_before_id)
      )
    order by greatest(coalesce(e.last_resurfaced_at, e.created_at), viewer.resurfaced_at) desc, e.id desc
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

create or replace function kebab_private.multiplayer_label_for(p_user_id uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case
    when p_user_id is null then null
    when u.id is null or u.deleted_at is not null or retired.user_id is not null then 'Deleted account'
    else coalesce(nullif(left(btrim(profile.display_name), 80), ''), 'Member ' || left(p_user_id::text, 6))
  end
  from (select p_user_id as id) target
  left join auth.users u on u.id = target.id
  left join public.profiles profile on profile.id = target.id
  left join public.multiplayer_account_retirements retired on retired.user_id = target.id;
$$;

create or replace function public.multiplayer_entry_attribution(p_entry_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'author', kebab_private.multiplayer_label_for(e.user_id),
    'sharer', case when e.parent_id is null and auth.uid() <> e.user_id
      then kebab_private.multiplayer_label_for(viewer.invited_by) end,
    'deleted_by', case when e.deleted_at is not null
      then kebab_private.multiplayer_label_for(coalesce(e.deleted_by, e.user_id)) end
  )
  from public.entries e
  left join public.multiplayer_share_members viewer
    on viewer.context_id = e.share_context_id and viewer.user_id = auth.uid()
  where e.id = p_entry_id and e.share_context_id is not null
    and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid());
$$;

create table if not exists kebab_private.multiplayer_copy_links (
  entry_id uuid primary key references public.entries(id) on delete cascade,
  seed bytea not null,
  token_hash bytea not null unique,
  revoked_at timestamptz
);
create table if not exists kebab_private.multiplayer_copy_requests (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references kebab_private.multiplayer_copy_links(entry_id) on delete cascade,
  token_hash bytea not null,
  requester_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  approved boolean,
  unique (token_hash, requester_id)
);
create index if not exists multiplayer_copy_requests_entry_pending_idx
  on kebab_private.multiplayer_copy_requests(entry_id, created_at) where approved is null;
create index if not exists multiplayer_copy_requests_requester_idx
  on kebab_private.multiplayer_copy_requests(requester_id, created_at);
alter table kebab_private.multiplayer_copy_links enable row level security;
alter table kebab_private.multiplayer_copy_requests enable row level security;
revoke all on kebab_private.multiplayer_copy_links, kebab_private.multiplayer_copy_requests from public, anon, authenticated;

create or replace function public.multiplayer_copy_entry_link(p_entry_id uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
  v_seed bytea;
  v_token text;
begin
  if not public.multiplayer_account_active() then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  perform 1 from public.entries e
  where e.id = p_entry_id and e.user_id = auth.uid() and e.parent_id is null and e.deleted_at is null
    and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid()) for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  select seed into v_seed from kebab_private.multiplayer_copy_links
  where entry_id = p_entry_id and revoked_at is null;
  if found then return encode(extensions.digest(v_seed, 'sha256'), 'hex'); end if;
  v_seed := extensions.gen_random_bytes(32);
  v_token := encode(extensions.digest(v_seed, 'sha256'), 'hex');
  insert into kebab_private.multiplayer_copy_links(entry_id, seed, token_hash)
  values (p_entry_id, v_seed, extensions.digest(v_token, 'sha256'))
  on conflict (entry_id) do update set seed = excluded.seed, token_hash = excluded.token_hash, revoked_at = null;
  return v_token;
end;
$$;

create or replace function public.multiplayer_revoke_entry_link(p_entry_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.multiplayer_account_active() then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  perform 1 from public.entries e where e.id = p_entry_id and e.user_id = auth.uid() for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  update kebab_private.multiplayer_copy_links set revoked_at = now()
  where entry_id = p_entry_id and revoked_at is null;
end;
$$;

create or replace function kebab_private.multiplayer_entry_for_token(p_token text)
returns setof public.entries language sql stable security definer set search_path = '' as $$
  select e.*
  from kebab_private.multiplayer_copy_links link
  join public.entries e on e.id = link.entry_id
  join auth.users owner on owner.id = e.user_id and owner.deleted_at is null
  where p_token ~ '^[a-f0-9]{64}$' and public.multiplayer_account_active()
    and link.token_hash = extensions.digest(p_token, 'sha256')
    and link.revoked_at is null and e.deleted_at is null
    and not exists (select 1 from public.multiplayer_account_retirements r where r.user_id = e.user_id);
$$;

create or replace function public.multiplayer_open_entry_link(p_token text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((
    select case when kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid())
      then jsonb_build_object('state', 'available', 'entry_id', e.id)
      else jsonb_build_object('state', case when request.id is null then 'locked'
        when request.approved is null then 'requested' when request.approved then 'unavailable' else 'denied' end) end
    from kebab_private.multiplayer_entry_for_token(p_token) e
    left join kebab_private.multiplayer_copy_requests request
      on request.entry_id = e.id and request.token_hash = extensions.digest(p_token, 'sha256')
      and request.requester_id = auth.uid()
  ), jsonb_build_object('state', 'unavailable'));
$$;

create or replace function public.multiplayer_request_entry_link(p_token text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_entry public.entries%rowtype;
  v_hash bytea := extensions.digest(p_token, 'sha256');
  v_actor uuid := auth.uid();
  v_changed integer;
begin
  select * into v_entry from kebab_private.multiplayer_entry_for_token(p_token);
  if not found then return jsonb_build_object('state', 'unavailable'); end if;
  if kebab_private.multiplayer_can_read_entry_as(v_entry.id, v_actor) then
    return jsonb_build_object('state', 'available', 'entry_id', v_entry.id);
  end if;
  -- Serialize rate-limit and duplicate checks for the requester.
  perform 1 from auth.users where id = v_actor for update;
  if not exists (select 1 from kebab_private.multiplayer_copy_requests r
      where r.token_hash = v_hash and r.requester_id = v_actor) then
    if (select count(*) from kebab_private.multiplayer_copy_requests
      where requester_id = v_actor and created_at > now() - interval '1 hour') >= 20 then
      raise exception 'Access request limit reached' using errcode = 'PT429';
    end if;
    insert into kebab_private.multiplayer_copy_requests(entry_id, token_hash, requester_id)
    select v_entry.id, v_hash, v_actor from kebab_private.multiplayer_copy_links l
      where l.entry_id = v_entry.id and l.token_hash = v_hash and l.revoked_at is null
    on conflict (token_hash, requester_id) do nothing;
    get diagnostics v_changed = row_count;
    if v_changed > 0 and v_entry.share_context_id is not null then
      insert into public.multiplayer_realtime_signals(user_id, context_id, kind)
      values (v_entry.user_id, v_entry.share_context_id, 'activity');
    end if;
  end if;
  return public.multiplayer_open_entry_link(p_token);
end;
$$;

create or replace function public.multiplayer_entry_link_requests()
returns table(id uuid, entry_id uuid, requester_name text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, r.entry_id, kebab_private.multiplayer_label_for(r.requester_id), r.created_at
  from kebab_private.multiplayer_copy_requests r
  join kebab_private.multiplayer_copy_links link on link.entry_id = r.entry_id
    and link.token_hash = r.token_hash and link.revoked_at is null
  join public.entries e on e.id = r.entry_id and e.user_id = auth.uid() and e.deleted_at is null
  join auth.users requester on requester.id = r.requester_id and requester.deleted_at is null
  where public.multiplayer_account_active() and r.approved is null
    and not exists (select 1 from public.multiplayer_account_retirements a where a.user_id = r.requester_id)
  order by r.created_at desc, r.id desc limit 100;
$$;

create or replace function public.multiplayer_decide_entry_link(p_request_id uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_request kebab_private.multiplayer_copy_requests%rowtype;
  v_actor uuid := auth.uid();
  v_context uuid;
  v_event uuid;
  v_changed integer;
begin
  if not public.multiplayer_account_active() or p_approve is null then
    raise exception 'Request unavailable' using errcode = '42501';
  end if;
  select r.* into v_request from kebab_private.multiplayer_copy_requests r
    join public.entries e on e.id = r.entry_id and e.user_id = v_actor and e.deleted_at is null
    where r.id = p_request_id for update of r, e;
  if not found or not exists (select 1 from kebab_private.multiplayer_copy_links l
      where l.entry_id = v_request.entry_id and l.token_hash = v_request.token_hash and l.revoked_at is null) then
    raise exception 'Request unavailable' using errcode = '42501';
  end if;
  if v_request.approved is not null then
    if v_request.approved = p_approve then return; end if;
    raise exception 'Request already resolved' using errcode = 'PT409';
  end if;
  if p_approve then
    perform 1 from auth.users u where u.id = v_request.requester_id and u.deleted_at is null
      and u.email_confirmed_at is not null and not coalesce(u.is_anonymous, false) for key share;
    if not found or exists (select 1 from public.multiplayer_account_retirements r
        where r.user_id = v_request.requester_id) then raise exception 'Request unavailable' using errcode = '42501'; end if;
    select e.share_context_id into v_context from public.entries e where e.id = v_request.entry_id;
    if v_context is null then
      perform kebab_private.multiplayer_normalize_references(v_request.entry_id, v_actor);
      v_context := public.multiplayer_share_entry(v_request.entry_id, gen_random_uuid());
    end if;
    if not kebab_private.multiplayer_is_active_member_as(v_context, v_actor) then
      raise exception 'Entry unavailable' using errcode = '42501';
    end if;
    insert into public.multiplayer_share_members(context_id, user_id, invited_by)
    values (v_context, v_request.requester_id, v_actor)
    on conflict (context_id, user_id) do update set state = 'active', invited_by = excluded.invited_by,
      joined_at = now(), hidden_at = null, left_at = null, revoked_at = null
    where public.multiplayer_share_members.state <> 'active';
    get diagnostics v_changed = row_count;
    if v_changed > 0 then
      v_event := kebab_private.multiplayer_event(v_context, v_actor, 'entry_shared',
        v_request.entry_id, null, gen_random_uuid());
      insert into public.multiplayer_notifications(event_id, user_id) values (v_event, v_request.requester_id);
    end if;
  end if;
  update kebab_private.multiplayer_copy_requests set approved = p_approve where id = v_request.id;
end;
$$;

create or replace function public.multiplayer_has_unread()
returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from public.multiplayer_notifications where user_id = auth.uid() and read_at is null)
    or exists (select 1 from public.multiplayer_entry_link_requests());
$$;

revoke all on function kebab_private.multiplayer_label_for(uuid), kebab_private.multiplayer_entry_for_token(text)
from public, anon, authenticated;
revoke all on function public.multiplayer_resurface_for_viewer(uuid, uuid),
  public.multiplayer_entry_attribution(uuid), public.multiplayer_copy_entry_link(uuid),
  public.multiplayer_revoke_entry_link(uuid), public.multiplayer_open_entry_link(text),
  public.multiplayer_request_entry_link(text), public.multiplayer_entry_link_requests(),
  public.multiplayer_decide_entry_link(uuid, boolean), public.multiplayer_has_unread()
from public, anon, authenticated;
grant execute on function public.multiplayer_resurface_for_viewer(uuid, uuid),
  public.multiplayer_entry_attribution(uuid), public.multiplayer_copy_entry_link(uuid),
  public.multiplayer_revoke_entry_link(uuid), public.multiplayer_open_entry_link(text),
  public.multiplayer_request_entry_link(text), public.multiplayer_entry_link_requests(),
  public.multiplayer_decide_entry_link(uuid, boolean), public.multiplayer_has_unread()
to authenticated;

notify pgrst, 'reload schema';
commit;
