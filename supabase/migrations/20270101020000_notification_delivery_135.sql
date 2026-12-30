begin;

-- Retain historical events and widen the existing taxonomy.
alter table public.multiplayer_activity_events drop constraint multiplayer_activity_events_kind_check;
alter table public.multiplayer_activity_events add constraint multiplayer_activity_events_kind_check
  check (kind in ('entry_shared', 'invite_sent', 'invite_accepted', 'invite_revoked',
    'reply_added', 'entry_edited', 'entry_deleted', 'member_left', 'member_revoked', 'member_joined',
    'access_requested', 'access_request_approved', 'access_request_denied'));

create or replace function kebab_private.record_membership_join_135()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  root uuid;
  join_event uuid;
begin
  if new.role = 'creator' or new.state <> 'active' then return null; end if;
  if tg_op = 'UPDATE' and old.state = 'active' then return null; end if;

  select c.root_entry_id into root from public.multiplayer_share_contexts c
  where c.id = new.context_id and c.state = 'active';
  if root is null then return null; end if;

  insert into public.multiplayer_activity_events(context_id, actor_id, kind, entry_id, mutation_id)
  values (new.context_id, new.user_id, 'member_joined', root, gen_random_uuid())
  returning id into join_event;
  insert into public.multiplayer_notifications(event_id, user_id)
  select join_event, m.user_id from public.multiplayer_share_members m
  where m.context_id = new.context_id and m.state = 'active' and m.user_id <> new.user_id
    and kebab_private.activity_target_allowed_127(root, m.user_id);
  return null;
end;
$$;

create or replace function kebab_private.suppress_legacy_join_receipt_135()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- Old RPCs still record acceptance for mutation replay. Project only the
  -- membership event when that acceptance actually activated membership.
  if exists (
    select 1 from public.multiplayer_activity_events accepted
    join public.multiplayer_activity_events joined
      on joined.context_id = accepted.context_id and joined.actor_id = accepted.actor_id
      and joined.kind = 'member_joined' and joined.created_at = accepted.created_at
    where accepted.id = new.event_id and accepted.kind = 'invite_accepted'
      and accepted.created_at = transaction_timestamp()
  ) then return null; end if;
  return new;
end;
$$;

create or replace trigger multiplayer_record_membership_join_135
  after insert or update of state on public.multiplayer_share_members
  for each row execute function kebab_private.record_membership_join_135();
create or replace trigger multiplayer_suppress_legacy_join_receipt_135
  before insert on public.multiplayer_notifications
  for each row execute function kebab_private.suppress_legacy_join_receipt_135();

-- Delivery state only. No preview, user profile, APNs key or alert body lives
-- in this queue. The existing Activity receipts remain the durable inbox.
create table if not exists kebab_private.notification_devices_135 (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  token text not null unique check (token ~ '^[a-f0-9]+$' and length(token) between 32 and 256 and length(token) % 2 = 0),
  updated_at timestamptz not null default now()
);
create index if not exists notification_devices_user_135
  on kebab_private.notification_devices_135(user_id, updated_at desc);

create table if not exists kebab_private.notification_groups_135 (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  family text not null,
  thread_id uuid not null references public.entries(id) on delete cascade,
  closes_at timestamptz not null,
  expires_at timestamptz not null,
  dispatched_at timestamptz
);
create index if not exists notification_group_open_135
  on kebab_private.notification_groups_135(user_id, family, thread_id, closes_at desc)
  where dispatched_at is null;
create index if not exists notification_group_dispatch_135
  on kebab_private.notification_groups_135(closes_at) where dispatched_at is null;
create index if not exists notification_group_expiry_135
  on kebab_private.notification_groups_135(expires_at);
create table if not exists kebab_private.notification_group_items_135 (
  group_id uuid not null references kebab_private.notification_groups_135(id) on delete cascade,
  receipt_id uuid not null,
  primary key (group_id, receipt_id)
);
create table if not exists kebab_private.notification_claims_135 (
  group_id uuid not null references kebab_private.notification_groups_135(id) on delete cascade,
  device_id uuid not null references kebab_private.notification_devices_135(id) on delete cascade,
  primary key (group_id, device_id)
);

