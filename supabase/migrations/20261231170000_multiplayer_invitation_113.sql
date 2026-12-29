begin;

-- Build 112 continues to use the direct-share and onboarding RPCs.
create table if not exists kebab_private.multiplayer_entry_invitations (
  id uuid primary key default gen_random_uuid(),
  context_id uuid not null references public.multiplayer_share_contexts(id) on delete cascade,
  token_hash bytea not null unique,
  recipient_hash bytea,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  sent_at timestamptz,
  accepted_by uuid references auth.users(id) on delete set null,
  accepted_at timestamptz,
  revoked_at timestamptz
);
alter table kebab_private.multiplayer_entry_invitations enable row level security;
revoke all on kebab_private.multiplayer_entry_invitations from public, anon, authenticated;
create index if not exists multiplayer_invitation_113_context_idx
  on kebab_private.multiplayer_entry_invitations(context_id, created_at desc);
create index if not exists multiplayer_invitation_113_recipient_idx
  on kebab_private.multiplayer_entry_invitations(recipient_hash, created_at desc)
  where accepted_at is null and revoked_at is null;

alter table public.multiplayer_share_members add column if not exists
  source_invitation_id uuid references kebab_private.multiplayer_entry_invitations(id) on delete set null;

-- An independent legacy rejoin replaces a previous invitation-backed grant.
create or replace function kebab_private.multiplayer_reset_invitation_source_113()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.joined_at is distinct from old.joined_at
     and new.source_invitation_id is not distinct from old.source_invitation_id then
    new.source_invitation_id := null;
  end if;
  return new;
end;
$$;
create or replace trigger multiplayer_reset_invitation_source_113
  before update on public.multiplayer_share_members
  for each row execute function kebab_private.multiplayer_reset_invitation_source_113();

-- The existing activity projection and IDs remain intact.
alter table public.multiplayer_activity_events
  drop constraint if exists multiplayer_activity_events_kind_check;
alter table public.multiplayer_activity_events add constraint multiplayer_activity_events_kind_check
  check (kind in ('entry_shared', 'invite_sent', 'invite_accepted', 'invite_revoked',
    'reply_added', 'entry_edited', 'entry_deleted', 'member_left', 'member_revoked',
    'access_requested', 'access_request_approved', 'access_request_denied')) not valid;
alter table public.multiplayer_activity_events validate constraint multiplayer_activity_events_kind_check;

create or replace function kebab_private.multiplayer_verified_invite_email_113()
returns text language sql stable security definer set search_path = '' as $$
  select lower(btrim(u.email)) from auth.users u
  where u.id = auth.uid() and u.email_confirmed_at is not null
    and not coalesce(u.is_anonymous, false) and public.multiplayer_account_active();
$$;

