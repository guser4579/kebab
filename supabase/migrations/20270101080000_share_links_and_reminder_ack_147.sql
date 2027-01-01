begin;

-- A web preview is display metadata owned by the source entry. It is not a
-- Storage object, a signed URL or a reference granting access to another entry.
create table if not exists kebab_private.shared_link_previews_147 (
  entry_id uuid not null references public.entries(id) on delete cascade,
  position integer not null check (position between 0 and 11),
  payload jsonb not null,
  primary key (entry_id, position)
);
alter table kebab_private.shared_link_previews_147 enable row level security;
revoke all on kebab_private.shared_link_previews_147 from public, anon, authenticated;

create or replace function kebab_private.safe_shared_web_url_147(p_url text)
returns text language sql immutable set search_path = '' as $$
  select case when length(p_url) between 1 and 4096
    and p_url ~* '^https?://([a-z0-9][a-z0-9.-]*|\[[0-9a-f:]+\])(:[0-9]{1,5})?([/?#][^[:space:][:cntrl:]\\]*)?$'
    and p_url !~* '^https?://([^/?#]+[.])?(supabase[.]co|supabase[.]in|kebab[.]example)([.:/?#]|$)'
    and p_url !~* '^https?://guser4579[.]github[.]io(:[0-9]{1,5})?/kebab/?([?#]|$)'
    and p_url !~* '(storage(/|%2f)v1|(^|[/=%])(entry-files|entry-images|multiplayer-entry-files|link-preview-images)(/|%2f|$))'
    and not kebab_private.multiplayer_has_legacy_media_reference(p_url)
  then p_url end;
$$;

create or replace function kebab_private.shared_web_preview_147(p_item jsonb)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare
  destination text := kebab_private.safe_shared_web_url_147(p_item->>'url');
  source jsonb := p_item->'source';
