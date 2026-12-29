begin;

-- Keep older clients and the existing multiplayer-media transfer contract
-- intact. Editor discussion media, including photos and thumbnails, uses
-- the existing private entry-files bucket. Legacy entry-images stays intact.
create table if not exists kebab_private.editor_media_107 (
  entry_id uuid not null references public.entries(id) on delete cascade,
  object_path text primary key,
  thumbnail_path text,
  position integer not null check (position >= 0 and position < 12),
  payload jsonb not null,
  removed_at timestamptz
);

create index if not exists editor_media_107_active_entry
  on kebab_private.editor_media_107(entry_id, position) where removed_at is null;
create index if not exists editor_media_107_active_thumbnail
  on kebab_private.editor_media_107(thumbnail_path) where removed_at is null and thumbnail_path is not null;
alter table kebab_private.editor_media_107 enable row level security;
revoke all on kebab_private.editor_media_107 from public, anon, authenticated;

create or replace function kebab_private.editor_can_read_object_107(p_path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null
    and exists (
      select 1
      from kebab_private.editor_media_107 m
      join public.entries e on e.id = m.entry_id
      where m.removed_at is null
        and (m.object_path = p_path or m.thumbnail_path = p_path)
        and e.share_context_id is not null and e.deleted_at is null and not e.is_content_hidden
        and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid())
    );
$$;
revoke all on function kebab_private.editor_can_read_object_107(text) from public, anon;
grant execute on function kebab_private.editor_can_read_object_107(text) to authenticated;

do $$
begin
  if not exists (select 1 from storage.buckets where id = 'entry-files' and not public) then
    raise exception 'Editor media requires private Storage buckets';
  end if;
  if not exists (
    select 1 from pg_catalog.pg_policies where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'kebab_editor_shared_media_107'
  ) then
    create policy kebab_editor_shared_media_107 on storage.objects for select to authenticated
      using (bucket_id = 'entry-files' and kebab_private.editor_can_read_object_107(name));
  end if;
end;
$$;

create or replace function public.kebab_editor_media_107(p_entry_id uuid)
returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_agg(m.payload order by m.position)
  from kebab_private.editor_media_107 m
  join public.entries e on e.id = m.entry_id
  where m.entry_id = p_entry_id and m.removed_at is null
    and e.share_context_id is not null and e.deleted_at is null and not e.is_content_hidden
    and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid());
$$;
revoke all on function public.kebab_editor_media_107(uuid) from public, anon;
grant execute on function public.kebab_editor_media_107(uuid) to authenticated;

-- Validate caller-owned uploads and bind new images to the write UUID.
-- An unchanged private attachment may use the legacy representation.
-- A retained shared attachment must be an exact descriptor for this row.
create or replace function kebab_private.editor_apply_media_107(
  p_entry public.entries, p_actor uuid, p_write uuid, p_media jsonb
)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_item jsonb;
  v_file jsonb;
  v_reference text;
  v_path text;
  v_thumbnail text;
  v_seen text[] := '{}';
  v_number integer;
  v_extension text;
  v_uuid constant text := '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
  v_private boolean := p_entry.share_context_id is null;
