begin;

-- A legacy journal photo must first be copied to private Storage. Describe
-- only uploaded JPEGs owned by the actor and already referenced by this
-- private thread. Keep deterministic destination keys for lost responses.
create or replace function kebab_private.invitation_legacy_images_119(p_root uuid, p_actor uuid)
returns table(entry_id uuid, slot integer, source_key text, private_key text, is_thumbnail boolean, etag text, size_bytes text)
language sql stable security definer set search_path = '' as $$
  with candidates as (
    select e.id, (items.ordinality - 1)::integer as slot, items.value as item,
      case items.value->>'type'
        when 'image' then items.value->>'url'
        when 'file' then items.value #>> '{file,thumb_url}'
      end as reference
    from public.entries e
    cross join lateral jsonb_array_elements(coalesce(nullif(e.attachments, 'null'::jsonb), '[]'::jsonb))
      with ordinality as items(value, ordinality)
    where (e.id = p_root or e.root_id = p_root) and e.share_context_id is null
      and e.user_id = p_actor and e.deleted_at is null and not e.is_content_hidden
  ), paths as (
    select *, regexp_replace(split_part(split_part(reference, '?', 1), '#', 1),
      '^https://bjhyaqjimicxtgulvnrl[.]supabase[.]co/storage/v1/object/(public|authenticated)/entry-images/', '') as key
    from candidates
    where reference is not null and left(reference, 7) <> 'editor:' and slot between 0 and 11
  )
  select p.id, p.slot, o.name,
    case when p.item->>'type' = 'file' then regexp_replace(p.item->>'url', '[.][a-z0-9]+$', '-thumb.jpg')
         else p_actor || '/' || o.id || '-0.jpg' end,
    p.item->>'type' = 'file', o.metadata->>'eTag', o.metadata->>'size'
  from paths p
  join storage.objects o on o.bucket_id = 'entry-images' and o.name = p.key and o.owner_id = p_actor::text
  where p.key ~ ('^' || p_actor || '/[a-zA-Z0-9][a-zA-Z0-9_.-]*[.]jpe?g$')
    and split_part(p.key, '/', 2) not like 'avatar-%'
    and o.metadata->>'mimetype' = 'image/jpeg'
    and o.metadata->>'eTag' is not null and o.metadata->>'size' is not null
    and ((p.item->>'type' = 'image' and p.item - array['type', 'url'] = '{}'::jsonb)
      or (p.item->>'type' = 'file'
        and p.item->>'url' ~ ('^' || p_actor || '/[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}[.][a-z0-9]{1,24}$')
        and p.key = regexp_replace(p.item->>'url', '[.][a-z0-9]+$', '-thumb.jpg')));
$$;
revoke all on function kebab_private.invitation_legacy_images_119(uuid,uuid) from public, anon, authenticated;

create or replace function public.multiplayer_invitation_image_copies_119(p_entry_id uuid)
returns table(source_key text, private_key text) language plpgsql stable security definer set search_path = '' as $$
declare actor uuid := auth.uid();
begin
  if not kebab_private.multiplayer_invitation_actor_114() or not exists (
    select 1 from public.entries e where e.id = p_entry_id and e.user_id = actor
      and e.parent_id is null and e.deleted_at is null and not e.is_content_hidden
  ) then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;
  return query
    select distinct m.source_key, m.private_key
    from kebab_private.invitation_legacy_images_119(p_entry_id, actor) m
    order by m.source_key, m.private_key;
end;
$$;

-- Validate copies again under the current row locks and normalize in the
-- same transaction as invitation creation. Any validation failure rolls
-- back the reference changes. Old clients keep their existing RPCs.
create or replace function public.multiplayer_create_invitation_media_119(
  p_entry_id uuid, p_opaque_token text, p_mutation_id uuid
) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  context_id uuid;
  media record;
  item_path text[];
begin
  if not kebab_private.multiplayer_invitation_actor_114() then
    raise exception 'Sign in required' using errcode = '28000';
  end if;
  select e.share_context_id into context_id from public.entries e
  where e.id = p_entry_id and e.user_id = actor and e.parent_id is null
    and e.deleted_at is null and not e.is_content_hidden for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;

  if context_id is null then
    perform e.id from public.entries e where e.root_id = p_entry_id and e.id <> p_entry_id
      order by e.id for update;
    for media in select * from kebab_private.invitation_legacy_images_119(p_entry_id, actor) loop
      if not exists (
        select 1 from storage.objects o
        where o.bucket_id = 'entry-files' and o.name = media.private_key and o.owner_id = actor::text
          and o.metadata->>'eTag' = media.etag and o.metadata->>'size' = media.size_bytes
          and o.metadata->>'mimetype' = 'image/jpeg'
      ) then raise exception 'Private photo copy unavailable' using errcode = 'K1182'; end if;

      item_path := case when media.is_thumbnail then array[media.slot::text, 'file', 'thumb_url']
                        else array[media.slot::text, 'url'] end;
      update public.entries set attachments = jsonb_set(attachments, item_path,
        to_jsonb('editor:' || media.private_key), false)
      where id = media.entry_id and user_id = actor and share_context_id is null;
    end loop;
  end if;

  return public.multiplayer_create_invitation_114(p_entry_id, p_opaque_token, p_mutation_id);
end;
$$;

revoke all on function public.multiplayer_invitation_image_copies_119(uuid),
  public.multiplayer_create_invitation_media_119(uuid,text,uuid) from public, anon, authenticated;
grant execute on function public.multiplayer_invitation_image_copies_119(uuid),
  public.multiplayer_create_invitation_media_119(uuid,text,uuid) to authenticated;

commit;