begin
  if destination is null or jsonb_typeof(p_item->'url') is distinct from 'string'
     or p_item->>'type' is distinct from 'link' or p_item->>'file' is not null then
    raise exception 'Unsupported shared web reference' using errcode = 'K1181';
  end if;

  -- Keep known public source enrichment when it contains no protected URLs.
  -- The generic preview remains usable when older or unfamiliar enrichment
  -- cannot be carried across the sharing boundary.
  if jsonb_typeof(source) is distinct from 'object'
     or source->>'kind' is distinct from 'x_post'
     or coalesce(source->>'status', '') not in ('resolved', 'unavailable')
     or destination !~* '^https?://(www[.]|mobile[.])?(x[.]com|twitter[.]com)/'
     or octet_length(source::text) > 20000
     or kebab_private.multiplayer_has_legacy_media_reference(source::text)
     or source::text ~* '(storage(/|%2f)v1|supabase[.](co|in)|kebab[.]example|getkebab[.]app)'
     or exists (
       select 1 from jsonb_path_query(source, '$.**.url') as urls(value)
       where value <> 'null'::jsonb and kebab_private.safe_shared_web_url_147(value #>> '{}') is null
     ) or exists (
       select 1 from jsonb_path_query(source, '$.**.profile_image_url') as urls(value)
       where value <> 'null'::jsonb and kebab_private.safe_shared_web_url_147(value #>> '{}') is null
     ) or exists (
       select 1 from jsonb_path_query(source, '$.**.preview_image_url') as urls(value)
       where value <> 'null'::jsonb and kebab_private.safe_shared_web_url_147(value #>> '{}') is null
     ) then
    source := null;
  end if;
  if source->>'status' = 'resolved' and (
    jsonb_typeof(source #> '{x_post,post_id}') is distinct from 'string'
    or jsonb_typeof(source #> '{x_post,url}') is distinct from 'string'
    or jsonb_typeof(source #> '{x_post,text}') is distinct from 'string'
    or jsonb_typeof(source #> '{x_post,author,id}') is distinct from 'string'
    or jsonb_typeof(source #> '{x_post,author,name}') is distinct from 'string'
    or jsonb_typeof(source #> '{x_post,author,username}') is distinct from 'string'
    or jsonb_typeof(source #> '{x_post,media}') is distinct from 'array'
  ) then
    source := null;
  end if;

  return jsonb_strip_nulls(jsonb_build_object(
    'type', 'link',
    'url', destination,
    'title', case when jsonb_typeof(p_item->'title') = 'string'
      and not kebab_private.multiplayer_has_legacy_media_reference(p_item->>'title')
      then left(p_item->>'title', 1024) end,
    'image_url', kebab_private.safe_shared_web_url_147(p_item->>'image_url'),
    'favicon_url', kebab_private.safe_shared_web_url_147(p_item->>'favicon_url'),
    'source', source
  ));
end;
$$;
revoke all on function kebab_private.safe_shared_web_url_147(text),
  kebab_private.shared_web_preview_147(jsonb) from public, anon, authenticated;

create or replace function public.kebab_editor_media_107(p_entry_id uuid)
returns jsonb
language sql stable security definer set search_path = '' as $$
  select (
    select jsonb_agg(asset.payload order by asset.position)
    from (
      select m.payload, m.position from kebab_private.editor_media_107 m
      where m.entry_id = e.id and m.removed_at is null
      union all
      select l.payload, l.position from kebab_private.shared_link_previews_147 l
      where l.entry_id = e.id
    ) asset
  )
  from public.entries e
  where e.id = p_entry_id and e.share_context_id is not null and e.deleted_at is null
    and not e.is_content_hidden and kebab_private.multiplayer_can_read_entry_as(e.id, auth.uid());
$$;
revoke all on function public.kebab_editor_media_107(uuid) from public, anon;
grant execute on function public.kebab_editor_media_107(uuid) to authenticated;

create or replace function kebab_private.purge_shared_link_previews_147()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from kebab_private.shared_link_previews_147 where entry_id = new.id;
  return new;
end;
$$;
revoke all on function kebab_private.purge_shared_link_previews_147() from public, anon, authenticated;
create or replace trigger shared_link_previews_deleted_147 after update of deleted_at on public.entries
for each row when (old.deleted_at is null and new.deleted_at is not null)
execute function kebab_private.purge_shared_link_previews_147();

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
      if v_item->>'type' is distinct from 'link' then
        raise exception 'This attachment format cannot be shared' using errcode = 'K1181';
      end if;
      if v_match is null then
        insert into kebab_private.shared_link_previews_147(entry_id, position, payload)
        values (v_row.id, v_position, kebab_private.shared_web_preview_147(v_item))
        on conflict (entry_id, position) do update set payload = excluded.payload;
        continue;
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
  if not v_private then
    delete from kebab_private.shared_link_previews_147 where entry_id = p_entry.id;
  end if;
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
    if not v_private and v_item->>'type' = 'link' then
      insert into kebab_private.shared_link_previews_147(entry_id, position, payload)
      values (p_entry.id, v_number, kebab_private.shared_web_preview_147(v_item));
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

create or replace function kebab_private.multiplayer_invitation_teaser_114(p_root_id uuid, p_owner_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'inviter', kebab_private.multiplayer_label_for(p_owner_id),
    'avatar_path', kebab_private.multiplayer_identity(p_owner_id)->>'avatar_path',
    'teaser', left(clean.body, 280) || case when length(clean.body) > 280 then '…' else '' end,
    'has_attachments', (case when jsonb_typeof(e.attachments) = 'array'
      then jsonb_array_length(e.attachments) > 0 else false end) or exists (
        select 1 from public.multiplayer_attachments a where a.entry_id = e.id and a.deleted_at is null
    ) or exists (
      select 1 from kebab_private.editor_media_107 m where m.entry_id = e.id and m.removed_at is null
    ) or exists (
      select 1 from kebab_private.shared_link_previews_147 l where l.entry_id = e.id
    )
  )
  from public.entries e
  cross join lateral (
    select btrim(regexp_replace(regexp_replace(e.content,
      '([[:alpha:]][[:alnum:]+.-]*://|www[.])[^[:space:]]+', '[link]', 'gi'),
      '[[:space:][:cntrl:]]+', ' ', 'g')) as body
  ) clean
  where e.id = p_root_id and e.deleted_at is null and not e.is_content_hidden;
$$;

-- Schedule identities use PostgreSQL's full microsecond precision. A stale
-- request can acknowledge its own retained receipt, never a newer schedule.
create or replace function public.acknowledge_entry_reminder_147(
  p_entry_id uuid, p_schedule_created_at timestamptz, p_fire_at timestamptz,
  p_dismiss_note boolean, p_expected_user uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  viewer uuid := auth.uid();
  matched boolean := false;
  receipt uuid;
begin
  if viewer is null or viewer is distinct from p_expected_user
     or not kebab_private.activity_target_allowed_127(p_entry_id, viewer) then
    raise exception 'Reminder is no longer available' using errcode = 'PT404';
  end if;
  if p_fire_at is null or p_schedule_created_at is null or p_fire_at > now() then
    return jsonb_build_object('applied', false);
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_entry_id::text, 127));
  update public.entry_reminders r
    set acknowledged_at = coalesce(r.acknowledged_at, now()),
        note_dismissed_at = coalesce(r.note_dismissed_at, case when p_dismiss_note then now() end)
    where r.entry_id = p_entry_id and r.user_id = viewer
      and r.created_at = p_schedule_created_at and r.fire_at = p_fire_at;
  matched := found;
  update kebab_private.additional_entry_reminders_127 r
    set acknowledged_at = coalesce(r.acknowledged_at, now()),
        note_dismissed_at = coalesce(r.note_dismissed_at, case when p_dismiss_note then now() end)
    where r.entry_id = p_entry_id and r.user_id = viewer
      and r.created_at = p_schedule_created_at and r.fire_at = p_fire_at;
  matched := found or matched;
  update kebab_private.activity_receipts_127 n set read_at = coalesce(n.read_at, now())
    where n.entry_id = p_entry_id and n.user_id = viewer and n.fire_at = p_fire_at
      and n.reminder_created_at = p_schedule_created_at
      and n.fire_at > kebab_private.reminder_activity_cutover_128()
    returning n.id into receipt;
  return jsonb_build_object('applied', matched or receipt is not null, 'receipt_id', receipt);
end;
$$;
revoke all on function public.acknowledge_entry_reminder_147(uuid,timestamptz,timestamptz,boolean,uuid)
  from public, anon, authenticated;
grant execute on function public.acknowledge_entry_reminder_147(uuid,timestamptz,timestamptz,boolean,uuid)
  to authenticated;

-- Retried schedule writes from any client cannot clear a completed state
-- for the same occurrence. A reschedule retains its independent lifecycle.
create or replace function kebab_private.keep_reminder_acknowledgement_147()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.user_id = old.user_id and new.entry_id = old.entry_id
     and new.created_at = old.created_at and new.fire_at = old.fire_at then
    new.acknowledged_at := coalesce(old.acknowledged_at, new.acknowledged_at);
    new.note_dismissed_at := coalesce(old.note_dismissed_at, new.note_dismissed_at);
  end if;
  return new;
end;
$$;
revoke all on function kebab_private.keep_reminder_acknowledgement_147() from public, anon, authenticated;
create or replace trigger keep_reminder_acknowledgement_147 before update on public.entry_reminders
for each row execute function kebab_private.keep_reminder_acknowledgement_147();
create or replace trigger keep_reminder_acknowledgement_147 before update on kebab_private.additional_entry_reminders_127
for each row execute function kebab_private.keep_reminder_acknowledgement_147();

commit;
