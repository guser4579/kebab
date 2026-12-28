begin;

-- A shape key lets a client merge checks into the layout it already has.
-- Changes to prose, indentation, labels or item order require canonical content.
create or replace function kebab_private.multiplayer_checklist_shape(p_content text)
returns text language sql immutable set search_path = '' as $$
  select encode(extensions.digest(convert_to(
    regexp_replace(p_content, E'(^[ \\t]*- \\[)[xX](\\] )', E'\\1 \\2', 'gn'), 'UTF8'
  ), 'sha256'), 'hex');
$$;
revoke all on function kebab_private.multiplayer_checklist_shape(text) from public, anon, authenticated;

create or replace function public.multiplayer_checklist_state(p_entry_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'entry_revision', e.revision,
    'shape_key', kebab_private.multiplayer_checklist_shape(e.content),
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', item.id, 'line_index', item.line_index, 'checked', item.checked, 'revision', item.revision
      ) order by item.line_index)
      from kebab_private.multiplayer_checklist_items item where item.entry_id = e.id
    ), '[]'::jsonb)
  )
  from public.entries e
  where e.id = p_entry_id and e.share_context_id is not null and e.deleted_at is null and not e.is_content_hidden
    and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid());
$$;

create or replace function public.multiplayer_set_checklist_item_102(
  p_entry_id uuid, p_item_id uuid, p_expected_revision bigint, p_checked boolean, p_mutation_id uuid
)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform public.multiplayer_set_checklist_item(
    p_entry_id, p_item_id, p_expected_revision, p_checked, p_mutation_id
  );
  return public.multiplayer_checklist_state(p_entry_id);
end;
$$;
revoke all on function public.multiplayer_set_checklist_item_102(uuid,uuid,bigint,boolean,uuid) from public, anon;
grant execute on function public.multiplayer_set_checklist_item_102(uuid,uuid,bigint,boolean,uuid) to authenticated;

-- The original event kind remains valid for installed clients. The optional
-- marker only selects a narrower read; it carries no checklist content.
alter table public.multiplayer_realtime_signals
  add column if not exists checklist_only boolean not null default false;

create or replace function kebab_private.multiplayer_signal_entry_change()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.share_context_id is not null and (
    tg_op = 'INSERT'
    or new.revision is distinct from old.revision
    or new.deleted_at is distinct from old.deleted_at
    or new.share_context_id is distinct from old.share_context_id
  ) then
    if tg_op = 'UPDATE' and new.content is distinct from old.content
      and new.share_context_id is not distinct from old.share_context_id
      and new.deleted_at is not distinct from old.deleted_at
      and new.is_content_hidden is not distinct from old.is_content_hidden
      and new.attachments is not distinct from old.attachments
      and kebab_private.multiplayer_checklist_shape(new.content) = kebab_private.multiplayer_checklist_shape(old.content)
    then
      insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id, checklist_only)
      select m.user_id, new.share_context_id, 'content_changed', new.id, true
      from public.multiplayer_share_members m
      where m.context_id = new.share_context_id and m.state = 'active';
    else
      perform kebab_private.multiplayer_emit_content_signal(new.id, new.share_context_id);
    end if;
  end if;
  return new;
end;
$$;

-- Legacy avatars were stored as full URLs. Normalize only this project's
-- dedicated profile-photo keys. Keep the original stored references intact.
alter table public.profiles add column if not exists avatar_revision bigint not null default 0;

create or replace function kebab_private.multiplayer_avatar_revision()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.avatar_revision := (new.avatar_url is not null)::integer;
  else
    new.avatar_revision := old.avatar_revision + (new.avatar_url is distinct from old.avatar_url)::integer;
  end if;
  return new;
end;
$$;
revoke all on function kebab_private.multiplayer_avatar_revision() from public, anon, authenticated;
create or replace trigger multiplayer_profile_avatar_revision
  before insert or update on public.profiles for each row
  execute function kebab_private.multiplayer_avatar_revision();

create or replace function kebab_private.multiplayer_avatar_path(p_owner uuid, p_reference text)
returns text language sql immutable set search_path = '' as $$
  select case when key ~ ('^' || lower(p_owner::text) ||
    '/avatar-[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}[.]jpg$') then key end
  from (select case
    when p_reference ~ '^https://bjhyaqjimicxtgulvnrl[.]supabase[.]co/storage/v1/object/(public|authenticated)/entry-images/'
      then regexp_replace(split_part(p_reference, '?', 1),
        '^https://bjhyaqjimicxtgulvnrl[.]supabase[.]co/storage/v1/object/(public|authenticated)/entry-images/', '')
    else p_reference end as key) parsed;
$$;
revoke all on function kebab_private.multiplayer_avatar_path(uuid,text) from public, anon, authenticated;