alter table kebab_private.notification_devices_135 enable row level security;
alter table kebab_private.notification_groups_135 enable row level security;
alter table kebab_private.notification_group_items_135 enable row level security;
alter table kebab_private.notification_claims_135 enable row level security;
revoke all on kebab_private.notification_devices_135, kebab_private.notification_groups_135,
  kebab_private.notification_group_items_135, kebab_private.notification_claims_135 from public, anon, authenticated;

create or replace function public.notification_register_device_135(p_device uuid, p_token text)
returns void language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or not public.multiplayer_account_active() then
    raise exception 'Account unavailable' using errcode = '42501';
  end if;
  if p_device is null then raise exception 'Device unavailable' using errcode = '22023'; end if;
  if p_token is null then
    delete from kebab_private.notification_devices_135 where id = p_device and user_id = viewer;
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('kebab.notification.device:' || p_token, 0));
  delete from kebab_private.notification_devices_135 where token = p_token and id <> p_device;
  insert into kebab_private.notification_devices_135(id, user_id, token)
  values (p_device, viewer, p_token)
  on conflict (id) do update set user_id = excluded.user_id, token = excluded.token,
    updated_at = clock_timestamp()
  where notification_devices_135.user_id = excluded.user_id or notification_devices_135.token = excluded.token;
end;
$$;

create or replace function public.notification_unregister_device_135(p_device uuid)
returns void language sql security definer set search_path = '' as $$
  delete from kebab_private.notification_devices_135 where id = p_device and user_id = auth.uid();
$$;

create or replace function kebab_private.enqueue_notification_135(
  p_viewer uuid, p_family text, p_subject uuid, p_receipt uuid
)
returns void language plpgsql security definer set search_path = '' as $$
declare
  group_id uuid;
  arrival timestamptz := clock_timestamp();
begin
  if not exists (select 1 from kebab_private.notification_devices_135 d
    where d.user_id = p_viewer and d.updated_at > arrival - interval '30 days') then return; end if;
  perform pg_advisory_xact_lock(hashtextextended(concat_ws(':', 'kebab.notification.group', p_viewer, p_family, p_subject), 0));
  select g.id into group_id from kebab_private.notification_groups_135 g
  where g.user_id = p_viewer and g.family = p_family and g.thread_id = p_subject
    and g.closes_at > arrival and g.dispatched_at is null
  order by g.closes_at desc limit 1;
  if group_id is null then
    insert into kebab_private.notification_groups_135(user_id, family, thread_id, closes_at, expires_at)
    values (p_viewer, p_family, p_subject, arrival + interval '45 seconds', arrival + interval '5 minutes')
    returning id into group_id;
  end if;
  insert into kebab_private.notification_group_items_135(group_id, receipt_id)
  values (group_id, p_receipt) on conflict do nothing;
end;
$$;

create or replace function kebab_private.enqueue_shared_notification_135()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  event record;
  family text;
  subject uuid;
begin
  select a.kind, a.actor_id, a.entry_id, e.parent_id, c.root_entry_id into event
  from public.multiplayer_activity_events a join public.multiplayer_share_contexts c on c.id = a.context_id
  join public.entries e on e.id = a.entry_id where a.id = new.event_id;
  if not found or event.actor_id = new.user_id then return null; end if;
  if event.kind = 'member_joined' then
    family := 'joins';
    subject := event.root_entry_id;
  elsif event.kind = 'reply_added' then
    family := case when event.parent_id = event.root_entry_id then 'comments' else 'replies' end;
    subject := event.parent_id;
  else return null;
  end if;
  if subject is not null then
    perform kebab_private.enqueue_notification_135(new.user_id, family, subject, new.id);
  end if;
  return null;
end;
$$;

create or replace function kebab_private.enqueue_reaction_notification_135()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.reaction_id is not null then
    perform kebab_private.enqueue_notification_135(new.user_id, 'reactions', new.entry_id, new.id);
  end if;
  return null;
end;
$$;

create or replace trigger multiplayer_enqueue_notification_135
  after insert on public.multiplayer_notifications
  for each row execute function kebab_private.enqueue_shared_notification_135();
create or replace trigger reactions_enqueue_notification_135
  after insert on kebab_private.activity_receipts_127
  for each row execute function kebab_private.enqueue_reaction_notification_135();