begin
  for v_item, v_number in
    select value, (ordinality - 1)::integer from jsonb_array_elements(p_media) with ordinality
  loop
    v_reference := v_item->>'url';
    v_path := case when v_item->>'type' = 'image' and left(v_reference, 7) = 'editor:'
                   then substr(v_reference, 8) else v_reference end;
    if jsonb_typeof(v_item) <> 'object' or coalesce(length(v_path), 0) = 0 or v_path = any(v_seen) then
      raise exception 'Invalid or repeated editor attachment' using errcode = '22023';
    end if;
    v_seen := array_append(v_seen, v_path);

    if v_private and coalesce(p_entry.attachments @> jsonb_build_array(v_item), false) then
      continue;
    end if;
    if not v_private then
      update kebab_private.editor_media_107
      set position = v_number
      where entry_id = p_entry.id and object_path = v_path and payload = v_item and removed_at is null;
      if found then continue; end if;
    end if;

    v_thumbnail := null;
    if v_item->>'type' = 'image' then
      if left(v_reference, 7) <> 'editor:' or v_path !~ ('^' || p_actor || '/' || p_write || '-[0-3]\.jpg$')
         or v_item - array['type', 'url'] <> '{}'::jsonb then
        raise exception 'Invalid editor photo' using errcode = '22023';
      end if;
    elsif v_item->>'type' = 'file' then
      v_file := v_item->'file';
      v_extension := substring(v_path from '\.([a-z0-9]{1,24})$');
      v_thumbnail := v_file->>'thumb_url';
      if v_extension is null or v_path !~ ('^' || p_actor || '/' || v_uuid || '\.[a-z0-9]{1,24}$')
         or (v_file->>'path') is distinct from v_path
         or v_item - array['type', 'url', 'file'] <> '{}'::jsonb
         or v_file - array['path', 'name', 'mime', 'size', 'kind', 'thumb_url', 'duration', 'page_count'] <> '{}'::jsonb
         or coalesce(length(v_file->>'name'), 0) not between 1 and 512
         or coalesce(length(v_file->>'mime'), 0) not between 1 and 255
         or coalesce(v_file->>'kind', '') not in ('pdf', 'video', 'audio', 'file')
         or coalesce(jsonb_typeof(v_file->'size'), '') <> 'number'
         or (v_file->>'size') !~ '^[0-9]{1,8}$'
         or (v_file->>'size')::bigint not between 0 and 52428800
         or (v_thumbnail is not null and v_thumbnail <> 'editor:' || regexp_replace(v_path, '\.[a-z0-9]+$', '-thumb.jpg')) then
        raise exception 'Invalid editor file' using errcode = '22023';
      end if;
    else
      raise exception 'Unsupported editor attachment' using errcode = '22023';
    end if;

    if v_thumbnail is not null then v_thumbnail := substr(v_thumbnail, 8); end if;
    if not exists (
      select 1 from storage.objects o where o.bucket_id = 'entry-files' and o.name = v_path
        and o.owner_id = p_actor::text
    ) or (v_thumbnail is not null and not exists (
      select 1 from storage.objects o where o.bucket_id = 'entry-files' and o.name = v_thumbnail
        and o.owner_id = p_actor::text
    )) then
      raise exception 'Owned editor upload not found' using errcode = '42501';
    end if;

    -- An uploaded file ID is per draft. Never turn a file already belonging
    -- to somebody's private entry into a shared object by reusing its path.
    if exists (
      select 1 from public.entries e where e.user_id = p_actor and e.attachments @>
        jsonb_build_array(jsonb_build_object('url', v_reference))
    ) or exists (
      select 1 from kebab_private.editor_media_107 where object_path = v_path
    ) then
      raise exception 'Editor upload is already bound to an entry' using errcode = '23505';
    end if;

    if not v_private then
      insert into kebab_private.editor_media_107(entry_id, object_path, thumbnail_path, position, payload)
      values (p_entry.id, v_path, v_thumbnail, v_number, v_item);
    end if;
  end loop;

  if not v_private then
    update kebab_private.editor_media_107
    set removed_at = now()
    where entry_id = p_entry.id and removed_at is null and not (object_path = any(v_seen));
  end if;
end;
$$;
revoke all on function kebab_private.editor_apply_media_107(public.entries, uuid, uuid, jsonb)
  from public, anon, authenticated;

create or replace function public.multiplayer_append_reply_107(
  p_entry_id uuid, p_context_id uuid, p_parent_id uuid, p_content text, p_mutation_id uuid, p_attachments jsonb
)
returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_request bytea;
  v_replay jsonb;
  v_parent public.entries%rowtype;
  v_reply public.entries%rowtype;
  v_event uuid;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null or p_entry_id is null or p_content is null
     or jsonb_typeof(p_attachments) is distinct from 'array' then
    raise exception 'Reply and attachments are required' using errcode = '22023';
  end if;
  if jsonb_array_length(p_attachments) not between 1 and 12 or octet_length(p_attachments::text) > 32768 then
    raise exception 'Invalid reply attachments' using errcode = '22023';
  end if;

  select e.* into v_parent
  from public.entries e
  join public.multiplayer_share_contexts c on c.id = e.share_context_id
  join public.multiplayer_share_members member on member.context_id = c.id and member.user_id = v_actor
  where e.id = p_parent_id and c.id = p_context_id and e.deleted_at is null
    and c.state = 'active' and member.state = 'active'
    and kebab_private.multiplayer_can_read_entry_as(e.id, v_actor)
  for share of e, c, member;
  if not found then raise exception 'Active membership and a live parent are required' using errcode = '42501'; end if;

  perform pg_advisory_xact_lock(hashtextextended(v_actor::text || p_mutation_id::text, 107));
  v_request := kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
    'entry_id', p_entry_id, 'context_id', p_context_id, 'parent_id', p_parent_id,
    'content', p_content, 'attachments', p_attachments));
  v_replay := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'append_reply_107', v_request);
  if v_replay is not null then return (v_replay->>'entry_id')::uuid; end if;

  insert into public.entries(id, user_id, parent_id, root_id, depth, content, is_content_hidden,
    share_context_id, revision, updated_at, mutation_id)
  values (p_entry_id, v_actor, p_parent_id, v_parent.root_id, v_parent.depth + 1, p_content, false,
    p_context_id, 0, now(), p_mutation_id)
  returning * into v_reply;
  perform kebab_private.editor_apply_media_107(v_reply, v_actor, p_mutation_id, p_attachments);

  v_event := kebab_private.multiplayer_event(p_context_id, v_actor, 'reply_added', p_entry_id, null, p_mutation_id);
  insert into public.multiplayer_notifications(event_id, user_id)
  select v_event, user_id from public.multiplayer_share_members
  where context_id = p_context_id and state = 'active' and user_id <> v_actor
  on conflict (event_id, user_id) do nothing;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'append_reply_107',
    v_request, jsonb_build_object('entry_id', p_entry_id));
  return p_entry_id;
