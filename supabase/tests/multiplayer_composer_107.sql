-- Run with psql against the disposable loopback fixture. Rolls back every row.
\set ON_ERROR_STOP on
begin;
do $$
begin
  if inet_server_addr() is distinct from '127.0.0.1'::inet
     or current_setting('kebab.multiplayer_fixture_target', true) is distinct from 'disposable' then
    raise exception 'This test requires the disposable loopback database';
  end if;
end;
$$;

insert into auth.users(id, aud, role, email, raw_app_meta_data, raw_user_meta_data, email_confirmed_at)
values ('10700000-0000-4000-8000-00000000000a', 'authenticated', 'authenticated', 'editor-a@example.invalid',
        '{"provider":"email","providers":["email"]}', '{}', now()),
       ('10700000-0000-4000-8000-00000000000b', 'authenticated', 'authenticated', 'editor-b@example.invalid',
        '{"provider":"email","providers":["email"]}', '{}', now()),
       ('10700000-0000-4000-8000-00000000000c', 'authenticated', 'authenticated', 'editor-c@example.invalid',
        '{"provider":"email","providers":["email"]}', '{}', now());

insert into storage.buckets(id, name, public)
values ('entry-images', 'entry-images', false), ('entry-files', 'entry-files', false) on conflict (id) do nothing;

select set_config('kebab.composer.author', '10700000-0000-4000-8000-00000000000a', true),
       set_config('kebab.composer.recipient', '10700000-0000-4000-8000-00000000000b', true),
       set_config('kebab.composer.outsider', '10700000-0000-4000-8000-00000000000c', true),
       set_config('kebab.composer.root', '10710000-0000-4000-8000-000000000001', true),
       set_config('kebab.composer.private', '10710000-0000-4000-8000-000000000002', true),
       set_config('kebab.composer.reply', '10710000-0000-4000-8000-000000000003', true);

insert into public.entries(id, user_id, content)
values (current_setting('kebab.composer.root')::uuid, current_setting('kebab.composer.author')::uuid, 'Composer shared root'),
       (current_setting('kebab.composer.private')::uuid, current_setting('kebab.composer.author')::uuid, 'Composer private root');

set local role authenticated;
select set_config('request.jwt.claim.sub', current_setting('kebab.composer.author'), true);
select set_config('kebab.composer.context',
  (public.multiplayer_share_with_email(current_setting('kebab.composer.root')::uuid,
    'editor-b@example.invalid', repeat('x', 43), gen_random_uuid())->>'context_id'), true);
reset role;

select set_config('kebab.composer.image', current_setting('kebab.composer.recipient') || '/' ||
  current_setting('kebab.composer.reply') || '-0.jpg', true),
       set_config('kebab.composer.file', current_setting('kebab.composer.recipient') ||
  '/10720000-0000-4000-8000-000000000001.pdf', true),
       set_config('kebab.composer.thumb', current_setting('kebab.composer.recipient') ||
  '/10720000-0000-4000-8000-000000000001-thumb.jpg', true);
insert into storage.objects(bucket_id, name, owner_id, metadata)
values ('entry-files', current_setting('kebab.composer.image'), current_setting('kebab.composer.recipient'), '{"size":22}'),
       ('entry-files', current_setting('kebab.composer.file'), current_setting('kebab.composer.recipient'), '{"size":512}'),
       ('entry-files', current_setting('kebab.composer.thumb'), current_setting('kebab.composer.recipient'), '{"size":12}');
select set_config('kebab.composer.media', jsonb_build_array(
  jsonb_build_object('type', 'file', 'url', current_setting('kebab.composer.file'), 'file', jsonb_build_object(
    'path', current_setting('kebab.composer.file'), 'name', 'Notes.pdf', 'mime', 'application/pdf',
    'size', 512, 'kind', 'pdf', 'thumb_url', 'editor:' || current_setting('kebab.composer.thumb'))),
  jsonb_build_object('type', 'image', 'url', 'editor:' || current_setting('kebab.composer.image'))
)::text, true);

