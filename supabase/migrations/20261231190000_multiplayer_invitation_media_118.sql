begin;

-- Canonical editor uploads already live in the private entry-files bucket.
-- Bind their metadata to their original entry before the existing share RPC
-- assigns the context. No bytes, signatures, or grants move in this step.
create or replace function kebab_private.multiplayer_promote_media_118(
  p_entry_id uuid, p_owner uuid, p_item jsonb, p_position integer
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_item jsonb := p_item;
  v_file jsonb;
  v_reference text := p_item->>'url';
  v_path text;
  v_thumbnail text;
  v_extension text;
  v_uuid constant text := '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
begin
  if p_position not between 0 and 11 or jsonb_typeof(v_item) <> 'object' then
    raise exception 'This attachment needs to be reattached before sharing' using errcode = 'K1181';
  end if;
  v_path := case when v_item->>'type' = 'image' and left(v_reference, 7) = 'editor:'
                 then substr(v_reference, 8) else v_reference end;

  if v_item->>'type' = 'image' then
    if coalesce(left(v_reference, 7), '') <> 'editor:' or coalesce(v_path, '') !~ ('^' || p_owner || '/' || v_uuid || '-[0-3]\.jpg$')
       or v_item - array['type', 'url'] <> '{}'::jsonb then
      raise exception 'Invalid editor photo' using errcode = 'K1181';
    end if;
  elsif v_item->>'type' = 'file' then
    v_file := v_item->'file';
    v_extension := substring(v_path from '\.([a-z0-9]{1,24})$');
    v_thumbnail := v_file->>'thumb_url';
    if v_extension is null or v_path !~ ('^' || p_owner || '/' || v_uuid || '\.[a-z0-9]{1,24}$')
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
      raise exception 'Invalid editor file' using errcode = 'K1181';
    end if;
  else
    raise exception 'Unsupported editor attachment' using errcode = 'K1181';
  end if;

  if v_thumbnail is not null then v_thumbnail := substr(v_thumbnail, 8); end if;
  if not exists (
    select 1 from storage.objects o where o.bucket_id = 'entry-files' and o.name = v_path
      and o.owner_id = p_owner::text
  ) or (v_thumbnail is not null and not exists (
    select 1 from storage.objects o where o.bucket_id = 'entry-files' and o.name = v_thumbnail
      and o.owner_id = p_owner::text
  )) then
    raise exception 'Owned editor upload not found' using errcode = 'K1182';
  end if;

  -- A path bound to a different private or shared entry cannot become
  -- readable through this invitation. Exact path keys are globally unique.
  if exists (
    select 1 from public.entries e
    where e.id <> p_entry_id and e.user_id = p_owner and (
      e.attachments @> jsonb_build_array(jsonb_build_object('url', v_reference))
      or (v_thumbnail is not null and e.attachments @> jsonb_build_array(
        jsonb_build_object('file', jsonb_build_object('thumb_url', 'editor:' || v_thumbnail))
      ))
    )
  ) or exists (
    select 1 from kebab_private.editor_media_107 m
    where m.object_path = v_path or m.thumbnail_path = v_path
      or (v_thumbnail is not null and (m.object_path = v_thumbnail or m.thumbnail_path = v_thumbnail))
  ) then
    raise exception 'The media is bound to another entry' using errcode = 'K1182';
  end if;

  insert into kebab_private.editor_media_107(entry_id, object_path, thumbnail_path, position, payload)
    values (p_entry_id, v_path, v_thumbnail, p_position, v_item);
end;
$$;

revoke all on function kebab_private.multiplayer_promote_media_118(uuid,uuid,jsonb,integer)
  from public, anon, authenticated;

create or replace function kebab_private.multiplayer_normalize_references(p_root uuid, p_owner uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_row record;
  v_item jsonb;
  v_position integer;
  v_match text[];
  v_target uuid;
  v_content text;
  v_link_pattern constant text :=
    'https://kebab[.]example/entry/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})';
begin
  for v_row in
    select e.id, e.user_id, e.content, e.attachments, e.is_content_hidden
    from public.entries e
    where e.id = p_root or e.root_id = p_root
    for update
  loop
    if v_row.user_id <> p_owner then
      raise exception 'Only the owner can share this thread' using errcode = '42501';
    end if;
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
    for v_item, v_position in
      select value, (ordinality - 1)::integer from
        jsonb_array_elements(coalesce(nullif(v_row.attachments, 'null'::jsonb), '[]'::jsonb)) with ordinality
    loop
      if v_item->>'type' in ('image', 'file') then
        perform kebab_private.multiplayer_promote_media_118(v_row.id, p_owner, v_item, v_position);
        continue;
      end if;
      v_match := regexp_match(v_item->>'url', '^' || v_link_pattern || '$', 'i');
      if v_item->>'type' is distinct from 'link' or v_match is null then
        raise exception 'This attachment format cannot be shared' using errcode = 'K1181';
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

-- A full, actor-scoped retrieval corpus uses the same normalized media and
-- identity projection as the feed, without the feed's recency/scope limits.
create or replace function public.multiplayer_search_page_118(
  p_before_id uuid default null, p_limit integer default 250
) returns setof public.multiplayer_entries_102
language sql stable set search_path = '' as $$
  select e.*
  from public.multiplayer_entries_102 e
  where auth.uid() is not null
    and (p_before_id is null or e.id < p_before_id)
    and e.deleted_at is null and not e.is_content_hidden
    and (
      (e.share_context_id is null and e.user_id = auth.uid())
      or exists (
        select 1 from public.multiplayer_share_members m
        where m.context_id = e.share_context_id and m.user_id = auth.uid()
          and m.state = 'active' and m.hidden_at is null
      )
    )
    and (
      e.parent_id is null or exists (
        select 1 from public.entries root
        where root.id = e.root_id and root.deleted_at is null and not root.is_content_hidden
      )
    )
  order by e.id desc
  limit least(greatest(coalesce(p_limit, 250), 1), 250);
$$;

revoke all on function public.multiplayer_search_page_118(uuid,integer) from public, anon;
grant execute on function public.multiplayer_search_page_118(uuid,integer) to authenticated;

commit;
