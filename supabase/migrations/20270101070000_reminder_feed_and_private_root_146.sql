begin;
set local lock_timeout = '5s';

-- Due is an immutable occurrence instant. Reuse the existing receipt that
-- survives rescheduling or clearing, and include currently due schedules
-- before Activity Center materializes their receipts. This read has no
-- notification effects and exposes no notes or other viewers' schedules.
create or replace function public.viewer_reminder_feed_order_146()
returns table(entry_id uuid, due_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  with due as (
    select reminder.entry_id, reminder.fire_at
    from kebab_private.reminders_for_viewer_127(auth.uid()) reminder
    where reminder.fire_at <= now()
    union all
    select receipt.entry_id, receipt.fire_at
    from kebab_private.activity_receipts_127 receipt
    where receipt.user_id = auth.uid() and receipt.fire_at <= now()
  )
  select due.entry_id, max(due.fire_at)
  from due
  join public.entries e on e.id = due.entry_id
  where e.parent_id is null and not e.is_content_hidden
    and kebab_private.activity_target_allowed_127(e.id, auth.uid())
  group by due.entry_id;
$$;
revoke all on function public.viewer_reminder_feed_order_146() from public, anon;
grant execute on function public.viewer_reminder_feed_order_146() to authenticated;

-- Keep 130 and its cursor contract for previously installed clients.
create or replace function public.multiplayer_feed_page_146(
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
      activity.feed_order_at, activity.meaningful_activity_at,
      reminder.due_at as reminder_resurfaced_at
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
    left join lateral (
      select event.created_at
      from public.multiplayer_activity_events event
      where event.context_id = e.share_context_id and event.kind in ('member_joined', 'invite_accepted')
      order by event.created_at desc, event.id desc
      limit 1
    ) joined on true
    left join public.viewer_reminder_feed_order_146() reminder
      on reminder.entry_id = e.id
    cross join lateral (
      select greatest(e.created_at, e.last_resurfaced_at, viewer.resurfaced_at, reply.created_at, joined.created_at, reminder.due_at)
          as feed_order_at,
        case when joined.created_at is not null
              or (reply.created_at is not null and public.multiplayer_feed_has_participation_136(e.share_context_id))
          then greatest(joined.created_at, reply.created_at) end as meaningful_activity_at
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
    p.deleted_at, p.deleted_by, p.feed_order_at, p.meaningful_activity_at, p.reminder_resurfaced_at
  from page p
  left join public.collections parent on parent.id = p.collection_parent_id

  ) projected
  join public.multiplayer_entries_102 entry on entry.id = projected.id
  order by projected.feed_order_at desc, projected.id desc;
$$;


revoke all on function public.multiplayer_feed_page_146(integer,timestamptz,uuid) from public, anon;
grant execute on function public.multiplayer_feed_page_146(integer,timestamptz,uuid) to authenticated;

-- Lock the root before classifying it. A concurrent child FK check either
-- precedes this decision or fails after a physical deletion. Blind retries
-- use the existing mutation receipt, scoped to the actor and exact root.
create or replace function public.delete_private_root_146(p_entry_id uuid, p_mutation_id uuid)
returns text
language plpgsql volatile security definer set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  entry public.entries%rowtype;
  operation text := 'delete_private_root_146';
  fingerprint bytea := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('entry_id', p_entry_id));
  receipt jsonb;
  disposition text;
begin
  if actor is null or p_mutation_id is null or p_entry_id is null then
    raise exception 'Deletion requires an authorized author and request' using errcode = '42501';
  end if;
  receipt := kebab_private.multiplayer_replay(actor, p_mutation_id, operation, fingerprint);
  if receipt is not null then return receipt->>'disposition'; end if;

  select * into entry from public.entries
  where id = p_entry_id and user_id = actor and parent_id is null and share_context_id is null
  for update;
  if not found then
    receipt := kebab_private.multiplayer_replay(actor, p_mutation_id, operation, fingerprint);
    if receipt is not null then return receipt->>'disposition'; end if;
    raise exception 'Private root unavailable' using errcode = '42501';
  end if;

  if entry.deleted_at is not null then
    disposition := 'tombstone';
  elsif exists (
    select 1 from public.entries child
    where child.parent_id is not null
      and (child.root_id = p_entry_id or child.parent_id = p_entry_id)
  ) then
    update public.entries set content = '', attachments = null,
      deleted_at = now(), deleted_by = actor, pinned_at = null,
      updated_at = now(), revision = entry.revision + 1
    where id = p_entry_id;
    delete from public.entry_reminders where entry_id = p_entry_id;
    delete from kebab_private.additional_entry_reminders_127 where entry_id = p_entry_id;
    delete from kebab_private.entry_reactions_127 where entry_id = p_entry_id;
    delete from kebab_private.activity_receipts_127 where entry_id = p_entry_id;
    disposition := 'tombstone';
  else
    delete from public.entries where id = p_entry_id;
    disposition := 'removed';
  end if;

  receipt := kebab_private.multiplayer_record(actor, p_mutation_id, operation, fingerprint,
    jsonb_build_object('disposition', disposition));
  return receipt->>'disposition';
end;
$$;
revoke all on function public.delete_private_root_146(uuid,uuid) from public, anon;
grant execute on function public.delete_private_root_146(uuid,uuid) to authenticated;

-- A private tombstone may keep its comments, but stale entry saves and
-- new comments must never revive or add data to the removed root.
create or replace function kebab_private.guard_private_root_tombstone_146()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and old.parent_id is null and old.share_context_id is null
     and old.deleted_at is not null then
    if new.content is distinct from old.content or new.attachments is distinct from old.attachments
       or new.deleted_at is distinct from old.deleted_at or new.deleted_by is distinct from old.deleted_by
       or new.user_id is distinct from old.user_id or new.share_context_id is distinct from old.share_context_id
       or new.parent_id is distinct from old.parent_id or new.root_id is distinct from old.root_id then
      raise exception 'Deleted entries are read-only' using errcode = '42501';
    end if;
  elsif tg_op = 'INSERT' and new.parent_id is not null and new.share_context_id is null then
    perform 1 from public.entries
    where id = coalesce(new.root_id, new.parent_id) and share_context_id is null
      and deleted_at is null and user_id = new.user_id
    for key share;
    if not found then
      raise exception 'The private entry is no longer available for comments' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function kebab_private.guard_private_root_tombstone_146() from public, anon, authenticated;
create or replace trigger guard_private_root_tombstone_146
  before insert or update on public.entries
  for each row execute function kebab_private.guard_private_root_tombstone_146();

notify pgrst, 'reload schema';
commit;