create or replace function public.multiplayer_create_invitation_113(
  p_entry_id uuid, p_email text, p_opaque_token text, p_mutation_id uuid
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_email text := lower(btrim(p_email));
  v_context uuid;
  v_invite uuid;
  v_hash bytea;
  v_replay jsonb;
begin
  if kebab_private.multiplayer_verified_invite_email_113() is null then
    raise exception 'Sign in required' using errcode = '28000';
  end if;
  if p_mutation_id is null or p_opaque_token is null or p_opaque_token !~ '^[A-Za-z0-9_-]{43}$'
     or (v_email is not null and (length(v_email) > 254
        or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'
        or v_email = kebab_private.multiplayer_verified_invite_email_113())) then
    raise exception 'Invalid invitation' using errcode = '22023';
  end if;

  select e.share_context_id into v_context from public.entries e
  where e.id = p_entry_id and e.user_id = v_actor and e.parent_id is null
    and e.deleted_at is null and not e.is_content_hidden for update;
  if not found then raise exception 'Entry unavailable' using errcode = '42501'; end if;
  v_hash := kebab_private.multiplayer_request_fingerprint(
    jsonb_build_object('entry_id', p_entry_id, 'email', v_email, 'token', p_opaque_token));
  v_replay := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'create_invitation_113', v_hash);
  if v_replay is not null then return (v_replay->>'invitation_id')::uuid; end if;
  if (select count(*) from public.multiplayer_mutations
      where actor_id = v_actor and operation = 'create_invitation_113'
        and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Sharing limit reached' using errcode = '54000';
  end if;
  if v_context is null then
    perform kebab_private.multiplayer_normalize_references(p_entry_id, v_actor);
    v_context := public.multiplayer_share_entry(p_entry_id, gen_random_uuid());
  end if;
  if not exists (select 1 from public.multiplayer_share_contexts c
    where c.id = v_context and c.created_by = v_actor and c.state = 'active') then
    raise exception 'Entry unavailable' using errcode = '42501';
  end if;

  insert into kebab_private.multiplayer_entry_invitations(context_id, token_hash, recipient_hash, sent_at)
  values (v_context, extensions.digest(p_opaque_token, 'sha256'),
    extensions.digest(v_email, 'sha256'), case when v_email is null then now() end)
  returning id into v_invite;
  if v_email is null then
    perform kebab_private.multiplayer_event(v_context, v_actor, 'invite_sent', null, null, p_mutation_id);
  end if;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'create_invitation_113', v_hash,
    jsonb_build_object('invitation_id', v_invite));
  return v_invite;
end;
$$;

