begin;

-- Extend the authorized projections without changing the build 100 contracts.
create or replace function public.multiplayer_feed_page_with_identity(
  p_limit integer default 75, p_before_order_at timestamptz default null, p_before_id uuid default null
)
returns setof jsonb language sql stable set search_path = '' as $$
  select to_jsonb(page) || jsonb_build_object('identity', public.multiplayer_entry_identity(page.id))
  from public.multiplayer_get_feed_page(p_limit, p_before_order_at, p_before_id) page
  order by page.feed_order_at desc, page.id desc;
$$;

create or replace function public.multiplayer_scoped_page_with_identity(
  p_collection_id uuid, p_include_subs boolean, p_limit integer,
  p_before_order_at timestamptz default null, p_before_id uuid default null
)
returns setof jsonb language sql stable set search_path = '' as $$
  select page.row || jsonb_build_object('identity', public.multiplayer_entry_identity((page.row->>'id')::uuid))
  from public.multiplayer_get_scoped_feed_page(
    p_collection_id, p_include_subs, p_limit, p_before_order_at, p_before_id
  ) with ordinality as page(row, position)
  order by page.position;
$$;

-- Restrict this projection to the same fields the app's entry reader selects.
create or replace view public.multiplayer_entries_with_identity
with (security_invoker = true) as
select e.id, e.user_id, e.parent_id, e.root_id, e.depth, e.content, e.created_at,
  e.pinned_at, e.is_content_hidden, e.resurface_count, e.fire_count, e.attachments,
  e.share_context_id, e.revision, e.updated_at, e.deleted_at, e.deleted_by,
  e.mutation_id, public.multiplayer_entry_identity(e.id) as identity
from public.entries e;

-- Already loaded history rows need current labels too, even when the latest
-- page's window no longer includes them. Hidden entries have no projection.
create or replace function public.multiplayer_feed_visibility_with_identity(p_entry_ids uuid[])
returns table(id uuid, visible boolean, identity jsonb)
language sql stable set search_path = '' as $$
  select row.id, row.visible, case when row.visible then public.multiplayer_entry_identity(row.id) end
  from public.multiplayer_feed_visibility(p_entry_ids) row;
$$;

revoke all on public.multiplayer_entries_with_identity from public, anon;
grant select on public.multiplayer_entries_with_identity to authenticated;
revoke all on function public.multiplayer_feed_page_with_identity(integer,timestamptz,uuid),
  public.multiplayer_scoped_page_with_identity(uuid,boolean,integer,timestamptz,uuid),
  public.multiplayer_feed_visibility_with_identity(uuid[]) from public, anon;
grant execute on function public.multiplayer_feed_page_with_identity(integer,timestamptz,uuid),
  public.multiplayer_scoped_page_with_identity(uuid,boolean,integer,timestamptz,uuid),
  public.multiplayer_feed_visibility_with_identity(uuid[]) to authenticated;

commit;
