begin;
set local lock_timeout = '5s';

create index if not exists multiplayer_activity_join_order_136
  on public.multiplayer_activity_events(context_id, created_at desc, id desc)
  where kind in ('member_joined', 'invite_accepted');

-- Older direct grants predate canonical join events. A context with a
-- participant record has had actual collaboration, even after a departure.
-- Only an active member can learn this aggregate. Member rows stay private.
create or replace function public.multiplayer_feed_has_participation_136(p_context uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.multiplayer_share_contexts context
    join public.multiplayer_share_members member on member.context_id = context.id
    where context.id = p_context and member.role <> 'creator'
      and kebab_private.multiplayer_is_active_member_as(context.id, auth.uid())
      and kebab_private.activity_target_allowed_127(context.root_entry_id, auth.uid())
  );
$$;
revoke all on function public.multiplayer_feed_has_participation_136(uuid) from public, anon;
grant execute on function public.multiplayer_feed_has_participation_136(uuid) to authenticated;

-- Keep the existing JSON RPC signature and cursor. Presentation uses its
-- own date, independent of creation, explicit resurfacing, or link events.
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
      activity.feed_order_at, activity.meaningful_activity_at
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
    cross join lateral (
      select greatest(e.created_at, e.last_resurfaced_at, viewer.resurfaced_at, reply.created_at, joined.created_at)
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
    p.deleted_at, p.deleted_by, p.feed_order_at, p.meaningful_activity_at
  from page p
  left join public.collections parent on parent.id = p.collection_parent_id

  ) projected
  join public.multiplayer_entries_102 entry on entry.id = projected.id
  order by projected.feed_order_at desc, projected.id desc;
$$;

notify pgrst, 'reload schema';
commit;