end;
$$;

create or replace function public.kebab_editor_update_107(
  p_entry_id uuid, p_expected_revision bigint, p_content text, p_mutation_id uuid, p_attachments jsonb
)
returns bigint
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_request bytea;
  v_replay jsonb;
  v_entry public.entries%rowtype;
  v_revision bigint;
begin
  if v_actor is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if p_mutation_id is null or p_expected_revision is null or p_content is null
     or jsonb_typeof(p_attachments) is distinct from 'array' then
    raise exception 'Invalid editor update' using errcode = '22023';
  end if;
  if jsonb_array_length(p_attachments) > 12 or octet_length(p_attachments::text) > 32768
     or (btrim(p_content) = '' and p_attachments = '[]'::jsonb) then
    raise exception 'Entry content or attachments are required' using errcode = '22023';
  end if;

  select * into v_entry from public.entries where id = p_entry_id for update;
  if not found or v_entry.user_id <> v_actor or v_entry.deleted_at is not null
     or not kebab_private.multiplayer_can_read_entry_as(p_entry_id, v_actor) then
    raise exception 'Only the active author can edit this entry' using errcode = '42501';
  end if;

  v_request := kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
    'entry_id', p_entry_id, 'revision', p_expected_revision, 'content', p_content, 'attachments', p_attachments));
  v_replay := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'editor_update_107', v_request);
  if v_replay is not null then return (v_replay->>'revision')::bigint; end if;
  if v_entry.share_context_id is not null and v_entry.revision <> p_expected_revision then
    raise exception 'Stale revision' using errcode = 'PT409';
  end if;

  perform kebab_private.editor_apply_media_107(v_entry, v_actor, p_mutation_id, p_attachments);
  update public.entries
  set content = p_content, revision = revision + 1, updated_at = now(), mutation_id = p_mutation_id,
      attachments = case when share_context_id is null and p_attachments <> '[]'::jsonb then p_attachments end
  where id = p_entry_id
  returning revision into v_revision;
  if v_entry.share_context_id is not null then
    perform kebab_private.multiplayer_event(v_entry.share_context_id, v_actor, 'entry_edited',
      p_entry_id, null, p_mutation_id);
  end if;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'editor_update_107',
    v_request, jsonb_build_object('revision', v_revision));
  return v_revision;
end;
$$;

revoke all on function public.multiplayer_append_reply_107(uuid, uuid, uuid, text, uuid, jsonb),
  public.kebab_editor_update_107(uuid, bigint, text, uuid, jsonb) from public, anon;
grant execute on function public.multiplayer_append_reply_107(uuid, uuid, uuid, text, uuid, jsonb),
  public.kebab_editor_update_107(uuid, bigint, text, uuid, jsonb) to authenticated;

-- Appending a column and JSON keys preserves the old view and RPC contracts.
create or replace view public.multiplayer_entries_102
with (security_invoker = true) as
select e.*, case when e.user_id = auth.uid() then e.resurface_count else 0 end
    + coalesce(viewer.resurface_count, 0) as viewer_resurface_count,
  case when e.share_context_id is not null then public.kebab_editor_media_107(e.id) end as editor_media
from public.multiplayer_entries_with_identity e
left join public.multiplayer_viewer_resurfaces viewer
  on e.parent_id is null and viewer.context_id = e.share_context_id and viewer.user_id = auth.uid();

create or replace function public.multiplayer_feed_page_102(
  p_limit integer default 75, p_before_order_at timestamptz default null, p_before_id uuid default null
)
returns setof jsonb language sql stable set search_path = '' as $$
  select to_jsonb(page) || jsonb_build_object(
    'identity', entry.identity, 'viewer_resurface_count', entry.viewer_resurface_count, 'editor_media', entry.editor_media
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
    'identity', entry.identity, 'viewer_resurface_count', entry.viewer_resurface_count, 'editor_media', entry.editor_media
  )
  from public.multiplayer_get_scoped_feed_page(
    p_collection_id, p_include_subs, p_limit, p_before_order_at, p_before_id
  ) with ordinality as page(row, position)
  join public.multiplayer_entries_102 entry on entry.id = (page.row->>'id')::uuid
  order by page.position;
$$;

notify pgrst, 'reload schema';
commit;
