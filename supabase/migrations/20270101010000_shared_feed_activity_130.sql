begin;
set local lock_timeout = '5s';

-- Existing reply events are the chronology source, including pre-upgrade
-- replies. Reading or removing a receipt never changes that chronology.
create index if not exists multiplayer_activity_reply_order_130
  on public.multiplayer_activity_events(context_id, created_at desc, id desc)
  where kind = 'reply_added';

create or replace function public.multiplayer_feed_page_130(
  p_limit integer default 75,
  p_before_order_at timestamptz default null,
  p_before_id uuid default null
)
returns setof jsonb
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
      activity.feed_order_at as feed_order_at
    from public.entries e
    left join public.multiplayer_viewer_resurfaces viewer
      on viewer.context_id = e.share_context_id and viewer.user_id = auth.uid()
    left join lateral (
      select collection.id, collection.name, collection.parent_id
      from public.collection_entries ce join public.collections collection on collection.id = ce.collection_id
      where ce.entry_id = e.id
      order by collection.id
      limit 1
    ) c on true
    left join lateral (
      select event.created_at
      from public.multiplayer_activity_events event
      where event.context_id = e.share_context_id and event.kind = 'reply_added'
      order by event.created_at desc, event.id desc
      limit 1
    ) reply on true
    cross join lateral (
      select greatest(e.created_at, e.last_resurfaced_at, viewer.resurfaced_at, reply.created_at) as feed_order_at
    ) activity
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
        or (activity.feed_order_at, e.id)
             < (p_before_order_at, p_before_id)
      )
    order by activity.feed_order_at desc, e.id desc
    limit least(greatest(coalesce(p_limit, 75), 1), 200)
  )
  select to_jsonb(projected) || jsonb_build_object(
    'identity', entry.identity, 'viewer_resurface_count', entry.viewer_resurface_count,
    'editor_media', entry.editor_media
  )
  from (
  select
    p.id, p.user_id, p.parent_id, p.root_id, p.depth,
    case when p.deleted_at is null then p.content else '' end as content,
    p.created_at, p.pinned_at, p.is_content_hidden,
    (
      select count(*) from public.entries ch
      where ch.root_id = p.id
        and ch.parent_id is not null
        and public.multiplayer_can_read_entry(ch.id)
    ) as comment_count,
    p.resurface_count, p.fire_count,
    case when p.deleted_at is null then p.attachments else null end as attachments,
    p.collection_id, p.collection_name, p.collection_parent_id,
    parent.name as collection_parent_name, p.share_context_id, p.revision, p.updated_at,
    p.deleted_at, p.deleted_by, p.feed_order_at
  from page p
  left join public.collections parent on parent.id = p.collection_parent_id

  ) projected
  join public.multiplayer_entries_102 entry on entry.id = projected.id
  order by projected.feed_order_at desc, projected.id desc;
$$;

create or replace function kebab_private.feed_reply_visible_130(p_entry uuid, p_context uuid, p_viewer uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.entries reply
    join public.entries root on root.id = reply.root_id and root.share_context_id = p_context
    join public.multiplayer_share_members member
      on member.context_id = p_context and member.user_id = p_viewer
    where reply.id = p_entry and reply.share_context_id = p_context
      and reply.deleted_at is null and root.deleted_at is null
      and member.state = 'active' and member.hidden_at is null
      and kebab_private.activity_target_allowed_127(reply.id, p_viewer)
  );
$$;
revoke all on function kebab_private.feed_reply_visible_130(uuid,uuid,uuid) from public, anon, authenticated;

-- Each row is the existing notification receipt, including across inbox
-- pages. Return one aggregate so PostgREST does not silently truncate it.
create or replace function public.multiplayer_activity_reply_receipts_130()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('root_id', reply.root_id,
    'notification_id', n.id, 'entry_id', reply.id)), '[]'::jsonb)
  from public.multiplayer_notifications n
  join public.multiplayer_activity_events a on a.id = n.event_id and a.kind = 'reply_added'
  join public.entries reply on reply.id = a.entry_id
  where n.user_id = (select auth.uid()) and n.read_at is null and n.dismissed_at is null
    and (n.snoozed_until is null or n.snoozed_until <= now())
    and kebab_private.feed_reply_visible_130(reply.id, a.context_id, n.user_id);
