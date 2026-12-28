begin;

-- The marker text remains the canonical body for existing clients. Item
-- identity and revisions are private metadata and never grant entry access.
create table if not exists kebab_private.multiplayer_checklist_items (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.entries(id) on delete cascade,
  label text not null,
  line_index integer not null check (line_index >= 0),
  checked boolean not null,
  revision bigint not null default 0
);
create index if not exists multiplayer_checklist_items_entry_idx
  on kebab_private.multiplayer_checklist_items(entry_id);
alter table kebab_private.multiplayer_checklist_items enable row level security;
revoke all on kebab_private.multiplayer_checklist_items from public, anon, authenticated;

create or replace function kebab_private.multiplayer_checklist_lines(p_content text)
returns table(line_index integer, label text, checked boolean)
language sql immutable set search_path = '' as $$
  select (ordinality - 1)::integer, substring(body from 7), left(body, 6) <> '- [ ] '
  from regexp_split_to_table(p_content, chr(10)) with ordinality as input(line, ordinality)
  cross join lateral (select ltrim(line, ' ' || chr(9)) as body) stripped
  where left(body, 6) in ('- [ ] ', '- [x] ', '- [X] ');
$$;

create or replace function kebab_private.multiplayer_reconcile_checklist()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_same_structure boolean := false;
begin
  if new.share_context_id is null then return new; end if;
  if new.deleted_at is not null then
    delete from kebab_private.multiplayer_checklist_items where entry_id = new.id;
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if new.content is not distinct from old.content
       and new.share_context_id is not distinct from old.share_context_id then return new; end if;
    v_same_structure := replace(replace(new.content, '- [x] ', '- [ ] '), '- [X] ', '- [ ] ') =
                        replace(replace(old.content, '- [x] ', '- [ ] '), '- [X] ', '- [ ] ');
  end if;

  -- Unchanged structure keeps all IDs. On a structural edit, unique labels
  -- follow their items. Ambiguous duplicate labels get new IDs so a queued
  -- write can never be applied to the wrong duplicate.
  with upcoming as (
    select l.*, count(*) over (partition by label) as matches
    from kebab_private.multiplayer_checklist_lines(new.content) l
  ), previous as (
    select i.*, count(*) over (partition by label) as matches
    from kebab_private.multiplayer_checklist_items i where i.entry_id = new.id
  ), reconciled as (
    select coalesce(p.id, gen_random_uuid()) as id, u.label, u.line_index, u.checked
    from upcoming u left join previous p on p.label = u.label and (
      (v_same_structure and p.line_index = u.line_index)
      or (not v_same_structure and p.matches = 1 and u.matches = 1)
    )
  ), removed as (
    delete from kebab_private.multiplayer_checklist_items i
    where i.entry_id = new.id and not exists (select 1 from reconciled r where r.id = i.id)
  )
  insert into kebab_private.multiplayer_checklist_items as item(id, entry_id, label, line_index, checked)
  select id, new.id, label, line_index, checked from reconciled
  on conflict (id) do update set
    line_index = excluded.line_index,
    revision = item.revision + (item.checked is distinct from excluded.checked)::integer,
    checked = excluded.checked
  where item.line_index is distinct from excluded.line_index or item.checked is distinct from excluded.checked;
  return new;
end;
$$;

create or replace trigger multiplayer_reconcile_checklist
after insert or update of content, share_context_id, deleted_at on public.entries
for each row execute function kebab_private.multiplayer_reconcile_checklist();

insert into kebab_private.multiplayer_checklist_items(entry_id, label, line_index, checked)
select e.id, item.label, item.line_index, item.checked
from public.entries e
cross join lateral kebab_private.multiplayer_checklist_lines(e.content) item
where e.share_context_id is not null and e.deleted_at is null
  and not exists (select 1 from kebab_private.multiplayer_checklist_items i where i.entry_id = e.id);

create or replace function public.multiplayer_checklist_state(p_entry_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('entry_revision', e.revision, 'items', coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', item.id, 'line_index', item.line_index, 'checked', item.checked, 'revision', item.revision
    ) order by item.line_index)
    from kebab_private.multiplayer_checklist_items item where item.entry_id = e.id
  ), '[]'::jsonb))
  from public.entries e
  where e.id = p_entry_id and e.share_context_id is not null and e.deleted_at is null and not e.is_content_hidden
    and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid());
$$;

create or replace function public.multiplayer_set_checklist_item(
  p_entry_id uuid, p_item_id uuid, p_expected_revision bigint, p_checked boolean, p_mutation_id uuid
)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_entry public.entries%rowtype;
  v_item kebab_private.multiplayer_checklist_items%rowtype;
  v_hash bytea := kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
    'entry_id', p_entry_id, 'item_id', p_item_id, 'revision', p_expected_revision, 'checked', p_checked
  ));
  v_receipt jsonb;
  v_lines text[];
  v_line text;
  v_indent integer;
