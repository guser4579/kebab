begin;

create table if not exists kebab_private.multiplayer_reusable_invitations (
  id uuid primary key default gen_random_uuid(),
  context_id uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  token_hash bytea not null unique check (octet_length(token_hash) = 32),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '168 hours')
);
create index if not exists multiplayer_reusable_invitations_context_idx
  on kebab_private.multiplayer_reusable_invitations(context_id, created_at desc);

create table if not exists kebab_private.multiplayer_invitation_acceptances (
  invitation_id uuid not null references kebab_private.multiplayer_reusable_invitations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  accepted_at timestamptz not null default now(),
  primary key (invitation_id, user_id)
);

create table if not exists kebab_private.multiplayer_invitation_deliveries (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references kebab_private.multiplayer_reusable_invitations(id) on delete cascade,
  mutation_id uuid not null,
  recipient_hash bytea not null check (octet_length(recipient_hash) = 32),
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  unique (invitation_id, mutation_id)
);

alter table kebab_private.multiplayer_reusable_invitations enable row level security;
alter table kebab_private.multiplayer_invitation_acceptances enable row level security;
alter table kebab_private.multiplayer_invitation_deliveries enable row level security;
revoke all on kebab_private.multiplayer_reusable_invitations,
  kebab_private.multiplayer_invitation_acceptances, kebab_private.multiplayer_invitation_deliveries
  from public, anon, authenticated;

create or replace function kebab_private.multiplayer_invitation_actor_114()
returns boolean language sql stable security definer set search_path = '' as $$
  select public.multiplayer_account_active()
      and exists (select 1 from auth.users u where u.id = auth.uid() and not coalesce(u.is_anonymous, false));
$$;