create or replace function kebab_private.multiplayer_identity(p_user_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when p_user_id is not null then jsonb_build_object(
    'name', kebab_private.multiplayer_label_for(p_user_id),
    'person_id', active.id,
    'avatar_path', kebab_private.multiplayer_avatar_path(active.id, profile.avatar_url),
    'avatar_revision', case when active.id is not null then coalesce(profile.avatar_revision, 0) end
  ) end
  from (select p_user_id as id) target
  left join auth.users active on active.id = target.id and active.deleted_at is null
    and not exists (select 1 from public.multiplayer_account_retirements r where r.user_id = active.id)
  left join public.profiles profile on profile.id = active.id;
$$;

-- Preserve the signing policy's current audience checks for normalized keys.
create or replace function public.multiplayer_can_read_avatar(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.multiplayer_account_active() and exists (
    select 1 from public.profiles p
    join auth.users u on u.id = p.id and u.deleted_at is null
    where kebab_private.multiplayer_avatar_path(p.id, p.avatar_url) = p_path
      and not exists (select 1 from public.multiplayer_account_retirements r where r.user_id = p.id)
      and (
        p.id = auth.uid()
        or exists (
          select 1 from public.multiplayer_share_members m
          join public.multiplayer_share_contexts c on c.id = m.context_id and c.state = 'active'
          where m.user_id = auth.uid() and m.state = 'active'
            and (m.invited_by = p.id or exists (
              select 1 from public.entries e where e.share_context_id = m.context_id and e.user_id = p.id
            ))
        )
        or exists (
          select 1 from public.multiplayer_entry_grants g
          join public.entries e on e.id = g.entry_id and e.user_id = p.id
          where g.user_id = auth.uid() and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid())
        )
        or exists (
          select 1 from public.multiplayer_notifications n
          join public.multiplayer_activity_events a on a.id = n.event_id
          where n.user_id = auth.uid() and a.actor_id = p.id
            and kebab_private.multiplayer_can_read_entry_as(a.entry_id, auth.uid())
        )
      )
  );
$$;

-- Legacy ordering and aggregate projections remain available to old clients.
-- The new count belongs to the authenticated viewer.
create or replace view public.multiplayer_entries_102
with (security_invoker = true) as
select e.*, case when e.user_id = auth.uid() then e.resurface_count else 0 end
    + coalesce(viewer.resurface_count, 0) as viewer_resurface_count
from public.multiplayer_entries_with_identity e
left join public.multiplayer_viewer_resurfaces viewer
  on e.parent_id is null and viewer.context_id = e.share_context_id and viewer.user_id = auth.uid();
revoke all on public.multiplayer_entries_102 from public, anon;
grant select on public.multiplayer_entries_102 to authenticated;

create or replace function public.multiplayer_feed_page_102(
  p_limit integer default 75, p_before_order_at timestamptz default null, p_before_id uuid default null
)
returns setof jsonb language sql stable set search_path = '' as $$
  select to_jsonb(page) || jsonb_build_object(
    'identity', entry.identity, 'viewer_resurface_count', entry.viewer_resurface_count
  )
  from public.multiplayer_get_feed_page(p_limit, p_before_order_at, p_before_id) page
  join public.multiplayer_entries_102 entry on entry.id = page.id
  order by page.feed_order_at desc, page.id desc;
$$;

create or replace function public.multiplayer_scoped_page_102(
  p_collection_id uuid, p_include_subs boolean, p_limit integer,
  p_before_order_at timestamptz default null, p_before_id uuid default null
)
returns setof jsonb language sql stable set search_path = '' as $$
  select page.row || jsonb_build_object(
    'identity', entry.identity, 'viewer_resurface_count', entry.viewer_resurface_count
  )
  from public.multiplayer_get_scoped_feed_page(
    p_collection_id, p_include_subs, p_limit, p_before_order_at, p_before_id
  ) with ordinality as page(row, position)
  join public.multiplayer_entries_102 entry on entry.id = (page.row->>'id')::uuid
  order by page.position;
$$;

create or replace function public.multiplayer_resurface_102(p_entry_id uuid, p_mutation_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_entry public.entries%rowtype;
  v_operation text;
  v_count integer;
  v_hash bytea := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('entry_id', p_entry_id));
begin
  if not public.multiplayer_account_active() or p_mutation_id is null then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;
  select * into v_entry from public.entries
    where id = p_entry_id and parent_id is null and deleted_at is null for update;
  if not found or (v_entry.share_context_id is null and v_entry.user_id <> v_actor)
    or (v_entry.share_context_id is not null and
        not kebab_private.multiplayer_is_active_member_as(v_entry.share_context_id, v_actor)) then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;

  select operation into v_operation from public.multiplayer_mutations
  where actor_id = v_actor and mutation_id = p_mutation_id;
  if v_operation is not null then
    if v_operation not in ('resurface_private_102', 'resurface_shared', 'personal_resurface') then
      raise exception 'Mutation identifier already used' using errcode = '23505';
    end if;
    perform kebab_private.multiplayer_replay(v_actor, p_mutation_id, v_operation, v_hash);
  elsif v_entry.share_context_id is not null then
    perform public.multiplayer_resurface_for_viewer(p_entry_id, p_mutation_id);
  else
    if v_entry.pinned_at is not null then
      raise exception 'Entry unavailable' using errcode = '42501';
    end if;
    perform public.resurface_entry(p_entry_id);
    perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'resurface_private_102',
      v_hash, jsonb_build_object('count', v_entry.resurface_count + 1));
  end if;

  select entry.viewer_resurface_count into v_count
  from public.multiplayer_entries_102 entry where entry.id = p_entry_id;
  return v_count;
end;
$$;

revoke all on function public.multiplayer_feed_page_102(integer,timestamptz,uuid),
  public.multiplayer_scoped_page_102(uuid,boolean,integer,timestamptz,uuid),
  public.multiplayer_resurface_102(uuid,uuid) from public, anon;
grant execute on function public.multiplayer_feed_page_102(integer,timestamptz,uuid),
  public.multiplayer_scoped_page_102(uuid,boolean,integer,timestamptz,uuid),
  public.multiplayer_resurface_102(uuid,uuid) to authenticated;

commit;