set local role authenticated;
select set_config('request.jwt.claim.sub', current_setting('kebab.composer.recipient'), true);
do $$
declare
  v_id uuid := current_setting('kebab.composer.reply')::uuid;
  v_context uuid := current_setting('kebab.composer.context')::uuid;
  v_root uuid := current_setting('kebab.composer.root')::uuid;
  v_payload jsonb := current_setting('kebab.composer.media')::jsonb;
begin
  assert public.multiplayer_append_reply_107(v_id, v_context, v_root, '', v_id, v_payload) = v_id;
  assert public.multiplayer_append_reply_107(v_id, v_context, v_root, '', v_id, v_payload) = v_id;
  assert (select attachments is null and editor_media = v_payload and depth = 1
          from public.multiplayer_entries_102 where id = v_id);
  begin
    perform public.multiplayer_append_reply_107(v_id, v_context, v_root, 'different', v_id, v_payload);
    raise exception 'Changed retry payload was accepted';
  exception when unique_violation then null;
  end;
  begin
    perform public.multiplayer_append_reply_107(gen_random_uuid(), v_context, v_root, '', gen_random_uuid(), v_payload);
    raise exception 'Another reply was allowed to reuse the existing object';
  exception when unique_violation then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', current_setting('kebab.composer.outsider'), true);
do $$
begin
  assert public.kebab_editor_media_107(current_setting('kebab.composer.reply')::uuid) is null;
  assert not exists (select 1 from storage.objects where name in
    (current_setting('kebab.composer.image'), current_setting('kebab.composer.file'), current_setting('kebab.composer.thumb')));
end;
$$;

select set_config('request.jwt.claim.sub', current_setting('kebab.composer.author'), true);
do $$
declare
  v_id uuid := current_setting('kebab.composer.reply')::uuid;
begin
  assert (select count(*) = 3 from storage.objects where name in
    (current_setting('kebab.composer.image'), current_setting('kebab.composer.file'), current_setting('kebab.composer.thumb')));
  assert public.kebab_editor_media_107(v_id) = current_setting('kebab.composer.media')::jsonb;
  assert exists (select 1 from public.multiplayer_activity_with_identity());
  begin
    perform public.kebab_editor_update_107(v_id, 0, 'unauthorized edit', gen_random_uuid(), '[]');
    raise exception 'A collaborator edited another author’s comment';
  exception when insufficient_privilege then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', current_setting('kebab.composer.recipient'), true);
do $$
declare
  v_id uuid := current_setting('kebab.composer.reply')::uuid;
  v_mutation uuid := gen_random_uuid();
  v_retained jsonb := jsonb_build_array(current_setting('kebab.composer.media')::jsonb->0);
begin
  assert public.kebab_editor_update_107(v_id, 0, '- [ ] Read notes', v_mutation, v_retained) = 1;
  assert public.kebab_editor_update_107(v_id, 0, '- [ ] Read notes', v_mutation, v_retained) = 1;
  assert public.kebab_editor_media_107(v_id) = v_retained;
  begin
    perform public.kebab_editor_update_107(v_id, 0, 'stale edit', gen_random_uuid(), v_retained);
    raise exception 'Stale edit overwrote the accepted revision';
  exception when sqlstate 'PT409' then null;
  end;
end;
$$;

select set_config('request.jwt.claim.sub', current_setting('kebab.composer.author'), true);
do $$
begin
  assert not exists (select 1 from storage.objects where name = current_setting('kebab.composer.image'));
  assert exists (select 1 from storage.objects where name = current_setting('kebab.composer.thumb'));
  assert public.kebab_editor_update_107(current_setting('kebab.composer.private')::uuid,
    0, 'Private edit', gen_random_uuid(), '[]') = 1;
end;
$$;

select set_config('request.jwt.claim.sub', current_setting('kebab.composer.recipient'), true);
select public.multiplayer_delete_entry(current_setting('kebab.composer.reply')::uuid, 1, gen_random_uuid());
select set_config('request.jwt.claim.sub', current_setting('kebab.composer.author'), true);
do $$
begin
  assert public.kebab_editor_media_107(current_setting('kebab.composer.reply')::uuid) is null;
  assert not exists (select 1 from storage.objects where name = current_setting('kebab.composer.thumb'));
  assert (select deleted_at is not null and content = '' from public.multiplayer_entries_102
          where id = current_setting('kebab.composer.reply')::uuid);
end;
$$;
rollback;