$$;

create or replace function public.multiplayer_activity_page_127(p_before_id uuid default null)
returns table(
  id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz,
  actor jsonb, root_id uuid, root_label text, request_id uuid,
  dismissed_at timestamptz, snoozed_until timestamptz, emoji text, reminder_note text, is_reply boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  perform kebab_private.record_due_reminders_127(viewer);
  return query
  with cursor_row as (
    select n.id,n.created_at from public.multiplayer_notifications n where n.user_id = viewer and n.id = p_before_id
    union all select a.id,a.created_at from kebab_private.activity_receipts_127 a where a.user_id = viewer and a.id = p_before_id
  ),
  receipt as materialized (
    select n.id,n.created_at,n.read_at,n.dismissed_at,n.snoozed_until,
      a.kind,a.actor_id,a.access_request_id,c.root_entry_id,a.entry_id as target_id,
      null::uuid as reaction_id,null::text as note,false as modern
    from public.multiplayer_notifications n
    join public.multiplayer_activity_events a on a.id = n.event_id
    join public.multiplayer_share_contexts c on c.id = a.context_id
    where n.user_id = viewer and public.multiplayer_is_active_member(a.context_id)
      and (a.kind <> 'reply_added' or kebab_private.feed_reply_visible_130(a.entry_id, a.context_id, viewer))
      and (p_before_id is null or (n.created_at,n.id) < (select c.created_at,c.id from cursor_row c))
    union all
    select n.id,n.created_at,n.read_at,n.dismissed_at,n.snoozed_until,
      case when n.reaction_id is null then 'reminder_due' else 'reaction_added' end,
      null::uuid,null::uuid,null::uuid,n.entry_id,n.reaction_id,n.note,true
    from kebab_private.activity_receipts_127 n where n.user_id = viewer
      and (n.fire_at is null or n.fire_at > kebab_private.reminder_activity_cutover_128())
      and kebab_private.activity_receipt_visible_127(n.entry_id,n.reaction_id,viewer)
      and (p_before_id is null or (n.created_at,n.id) < (select c.created_at,c.id from cursor_row c))
    order by 2 desc,1 desc limit 50
  )
  select p.id,p.kind,subject.id,p.created_at,p.read_at,
    case when subject.id is not null then kebab_private.multiplayer_identity(coalesce(r.user_id,p.actor_id)) end,
    root.id,
    case when preview.id is not null and not coalesce(preview.is_content_hidden,false)
      then nullif(left(btrim(regexp_replace(split_part(preview.content,chr(10),1),
        '(https?://|kebab-multiplayer://)[^[:space:]]+','[Link]','gi')),90),'') end,
    p.access_request_id,p.dismissed_at,p.snoozed_until,r.emoji,p.note,subject.parent_id is not null
  from receipt p
  left join kebab_private.entry_reactions_127 r on r.id = p.reaction_id
  left join public.entries subject on subject.id = p.target_id and subject.deleted_at is null
    and public.multiplayer_can_read_entry(subject.id)
  left join public.entries root on root.id = coalesce(p.root_entry_id,subject.root_id,subject.id)
    and root.deleted_at is null and public.multiplayer_can_read_entry(root.id)
    and p.kind not in ('access_requested','access_request_denied')
  left join public.entries preview on preview.id = case when p.modern then subject.id else root.id end
  order by p.created_at desc,p.id desc;
end;
$$;

create or replace function public.multiplayer_activity_has_unread_127()
returns boolean language plpgsql volatile security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  perform kebab_private.record_due_reminders_127(viewer);
  return exists (
    select 1 from public.multiplayer_notifications n
    join public.multiplayer_activity_events a on a.id = n.event_id
    where n.user_id = viewer and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
      and public.multiplayer_is_active_member(a.context_id)
      and (a.kind <> 'reply_added' or kebab_private.feed_reply_visible_130(a.entry_id, a.context_id, viewer))
  ) or exists (select 1 from public.multiplayer_entry_link_requests())
    or exists (select 1 from public.multiplayer_incoming_access_requests())
    or exists (
    select 1 from kebab_private.activity_receipts_127 n
    where n.user_id = viewer and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
      and (n.fire_at is null or n.fire_at > kebab_private.reminder_activity_cutover_128())
      and kebab_private.activity_receipt_visible_127(n.entry_id,n.reaction_id,viewer)
  );
end;
$$;


-- Only an authorized viewer of a live standalone root can request the roster.
-- A person's own hide preference is private and does not remove membership.
create or replace function public.multiplayer_entry_people_130(p_entry_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_agg(person.identity order by (member.user_id = root.user_id) desc,
    lower(person.identity->>'name'), member.user_id)
  from public.entries root
  join public.multiplayer_share_members viewer on viewer.context_id = root.share_context_id
  join public.multiplayer_share_members member on member.context_id = root.share_context_id
  cross join lateral (
    select kebab_private.multiplayer_identity(member.user_id) as identity
  ) person
  where root.id = p_entry_id and root.parent_id is null and root.deleted_at is null
    and viewer.user_id = (select auth.uid()) and viewer.state = 'active' and viewer.hidden_at is null
    and member.state = 'active' and person.identity->>'person_id' is not null
    and public.multiplayer_is_active_member(root.share_context_id)
    and public.multiplayer_can_read_entry(root.id);
$$;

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
          select 1 from public.multiplayer_share_members viewer
          join public.multiplayer_share_contexts context on context.id = viewer.context_id
          join public.entries root on root.id = context.root_entry_id and root.deleted_at is null
          join public.multiplayer_share_members person on person.context_id = context.id
          where viewer.user_id = auth.uid() and viewer.state = 'active' and viewer.hidden_at is null
            and context.state = 'active' and person.state = 'active' and person.user_id = p.id
            and public.multiplayer_can_read_entry(root.id)
        )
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


-- Reuse the account channel for changes to a displayed roster and for
-- exact reply acknowledgements on another device. Signal payloads have no names.
alter table public.multiplayer_realtime_signals
  add column if not exists roster_only boolean not null default false,
  add column if not exists reply_receipt_only boolean not null default false;

create or replace function kebab_private.signal_shared_roster_130()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  context uuid := coalesce(new.context_id, old.context_id);
begin
  if tg_op = 'UPDATE' and new.state is not distinct from old.state then return null; end if;
  insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id, roster_only)
  select member.user_id, c.id, 'content_changed', c.root_entry_id, true
  from public.multiplayer_share_contexts c
  join public.multiplayer_share_members member on member.context_id = c.id
  where c.id = context and c.state = 'active' and member.state = 'active'
    and member.hidden_at is null;
  return null;