-- Shared by the dispatcher, authenticated claim and tap lookup. Only
-- canonical authorized rows can produce an actor or an exact target.
create or replace function kebab_private.notification_receipt_135(p_viewer uuid, p_receipt uuid)
returns table(id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz,
  actor_id uuid, root_id uuid, dismissed_at timestamptz, snoozed_until timestamptz,
  emoji text, is_reply boolean)
language sql stable security definer set search_path = '' as $$
  select n.id, a.kind, e.id, n.created_at, n.read_at, a.actor_id, c.root_entry_id,
    n.dismissed_at, n.snoozed_until, null::text, e.parent_id is not null
  from public.multiplayer_notifications n
  join public.multiplayer_activity_events a on a.id = n.event_id
  join public.multiplayer_share_contexts c on c.id = a.context_id
  join public.entries e on e.id = a.entry_id
  where n.id = p_receipt and n.user_id = p_viewer and a.actor_id <> p_viewer
    and not exists (select 1 from public.multiplayer_account_retirements t where t.user_id = p_viewer)
    and a.kind in ('reply_added', 'member_joined')
    and kebab_private.multiplayer_is_active_member_as(a.context_id, p_viewer)
    and kebab_private.activity_target_allowed_127(e.id, p_viewer)
    and not coalesce(e.is_content_hidden, false)
    and (a.kind <> 'reply_added' or kebab_private.feed_reply_visible_130(e.id, a.context_id, p_viewer))
  union all
  select n.id, 'reaction_added', e.id, n.created_at, n.read_at, r.user_id,
    coalesce(e.root_id, e.id), n.dismissed_at, n.snoozed_until, r.emoji, e.parent_id is not null
  from kebab_private.activity_receipts_127 n
  join kebab_private.entry_reactions_127 r on r.id = n.reaction_id
  join public.entries e on e.id = n.entry_id
  where n.id = p_receipt and n.user_id = p_viewer and r.user_id <> p_viewer
    and not exists (select 1 from public.multiplayer_account_retirements t where t.user_id = p_viewer)
    and not coalesce(e.is_content_hidden, false)
    and kebab_private.activity_receipt_visible_127(e.id, r.id, p_viewer);
$$;

create or replace function public.notification_claim_group_135(p_group uuid, p_device uuid)
returns table(id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz,
  actor jsonb, root_id uuid, emoji text, is_reply boolean)
language plpgsql security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  if viewer is null or not public.multiplayer_account_active() then return; end if;
  if not exists (
    select 1 from kebab_private.notification_groups_135 g
    join kebab_private.notification_devices_135 d on d.user_id = g.user_id
    where g.id = p_group and d.id = p_device and g.user_id = viewer
      and g.dispatched_at is not null and g.expires_at > now()
  ) then return; end if;
  insert into kebab_private.notification_claims_135(group_id, device_id)
    values (p_group, p_device) on conflict do nothing;
  if not found then return; end if;
  return query
    select r.id, r.kind, r.entry_id, r.created_at, r.read_at,
      kebab_private.multiplayer_identity(r.actor_id), r.root_id, r.emoji, r.is_reply
    from kebab_private.notification_group_items_135 i
    cross join lateral kebab_private.notification_receipt_135(viewer, i.receipt_id) r
    where i.group_id = p_group and r.read_at is null and r.dismissed_at is null
      and (r.snoozed_until is null or r.snoozed_until <= now())
    order by r.created_at desc, r.id desc limit 100;
end;
$$;