create or replace function public.multiplayer_prepare_invitation_email_113(
  p_entry_id uuid, p_email text, p_opaque_token text, p_mutation_id uuid
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
  v_invite kebab_private.multiplayer_entry_invitations%rowtype;
begin
  if p_email is null then raise exception 'Invalid email' using errcode = '22023'; end if;
  v_id := public.multiplayer_create_invitation_113(p_entry_id, p_email, p_opaque_token, p_mutation_id);
  select * into strict v_invite from kebab_private.multiplayer_entry_invitations where id = v_id;
  if v_invite.sent_at is not null then return null; end if;
  -- The provider deduplicates retries inside its idempotency window.
  if v_invite.created_at < now() - interval '20 hours' or v_invite.revoked_at is not null
    or v_invite.accepted_at is not null or v_invite.expires_at <= now()
    or not exists (select 1 from public.multiplayer_share_contexts c join public.entries e
      on e.id = c.root_entry_id and e.deleted_at is null and not e.is_content_hidden
      where c.id = v_invite.context_id and c.state = 'active') then
    raise exception 'Invitation unavailable' using errcode = '42501';
  end if;
  return v_id;
end;
$$;

create or replace function public.multiplayer_record_invitation_sent_113(p_link_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_context uuid;
  v_actor uuid;
begin
  update kebab_private.multiplayer_entry_invitations set sent_at = now()
  where id = p_link_id and sent_at is null and recipient_hash is not null returning context_id into v_context;
  if found then
    select created_by into v_actor from public.multiplayer_share_contexts where id = v_context;
    perform kebab_private.multiplayer_event(v_context, v_actor, 'invite_sent', null, null, p_link_id);
  end if;
  return exists (select 1 from kebab_private.multiplayer_entry_invitations where id = p_link_id and sent_at is not null);
end;
$$;

-- Valid proof is either a token from the invitation or a previously discovered
-- ID coupled to the signed-in verified recipient. Copy links always need a token.
create or replace function kebab_private.multiplayer_invitation_probe_113(
  p_invite_id uuid, p_opaque_token text
) returns table(id uuid, host uuid, root uuid, context uuid, state text, legacy boolean)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_email text := kebab_private.multiplayer_verified_invite_email_113();
  v_invite kebab_private.multiplayer_entry_invitations%rowtype;
  v_legacy public.multiplayer_onboarding_links%rowtype;
  v_context uuid;
  v_revoked timestamptz;
  v_expiry timestamptz;
  v_accepted boolean;
  v_recipient uuid;
begin
  if v_email is null or ((p_invite_id is null) = (p_opaque_token is null))
     or (p_opaque_token is not null and p_opaque_token !~ '^[A-Za-z0-9_-]{43}$') then return; end if;
  if p_opaque_token is not null then
    select * into v_invite from kebab_private.multiplayer_entry_invitations link
    where link.token_hash = extensions.digest(p_opaque_token, 'sha256');
  else
    select * into v_invite from kebab_private.multiplayer_entry_invitations link
    where link.id = p_invite_id and link.recipient_hash = extensions.digest(v_email, 'sha256');
  end if;

  if v_invite.id is not null then
    if v_invite.recipient_hash is not null and v_invite.recipient_hash <> extensions.digest(v_email, 'sha256') then
      return;
    end if;
    id := v_invite.id;
    v_context := v_invite.context_id;
    v_revoked := v_invite.revoked_at;
    v_expiry := v_invite.expires_at;
    v_accepted := v_invite.accepted_at is not null;
    v_recipient := v_invite.accepted_by;
    legacy := false;
  elsif p_opaque_token is not null then
    select * into v_legacy from public.multiplayer_onboarding_links link
    where link.token_hash = extensions.digest(p_opaque_token, 'sha256') and link.recipient_email = v_email;
    if not found then return; end if;
    id := v_legacy.id;
    v_context := v_legacy.context_id;
    v_revoked := v_legacy.revoked_at;
    v_expiry := v_legacy.expires_at;
    v_accepted := v_legacy.claimed_by is not null;
    v_recipient := v_legacy.claimed_by;
    legacy := true;
  else
    return;
  end if;
  if v_accepted and v_recipient is distinct from v_actor then return; end if;

  select c.created_by, c.root_entry_id, c.id into host, root, context
  from public.multiplayer_share_contexts c
  join public.entries e on e.id = c.root_entry_id and e.deleted_at is null and not e.is_content_hidden
  where c.id = v_context and c.state = 'active' and c.created_by <> v_actor
    and not exists (select 1 from public.multiplayer_account_retirements retired where retired.user_id = c.created_by);
  if not found then return; end if;

  state := case
    when v_revoked is not null then 'revoked'
    when v_accepted and kebab_private.multiplayer_can_read_entry_as(root, v_actor) then 'accepted'
    when v_accepted then 'unavailable'
    when v_expiry <= now() then 'expired'
    else 'pending'
  end;
  return next;
end;
$$;

create or replace function public.multiplayer_preview_invitation_113(
  p_invite_id uuid default null, p_opaque_token text default null
) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce((
    select jsonb_build_object('state', r.state)
      || case when r.state = 'pending' then jsonb_build_object('inviter',
          kebab_private.multiplayer_label_for(r.host),
          'has_avatar', kebab_private.multiplayer_identity(r.host)->>'avatar_path' is not null)
        else '{}'::jsonb end
    from kebab_private.multiplayer_invitation_probe_113(p_invite_id, p_opaque_token) r
  ), '{"state":"unavailable"}'::jsonb);
$$;

-- Called by the authenticated avatar proxy with the requesting user's JWT.
-- Only the current profile object is returned and entry objects never qualify.
create or replace function public.multiplayer_invitation_avatar_113(
  p_invite_id uuid default null, p_opaque_token text default null
) returns text language sql stable security definer set search_path = '' as $$
  select kebab_private.multiplayer_identity(r.host)->>'avatar_path'
  from kebab_private.multiplayer_invitation_probe_113(p_invite_id, p_opaque_token) r
  where r.state = 'pending';
$$;

create or replace function public.multiplayer_pending_invitations_113()
returns table(id uuid, inviter text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select link.id, kebab_private.multiplayer_label_for(c.created_by), link.created_at
  from kebab_private.multiplayer_entry_invitations link
  join public.multiplayer_share_contexts c on c.id = link.context_id and c.state = 'active'
  join public.entries e on e.id = c.root_entry_id and e.deleted_at is null and not e.is_content_hidden
  where link.recipient_hash = extensions.digest(kebab_private.multiplayer_verified_invite_email_113(), 'sha256')
    and link.sent_at is not null and link.accepted_at is null and link.revoked_at is null and link.expires_at > now()
    and not exists (select 1 from public.multiplayer_account_retirements r where r.user_id = c.created_by)
  order by link.created_at desc, link.id desc limit 30;
$$;

create or replace function public.multiplayer_accept_invitation_113(
  p_mutation_id uuid, p_invite_id uuid default null, p_opaque_token text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_probe record;
  v_invite kebab_private.multiplayer_entry_invitations%rowtype;
  v_hash bytea;
  v_replay jsonb;
  v_event uuid;
  v_result jsonb;
begin
  select * into v_probe from kebab_private.multiplayer_invitation_probe_113(p_invite_id, p_opaque_token);
  if not found or p_mutation_id is null then return '{"state":"unavailable"}'; end if;
  if v_probe.state not in ('pending', 'accepted') then
    return jsonb_build_object('state', v_probe.state);
  end if;
  if v_probe.legacy then
    if v_probe.state = 'pending' then
      begin
        perform public.multiplayer_claim_onboarding(p_opaque_token, p_mutation_id);
      exception when insufficient_privilege then
        return '{"state":"unavailable"}';
      end;
    end if;
    return jsonb_build_object('state', 'accepted', 'entry_id', v_probe.root);
  end if;

  select * into strict v_invite from kebab_private.multiplayer_entry_invitations
  where id = v_probe.id for update;
  select * into v_probe from kebab_private.multiplayer_invitation_probe_113(p_invite_id, p_opaque_token);
  if not found then return '{"state":"unavailable"}'; end if;
  if v_probe.state not in ('pending', 'accepted') then
    return jsonb_build_object('state', v_probe.state);
  end if;

  v_hash := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('invitation_id', v_invite.id));
  v_replay := kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'accept_invitation_113', v_hash);
  if v_replay is not null then return v_replay; end if;
  v_result := jsonb_build_object('state', 'accepted', 'entry_id', v_probe.root);
  if v_probe.state = 'pending' then
    insert into public.multiplayer_share_members as member(
      context_id, user_id, invited_by, source_invitation_id
    ) values (v_probe.context, v_actor, v_probe.host, v_invite.id)
    on conflict (context_id, user_id) do update set state = 'active',
      joined_at = now(), hidden_at = null, left_at = null, revoked_at = null,
      invited_by = excluded.invited_by, source_invitation_id = excluded.source_invitation_id
    where (member.state = 'left' and member.left_at < v_invite.created_at)
       or (member.state = 'revoked' and member.revoked_at < v_invite.created_at);
    if not kebab_private.multiplayer_can_read_entry_as(v_probe.root, v_actor) then
      return '{"state":"unavailable"}';
    end if;
    update kebab_private.multiplayer_entry_invitations set accepted_by = v_actor, accepted_at = now()
    where id = v_invite.id;
    v_event := kebab_private.multiplayer_event(v_probe.context, v_actor, 'invite_accepted', v_probe.root,
      null, p_mutation_id);
    insert into public.multiplayer_notifications(event_id, user_id) values (v_event, v_probe.host), (v_event, v_actor);
  end if;
  return kebab_private.multiplayer_record(v_actor, p_mutation_id, 'accept_invitation_113', v_hash, v_result);
end;
$$;

create or replace function public.multiplayer_outgoing_invitations_113(p_entry_id uuid)
returns table(id uuid, by_email boolean, created_at timestamptz, accepted boolean)
language sql stable security definer set search_path = '' as $$
  select i.id, i.recipient_hash is not null, i.created_at, i.accepted_at is not null
  from kebab_private.multiplayer_entry_invitations i
  join public.multiplayer_share_contexts c on c.id = i.context_id and c.state = 'active'
  where c.created_by = auth.uid() and c.root_entry_id = p_entry_id
    and public.multiplayer_account_active() and i.revoked_at is null
    and (i.accepted_at is null and i.expires_at > now() or exists (
      select 1 from public.multiplayer_share_members m
      where m.context_id = c.id and m.user_id = i.accepted_by
        and m.source_invitation_id = i.id and m.state = 'active'
    ))
  order by i.created_at desc, i.id desc limit 50;
$$;

create or replace function public.multiplayer_revoke_invitation_113(p_invite_id uuid, p_mutation_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_invite kebab_private.multiplayer_entry_invitations%rowtype;
  v_root uuid;
  v_member uuid;
  v_hash bytea;
begin
  if not public.multiplayer_account_active() or p_mutation_id is null then
    raise exception 'Sign in required' using errcode = '28000';
  end if;
  select i.* into v_invite from kebab_private.multiplayer_entry_invitations i
  join public.multiplayer_share_contexts c on c.id = i.context_id and c.created_by = v_actor
  where i.id = p_invite_id for update of i;
  if not found then raise exception 'Invitation unavailable' using errcode = '42501'; end if;
  v_hash := kebab_private.multiplayer_request_fingerprint(jsonb_build_object('invitation_id', p_invite_id));
  if kebab_private.multiplayer_replay(v_actor, p_mutation_id, 'revoke_invitation_113', v_hash) is not null then
    return true;
  end if;
  if v_invite.revoked_at is null then
    update kebab_private.multiplayer_entry_invitations set revoked_at = now() where id = p_invite_id;
    update public.multiplayer_share_members
      set state = 'revoked', revoked_at = now(), hidden_at = null
    where context_id = v_invite.context_id and user_id = v_invite.accepted_by
      and source_invitation_id = v_invite.id and role = 'member' and state = 'active'
    returning user_id into v_member;
    if v_member is not null then
      select root_entry_id into v_root from public.multiplayer_share_contexts where id = v_invite.context_id;
      insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id)
      values (v_member, v_invite.context_id, 'membership_changed', v_root);
    end if;
    perform kebab_private.multiplayer_event(v_invite.context_id, v_actor, 'invite_revoked', null, null, p_mutation_id);
  end if;
  perform kebab_private.multiplayer_record(v_actor, p_mutation_id, 'revoke_invitation_113', v_hash, '{"revoked":true}');
  return true;
end;
$$;

revoke all on function kebab_private.multiplayer_verified_invite_email_113(),
  kebab_private.multiplayer_invitation_probe_113(uuid,text),
  kebab_private.multiplayer_reset_invitation_source_113() from public, anon, authenticated;
revoke all on function public.multiplayer_create_invitation_113(uuid,text,text,uuid),
  public.multiplayer_prepare_invitation_email_113(uuid,text,text,uuid),
  public.multiplayer_preview_invitation_113(uuid,text), public.multiplayer_invitation_avatar_113(uuid,text),
  public.multiplayer_pending_invitations_113(), public.multiplayer_accept_invitation_113(uuid,uuid,text),
  public.multiplayer_outgoing_invitations_113(uuid),
  public.multiplayer_revoke_invitation_113(uuid,uuid) from public, anon;
grant execute on function public.multiplayer_create_invitation_113(uuid,text,text,uuid),
  public.multiplayer_prepare_invitation_email_113(uuid,text,text,uuid),
  public.multiplayer_preview_invitation_113(uuid,text), public.multiplayer_invitation_avatar_113(uuid,text),
  public.multiplayer_pending_invitations_113(), public.multiplayer_accept_invitation_113(uuid,uuid,text),
  public.multiplayer_outgoing_invitations_113(uuid),
  public.multiplayer_revoke_invitation_113(uuid,uuid) to authenticated;
revoke all on function public.multiplayer_record_invitation_sent_113(uuid) from public, anon, authenticated;
grant execute on function public.multiplayer_record_invitation_sent_113(uuid) to service_role;

notify pgrst, 'reload schema';
commit;