begin
  if not public.multiplayer_account_active() then
    raise exception 'Checklist unavailable' using errcode = '42501';
  end if;
  if p_entry_id is null or p_item_id is null or p_expected_revision is null or p_checked is null or p_mutation_id is null then
    raise exception 'Incomplete checklist change' using errcode = '22023';
  end if;
  select * into v_entry from public.entries
  where id = p_entry_id and share_context_id is not null and deleted_at is null and not is_content_hidden
  for update;
  if not found or not kebab_private.multiplayer_can_read_entry_as(p_entry_id, v_actor) then
    raise exception 'Checklist unavailable' using errcode = '42501';
  end if;
  perform 1 from public.multiplayer_share_members
  where context_id = v_entry.share_context_id and user_id = v_actor and state = 'active'
  for share;
  if not found then raise exception 'Checklist unavailable' using errcode = '42501'; end if;

  v_receipt := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'set_checklist_item', v_hash);
  if v_receipt is not null then return (v_receipt->>'revision')::bigint; end if;
  select * into v_item from kebab_private.multiplayer_checklist_items
    where id = p_item_id and entry_id = p_entry_id;
  if not found or v_item.revision <> p_expected_revision then
    raise exception 'Checklist item changed' using errcode = 'PT409';
  end if;
  if v_item.checked is distinct from p_checked then
    v_lines := string_to_array(v_entry.content, chr(10));
    v_line := v_lines[v_item.line_index + 1];
    v_indent := length(v_line) - length(ltrim(v_line, ' ' || chr(9)));
    v_lines[v_item.line_index + 1] := left(v_line, v_indent)
      || case when p_checked then '- [x] ' else '- [ ] ' end || substring(v_line from v_indent + 7);
    update public.entries set content = array_to_string(v_lines, chr(10)),
        revision = revision + 1, updated_at = now(), mutation_id = p_mutation_id
      where id = p_entry_id returning revision into v_entry.revision;
  end if;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'set_checklist_item', v_hash,
    jsonb_build_object('revision', v_entry.revision));
  return v_entry.revision;
end;
$$;

create or replace function kebab_private.multiplayer_identity(p_user_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when p_user_id is not null then jsonb_build_object(
    'name', kebab_private.multiplayer_label_for(p_user_id),
    'avatar_path', (
      select p.avatar_url from public.profiles p
      join auth.users u on u.id = p.id and u.deleted_at is null
      where p.id = p_user_id and not exists (
        select 1 from public.multiplayer_account_retirements r where r.user_id = p.id
      ) and p.avatar_url ~ ('^' || lower(p_user_id::text) || '/avatar-[a-f0-9-]{36}[.]jpg$')
    )
  ) end;
$$;

create or replace function public.multiplayer_entry_identity(p_entry_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'author', kebab_private.multiplayer_identity(e.user_id),
    'sharer', case when e.parent_id is null and e.user_id <> auth.uid()
      then kebab_private.multiplayer_identity(member.invited_by) end
  )
  from public.entries e
  left join public.multiplayer_share_members member
    on member.context_id = e.share_context_id and member.user_id = auth.uid()
  where e.id = p_entry_id and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid());
$$;

create or replace function public.multiplayer_activity_with_identity()
returns table(id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz, actor jsonb)
language sql stable security definer set search_path = '' as $$
  select row.id, row.kind, row.entry_id, row.created_at, row.read_at,
    case when row.entry_id is not null then kebab_private.multiplayer_identity(event.actor_id) end
  from public.multiplayer_activity_inbox() row
  join public.multiplayer_notifications notification on notification.id = row.id
  join public.multiplayer_activity_events event on event.id = notification.event_id
  where public.multiplayer_account_active()
  order by row.created_at desc, row.id desc;
$$;

-- Permit only the current dedicated avatar object, and only when its owner
-- is attributable in a readable entry or the viewer's visible activity.
create or replace function public.multiplayer_can_read_avatar(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.multiplayer_account_active() and exists (
    select 1 from public.profiles p
    join auth.users u on u.id = p.id and u.deleted_at is null
    where p.avatar_url = p_path and p_path ~ ('^' || lower(p.id::text) || '/avatar-[a-f0-9-]{36}[.]jpg$')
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

do $$
begin
  create policy multiplayer_current_profile_avatar on storage.objects
    for select to authenticated using (
      bucket_id = 'entry-images' and public.multiplayer_can_read_avatar(name)
    );
exception when duplicate_object then null;
end;
$$;

create or replace function public.multiplayer_has_entry_link(p_entry_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.multiplayer_account_active() and exists (
    select 1 from public.entries e join kebab_private.multiplayer_copy_links link on link.entry_id = e.id
    where e.id = p_entry_id and e.user_id = auth.uid() and e.deleted_at is null and link.revoked_at is null
      and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid())
  );
$$;

revoke all on function kebab_private.multiplayer_checklist_lines(text),
  kebab_private.multiplayer_reconcile_checklist(), kebab_private.multiplayer_identity(uuid)
from public, anon, authenticated;
revoke all on function public.multiplayer_checklist_state(uuid),
  public.multiplayer_set_checklist_item(uuid,uuid,bigint,boolean,uuid),
  public.multiplayer_entry_identity(uuid), public.multiplayer_activity_with_identity(),
  public.multiplayer_can_read_avatar(text), public.multiplayer_has_entry_link(uuid)
from public, anon, authenticated;
grant execute on function public.multiplayer_checklist_state(uuid),
  public.multiplayer_set_checklist_item(uuid,uuid,bigint,boolean,uuid),
  public.multiplayer_entry_identity(uuid), public.multiplayer_activity_with_identity(),
  public.multiplayer_can_read_avatar(text), public.multiplayer_has_entry_link(uuid)
to authenticated;

notify pgrst, 'reload schema';
commit;