create or replace function public.notification_resolve_receipt_135(p_receipt uuid)
returns table(id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz,
  actor jsonb, root_id uuid, emoji text, is_reply boolean, dismissed_at timestamptz, snoozed_until timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, r.kind, r.entry_id, r.created_at, r.read_at,
    kebab_private.multiplayer_identity(r.actor_id), r.root_id, r.emoji, r.is_reply, r.dismissed_at, r.snoozed_until
  from kebab_private.notification_receipt_135(auth.uid(), p_receipt) r
  where public.multiplayer_account_active();
$$;

-- Compact unread subject index, deliberately separate from the reply cue.
-- Feed and detail acknowledge it only when that exact target is visible.
create or replace function public.notification_unread_subjects_135()
returns table(root_id uuid, notification_id uuid, entry_id uuid)
language sql stable security definer set search_path = '' as $$
  with receipts as (
    select n.id from public.multiplayer_notifications n
    join public.multiplayer_activity_events a on a.id = n.event_id and a.kind = 'member_joined'
    where n.user_id = auth.uid() and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
    union all
    select n.id from kebab_private.activity_receipts_127 n
    where n.user_id = auth.uid() and n.reaction_id is not null and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
  )
  select r.root_id, r.id, r.entry_id from receipts c
  cross join lateral kebab_private.notification_receipt_135(auth.uid(), c.id) r
  where public.multiplayer_account_active();
$$;

-- Claimed groups have at-most-once dispatch. An ambiguous transport failure
-- stays in the inbox instead of scheduling a second alert.
create or replace function public.notification_dispatch_135()
returns table(group_id uuid, expires_at timestamptz, token text)
language sql security definer set search_path = '' as $$
  with prune as (
    delete from kebab_private.notification_groups_135 where id in (
      select old.id from kebab_private.notification_groups_135 old
      where old.expires_at <= now() order by old.expires_at limit 500
    )
  ), due as (
    select g.id from kebab_private.notification_groups_135 g
    where g.closes_at <= now() and g.expires_at > now() and g.dispatched_at is null
    order by g.closes_at limit 25 for update skip locked
  ), sent as (
    update kebab_private.notification_groups_135 group_row set dispatched_at = now()
    from due where group_row.id = due.id returning group_row.*
  )
  select g.id, g.expires_at, d.token from sent g
  cross join lateral (
    select device.token from kebab_private.notification_devices_135 device
    where device.user_id = g.user_id and device.updated_at > now() - interval '30 days'
    order by device.updated_at desc, device.id limit 5
  ) d
  where exists (
    select 1 from kebab_private.notification_group_items_135 i
    cross join lateral kebab_private.notification_receipt_135(g.user_id, i.receipt_id) r
    where i.group_id = g.id and r.read_at is null and r.dismissed_at is null
      and (r.snoozed_until is null or r.snoozed_until <= now())
  );
$$;

create or replace function public.notification_invalidate_token_135(p_token text, p_before timestamptz)
returns void language sql security definer set search_path = '' as $$
  delete from kebab_private.notification_devices_135 where token = p_token and updated_at <= p_before;
$$;

revoke all on function kebab_private.record_membership_join_135(),
  kebab_private.suppress_legacy_join_receipt_135(), kebab_private.enqueue_notification_135(uuid,text,uuid,uuid),
  kebab_private.enqueue_shared_notification_135(), kebab_private.enqueue_reaction_notification_135(),
  kebab_private.notification_receipt_135(uuid,uuid) from public, anon, authenticated;
revoke all on function public.notification_register_device_135(uuid,text),
  public.notification_claim_group_135(uuid,uuid), public.notification_resolve_receipt_135(uuid),
  public.notification_unregister_device_135(uuid), public.notification_unread_subjects_135() from public, anon;
grant execute on function public.notification_register_device_135(uuid,text),
  public.notification_claim_group_135(uuid,uuid), public.notification_resolve_receipt_135(uuid),
  public.notification_unregister_device_135(uuid), public.notification_unread_subjects_135() to authenticated;
revoke all on function public.notification_dispatch_135(), public.notification_invalidate_token_135(text,timestamptz)
  from public, anon, authenticated;
grant execute on function public.notification_dispatch_135(), public.notification_invalidate_token_135(text,timestamptz) to service_role;

-- Preserve the legacy inbox and bell signatures while checking join targets.
create or replace function public.multiplayer_activity_page_127(p_before_id uuid default null)
returns table(
  id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz,
  actor jsonb, root_id uuid, root_label text, request_id uuid,
  dismissed_at timestamptz, snoozed_until timestamptz, emoji text, reminder_note text, is_reply boolean
)
language plpgsql volatile security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  perform kebab_private.record_due_reminders_127(viewer);
  return query
  with cursor_row as (
    select n.id,n.created_at from public.multiplayer_notifications n where n.user_id = viewer and n.id = p_before_id
    union all select a.id,a.created_at from kebab_private.activity_receipts_127 a where a.user_id = viewer and a.id = p_before_id
  ),
  receipt as materialized (
    select n.id,n.created_at,n.read_at,n.dismissed_at,n.snoozed_until,
      a.kind,a.actor_id,a.access_request_id,c.root_entry_id,a.entry_id as target_id,
      null::uuid as reaction_id,null::text as note,false as modern
    from public.multiplayer_notifications n
    join public.multiplayer_activity_events a on a.id = n.event_id
    join public.multiplayer_share_contexts c on c.id = a.context_id
    where n.user_id = viewer and public.multiplayer_is_active_member(a.context_id)
      and (a.kind <> 'reply_added' or kebab_private.feed_reply_visible_130(a.entry_id, a.context_id, viewer))
      and (a.kind <> 'member_joined' or kebab_private.activity_target_allowed_127(a.entry_id, viewer))
      and (p_before_id is null or (n.created_at,n.id) < (select c.created_at,c.id from cursor_row c))
    union all
    select n.id,n.created_at,n.read_at,n.dismissed_at,n.snoozed_until,
      case when n.reaction_id is null then 'reminder_due' else 'reaction_added' end,
      null::uuid,null::uuid,null::uuid,n.entry_id,n.reaction_id,n.note,true
    from kebab_private.activity_receipts_127 n where n.user_id = viewer
      and (n.fire_at is null or n.fire_at > kebab_private.reminder_activity_cutover_128())
      and kebab_private.activity_receipt_visible_127(n.entry_id,n.reaction_id,viewer)
      and (p_before_id is null or (n.created_at,n.id) < (select c.created_at,c.id from cursor_row c))
    order by 2 desc,1 desc limit 50
  )
  select p.id,p.kind,subject.id,p.created_at,p.read_at,
    case when subject.id is not null then kebab_private.multiplayer_identity(coalesce(r.user_id,p.actor_id)) end,
    root.id,
    case when preview.id is not null and not coalesce(preview.is_content_hidden,false)
      then nullif(left(btrim(regexp_replace(split_part(preview.content,chr(10),1),
        '(https?://|kebab-multiplayer://)[^[:space:]]+','[Link]','gi')),90),'') end,
    p.access_request_id,p.dismissed_at,p.snoozed_until,r.emoji,p.note,subject.parent_id is not null
  from receipt p
  left join kebab_private.entry_reactions_127 r on r.id = p.reaction_id
  left join public.entries subject on subject.id = p.target_id and subject.deleted_at is null
    and public.multiplayer_can_read_entry(subject.id)
  left join public.entries root on root.id = coalesce(p.root_entry_id,subject.root_id,subject.id)
    and root.deleted_at is null and public.multiplayer_can_read_entry(root.id)
    and p.kind not in ('access_requested','access_request_denied')
  left join public.entries preview on preview.id = case when p.modern then subject.id else root.id end
  order by p.created_at desc,p.id desc;
end;
$$;

create or replace function public.multiplayer_activity_has_unread_127()
returns boolean language plpgsql volatile security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
begin
  perform kebab_private.record_due_reminders_127(viewer);
  return exists (
    select 1 from public.multiplayer_notifications n
    join public.multiplayer_activity_events a on a.id = n.event_id
    where n.user_id = viewer and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
      and public.multiplayer_is_active_member(a.context_id)
      and (a.kind <> 'reply_added' or kebab_private.feed_reply_visible_130(a.entry_id, a.context_id, viewer))
      and (a.kind <> 'member_joined' or kebab_private.activity_target_allowed_127(a.entry_id, viewer))
  ) or exists (select 1 from public.multiplayer_entry_link_requests())
    or exists (select 1 from public.multiplayer_incoming_access_requests())
    or exists (
    select 1 from kebab_private.activity_receipts_127 n
    where n.user_id = viewer and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
      and (n.fire_at is null or n.fire_at > kebab_private.reminder_activity_cutover_128())
      and kebab_private.activity_receipt_visible_127(n.entry_id,n.reaction_id,viewer)
  );
end;
$$;


-- Only an authorized viewer of a live standalone root can request the roster.
-- A person's own hide preference is private and does not remove membership.
notify pgrst, 'reload schema';
commit;