end;
$$;

create or replace function kebab_private.signal_reply_receipt_130()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.read_at is distinct from new.read_at then
    insert into public.multiplayer_realtime_signals(user_id, context_id, kind, reply_receipt_only)
    select new.user_id, event.context_id, 'activity', true
    from public.multiplayer_activity_events event
    where event.id = new.event_id and event.kind = 'reply_added'
      and kebab_private.feed_reply_visible_130(event.entry_id, event.context_id, new.user_id);
  end if;
  return null;
end;
$$;
revoke all on function kebab_private.signal_shared_roster_130(), kebab_private.signal_reply_receipt_130()
  from public, anon, authenticated;

create or replace trigger multiplayer_shared_roster_signal_130
  after insert or update of state or delete on public.multiplayer_share_members
  for each row execute function kebab_private.signal_shared_roster_130();
create or replace trigger multiplayer_reply_receipt_signal_130
  after update of read_at on public.multiplayer_notifications
  for each row execute function kebab_private.signal_reply_receipt_130();

revoke all on function public.multiplayer_feed_page_130(integer,timestamptz,uuid),
  public.multiplayer_activity_reply_receipts_130(), public.multiplayer_entry_people_130(uuid) from public, anon;
grant execute on function public.multiplayer_feed_page_130(integer,timestamptz,uuid),
  public.multiplayer_activity_reply_receipts_130(), public.multiplayer_entry_people_130(uuid) to authenticated;

notify pgrst, 'reload schema';
commit;