create or replace function kebab_private.multiplayer_find_invitation_114(p_opaque_token text)
returns table(id uuid, context_id uuid, owner_id uuid, root_id uuid, created_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select i.id, c.id, c.created_by, e.id, i.created_at, i.expires_at
  from kebab_private.multiplayer_reusable_invitations i
  join public.multiplayer_share_contexts c on c.id = i.context_id and c.state = 'active'
  join public.entries e on e.id = c.root_entry_id and e.deleted_at is null and not e.is_content_hidden
  join auth.users owner on owner.id = c.created_by and owner.deleted_at is null
  where p_opaque_token ~ '^[A-Za-z0-9_-]{43}$'
    and i.token_hash = extensions.digest(p_opaque_token, 'sha256')
    and not exists (select 1 from public.multiplayer_account_retirements r where r.user_id = c.created_by);
$$;

create or replace function public.multiplayer_create_invitation_114(
  p_entry_id uuid, p_opaque_token text, p_mutation_id uuid
) returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  context_id uuid;
  invite kebab_private.multiplayer_reusable_invitations%rowtype;
  fingerprint bytea;
  replay jsonb;
begin
  if not kebab_private.multiplayer_invitation_actor_114() then
    raise exception 'Sign in required' using errcode = '28000';
  end if;
  if p_mutation_id is null or p_opaque_token is null or p_opaque_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception 'Invalid invitation' using errcode = '22023';
  end if;
  select e.share_context_id into context_id from public.entries e
  where e.id = p_entry_id and e.user_id = actor and e.parent_id is null
    and e.deleted_at is null and not e.is_content_hidden for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;

  fingerprint := kebab_private.multiplayer_request_fingerprint(
    jsonb_build_object('entry_id', p_entry_id, 'token', p_opaque_token));
  replay := kebab_private.multiplayer_replay(actor, p_mutation_id, 'create_invitation_114', fingerprint);
  if context_id is null then
    perform kebab_private.multiplayer_normalize_references(p_entry_id, actor);
    context_id := public.multiplayer_share_entry(p_entry_id, gen_random_uuid());
  end if;
  if not exists (select 1 from public.multiplayer_share_contexts c
    where c.id = context_id and c.created_by = actor and c.state = 'active') then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;

  select * into invite from kebab_private.multiplayer_reusable_invitations i
    where i.token_hash = extensions.digest(p_opaque_token, 'sha256');
  if found then
    if invite.context_id <> context_id then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  else
    if (select count(*) from kebab_private.multiplayer_reusable_invitations i
        join public.multiplayer_share_contexts c on c.id = i.context_id
        where c.created_by = actor and i.created_at > now() - interval '1 hour') >= 30 then
      raise exception 'Sharing limit reached' using errcode = '54000';
    end if;
    insert into kebab_private.multiplayer_reusable_invitations(context_id, token_hash)
      values (context_id, extensions.digest(p_opaque_token, 'sha256')) returning * into invite;
    perform kebab_private.multiplayer_event(context_id, actor, 'invite_sent', null, null, invite.id);
  end if;
  if replay is null then
    perform kebab_private.multiplayer_record(actor, p_mutation_id, 'create_invitation_114', fingerprint,
      jsonb_build_object('invitation_id', invite.id));
  end if;
  return invite.expires_at;
end;
$$;

create or replace function public.multiplayer_prepare_invitation_email_114(
  p_entry_id uuid, p_email text, p_opaque_token text, p_mutation_id uuid
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  email text := lower(btrim(p_email));
  invite record;
  delivery kebab_private.multiplayer_invitation_deliveries%rowtype;
  email_hash bytea;
begin
  if email is null or length(email) > 254 or email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then
    raise exception 'Invalid email' using errcode = '22023';
  end if;
  perform public.multiplayer_create_invitation_114(p_entry_id, p_opaque_token, p_mutation_id);
  select * into invite from kebab_private.multiplayer_find_invitation_114(p_opaque_token);
  if not found or invite.expires_at <= now() then
    raise exception 'Invitation unavailable' using errcode = '42501';
  end if;
  email_hash := extensions.digest(email, 'sha256');
  select * into delivery from kebab_private.multiplayer_invitation_deliveries d
    where d.invitation_id = invite.id and d.mutation_id = p_mutation_id;
  if not found then
    if (select count(*) from kebab_private.multiplayer_invitation_deliveries d
        join kebab_private.multiplayer_reusable_invitations i on i.id = d.invitation_id
        join public.multiplayer_share_contexts c on c.id = i.context_id
        where c.created_by = auth.uid() and d.created_at > now() - interval '1 hour') >= 30 then
      raise exception 'Sharing limit reached' using errcode = '54000';
    end if;
    insert into kebab_private.multiplayer_invitation_deliveries(invitation_id, mutation_id, recipient_hash)
      values (invite.id, p_mutation_id, email_hash) returning * into delivery;
  end if;
  if delivery.recipient_hash <> email_hash then
    raise exception 'Invalid invitation retry' using errcode = '22023';
  end if;
  if delivery.sent_at is not null then return null; end if;
  if delivery.created_at < now() - interval '20 hours' then
    raise exception 'Retry window ended' using errcode = '42501';
  end if;
  return delivery.id;
end;
$$;

create or replace function public.multiplayer_record_invitation_sent_114(p_link_id uuid)
returns boolean language sql security definer set search_path = '' as $$
  with recorded as (
    update kebab_private.multiplayer_invitation_deliveries
      set sent_at = coalesce(sent_at, now()) where id = p_link_id returning id
  ) select exists (select 1 from recorded);
$$;

-- The teaser excludes links, control characters, comments and attachment details.
-- The avatar path is used only by the service-side image proxy.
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

create or replace function public.multiplayer_web_invitation_114(p_opaque_token text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case
    when i.id is null then '{"state":"unavailable"}'::jsonb
    when i.expires_at <= now() then '{"state":"expired"}'::jsonb
    else jsonb_build_object('state', 'pending') ||
      kebab_private.multiplayer_invitation_teaser_114(i.root_id, i.owner_id)
  end
  from (select 1) seed left join lateral kebab_private.multiplayer_find_invitation_114(p_opaque_token) i on true;
$$;

create or replace function public.multiplayer_accept_invitation_114(
  p_opaque_token text, p_mutation_id uuid
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  invite record;
  fingerprint bytea;
  replay jsonb;
  event_id uuid;
  granted integer;
  result jsonb;
begin
  if not kebab_private.multiplayer_invitation_actor_114() or p_mutation_id is null then
    return '{"state":"unavailable"}';
  end if;
  select * into invite from kebab_private.multiplayer_find_invitation_114(p_opaque_token);
  if not found then return '{"state":"unavailable"}'; end if;

  -- Serialize claims for this invitation. Different links still converge on the
  -- canonical context membership's unique constraint.
  perform 1 from kebab_private.multiplayer_reusable_invitations where id = invite.id for update;
  select * into invite from kebab_private.multiplayer_find_invitation_114(p_opaque_token);
  if not found then return '{"state":"unavailable"}'; end if;
  if exists (select 1 from kebab_private.multiplayer_invitation_acceptances a
      where a.invitation_id = invite.id and a.user_id = actor) or actor = invite.owner_id then
    if not kebab_private.multiplayer_can_read_entry_as(invite.root_id, actor) then
      return '{"state":"unavailable"}';
    end if;
  elsif invite.expires_at <= clock_timestamp() then
    return '{"state":"expired"}';
  end if;

  fingerprint := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('invitation_id', invite.id));
  replay := kebab_private.multiplayer_replay(actor, p_mutation_id, 'accept_invitation_114', fingerprint);
  if replay is not null then return replay; end if;

  if not kebab_private.multiplayer_can_read_entry_as(invite.root_id, actor) then
    insert into public.multiplayer_share_members as member(context_id, user_id, invited_by)
      values (invite.context_id, actor, invite.owner_id)
      on conflict (context_id, user_id) do update set state = 'active',
        joined_at = now(), hidden_at = null, left_at = null, revoked_at = null,
        invited_by = excluded.invited_by, source_invitation_id = null
      where (member.state = 'left' and member.left_at < invite.created_at)
         or (member.state = 'revoked' and member.revoked_at < invite.created_at);
    get diagnostics granted = row_count;
    if not kebab_private.multiplayer_can_read_entry_as(invite.root_id, actor) then
      return '{"state":"unavailable"}';
    end if;
    if granted > 0 then
      event_id := kebab_private.multiplayer_event(invite.context_id, actor, 'invite_accepted', invite.root_id, null, p_mutation_id);
      insert into public.multiplayer_notifications(event_id, user_id) values (event_id, invite.owner_id), (event_id, actor);
    end if;
  end if;

  insert into kebab_private.multiplayer_invitation_acceptances(invitation_id, user_id)
    values (invite.id, actor) on conflict do nothing;
  result := jsonb_build_object('state', 'accepted', 'entry_id', invite.root_id);
  return kebab_private.multiplayer_record(actor, p_mutation_id, 'accept_invitation_114', fingerprint, result);
end;
$$;

-- Keep old RPC signatures and old link semantics. Build 113 renders its
-- generic card for a new reusable link and can accept it normally.
do $$
begin
  if to_regprocedure('public.multiplayer_preview_invitation_legacy_113(uuid,text)') is null then
    alter function public.multiplayer_preview_invitation_113(uuid,text) rename to multiplayer_preview_invitation_legacy_113;
  end if;
  if to_regprocedure('public.multiplayer_accept_invitation_legacy_113(uuid,uuid,text)') is null then
    alter function public.multiplayer_accept_invitation_113(uuid,uuid,text) rename to multiplayer_accept_invitation_legacy_113;
  end if;
end;
$$;

create or replace function public.multiplayer_preview_invitation_114(
  p_invite_id uuid default null, p_opaque_token text default null
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  invite record;
  teaser jsonb;
begin
  if not kebab_private.multiplayer_invitation_actor_114() then return '{"state":"unavailable"}'; end if;
  select * into invite from kebab_private.multiplayer_find_invitation_114(p_opaque_token);
  if not found or p_invite_id is not null then
    return public.multiplayer_preview_invitation_legacy_113(p_invite_id, p_opaque_token);
  end if;
  if exists (select 1 from kebab_private.multiplayer_invitation_acceptances a
    where a.invitation_id = invite.id and a.user_id = auth.uid()) or invite.owner_id = auth.uid() then
    return case when kebab_private.multiplayer_can_read_entry_as(invite.root_id, auth.uid())
      then '{"state":"accepted"}'::jsonb else '{"state":"unavailable"}'::jsonb end;
  end if;
  if invite.expires_at <= now() then return '{"state":"expired"}'; end if;
  teaser := kebab_private.multiplayer_invitation_teaser_114(invite.root_id, invite.owner_id);
  return jsonb_build_object('state', 'pending', 'has_avatar', teaser->>'avatar_path' is not null,
    'reusable', true) || (teaser - 'avatar_path');
end;
$$;

create or replace function public.multiplayer_preview_invitation_113(p_invite_id uuid default null, p_opaque_token text default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  select public.multiplayer_preview_invitation_114(p_invite_id, p_opaque_token);
$$;

create or replace function public.multiplayer_accept_invitation_113(
  p_mutation_id uuid, p_invite_id uuid default null, p_opaque_token text default null
) returns jsonb language sql security definer set search_path = '' as $$
  select case when p_invite_id is null and exists (
    select 1 from kebab_private.multiplayer_find_invitation_114(p_opaque_token))
    then public.multiplayer_accept_invitation_114(p_opaque_token, p_mutation_id)
    else public.multiplayer_accept_invitation_legacy_113(p_mutation_id, p_invite_id, p_opaque_token)
  end;
$$;

revoke all on function kebab_private.multiplayer_invitation_actor_114(),
  kebab_private.multiplayer_find_invitation_114(text), kebab_private.multiplayer_invitation_teaser_114(uuid,uuid),
  public.multiplayer_preview_invitation_legacy_113(uuid,text),
  public.multiplayer_accept_invitation_legacy_113(uuid,uuid,text)
  from public, anon, authenticated;
revoke all on function public.multiplayer_create_invitation_114(uuid,text,uuid),
  public.multiplayer_prepare_invitation_email_114(uuid,text,text,uuid),
  public.multiplayer_accept_invitation_114(text,uuid), public.multiplayer_preview_invitation_114(uuid,text),
  public.multiplayer_accept_invitation_113(uuid,uuid,text), public.multiplayer_preview_invitation_113(uuid,text),
  public.multiplayer_web_invitation_114(text), public.multiplayer_record_invitation_sent_114(uuid)
  from public, anon, authenticated;
grant execute on function public.multiplayer_create_invitation_114(uuid,text,uuid),
  public.multiplayer_prepare_invitation_email_114(uuid,text,text,uuid),
  public.multiplayer_accept_invitation_114(text,uuid), public.multiplayer_preview_invitation_114(uuid,text),
  public.multiplayer_accept_invitation_113(uuid,uuid,text), public.multiplayer_preview_invitation_113(uuid,text)
  to authenticated;
grant execute on function public.multiplayer_web_invitation_114(text), public.multiplayer_record_invitation_sent_114(uuid)
  to service_role;

commit;
