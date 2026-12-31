begin;

-- Direct delivery is opt-in by installation. Older clients keep their
-- protected wake path. No APNs payload carries an account or badge count.
alter table kebab_private.notification_devices_135
  add column if not exists direct_binding_139 uuid;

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
    updated_at = clock_timestamp(), direct_binding_139 = null
  where notification_devices_135.user_id = excluded.user_id or notification_devices_135.token = excluded.token;
end;
$$;

create or replace function public.notification_register_device_139(
  p_device uuid, p_token text, p_binding uuid, p_badge_binding uuid
)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if p_binding is null or (p_badge_binding is not null and p_badge_binding <> p_binding) then
    raise exception 'Installation binding unavailable' using errcode = '22023';
  end if;
  perform public.notification_register_device_137(p_device, p_token, p_badge_binding);
  update kebab_private.notification_devices_135 d set direct_binding_139 = p_binding
  where d.id = p_device and d.user_id = auth.uid() and d.token = p_token;
  return found;
end;
$$;

create table if not exists kebab_private.notification_jobs_139 (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null unique references kebab_private.notification_groups_135(id) on delete cascade,
  enqueued_at timestamptz not null default clock_timestamp(),
  wakeup_at timestamptz,
  claimed_at timestamptz
);

alter table kebab_private.notification_jobs_139 add column if not exists wakeup_at timestamptz;

create table if not exists kebab_private.notification_deliveries_139 (
  id uuid primary key default gen_random_uuid(),
  job_id uuid references kebab_private.notification_jobs_139(id) on delete set null,
  device_id uuid not null references kebab_private.notification_devices_135(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  binding uuid not null,
  receipt_id uuid not null,
  expires_at timestamptz not null,
  queued_at timestamptz not null,
  state text not null default 'ready' check (state in ('ready','sending','accepted','closed')),
  request_id uuid,
  attempts smallint not null default 0,
  retry_at timestamptz not null default '-infinity',
  unique(job_id, device_id)
);

create index if not exists notification_deliveries_retry_139
  on kebab_private.notification_deliveries_139(job_id, retry_at) where state = 'ready';
create index if not exists notification_deliveries_cleanup_139
  on kebab_private.notification_deliveries_139(queued_at);

alter table kebab_private.notification_jobs_139 enable row level security;
alter table kebab_private.notification_deliveries_139 enable row level security;
revoke all on kebab_private.notification_jobs_139, kebab_private.notification_deliveries_139
  from public, anon, authenticated;

-- This is a scoped capability for a single job. The async request queue
-- contains no dispatcher bearer, payload text, badge count or device token.
create or replace function kebab_private.queue_direct_job_139()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  job uuid;
  endpoint text := current_setting('kebab.direct_alert_endpoint', true);
begin
  if not exists (select 1 from kebab_private.notification_devices_135 d
    where d.user_id = new.user_id and d.direct_binding_139 is not null
      and d.updated_at > new.closes_at - interval '30 days') then return null; end if;

  insert into kebab_private.notification_jobs_139(group_id) values (new.id)
    on conflict (group_id) do nothing returning id into job;
  if job is null or coalesce(endpoint, '') = '' then return null; end if;

  begin
    -- pg_net starts its HTTP request after this transaction commits.
    perform net.http_post(url := endpoint, body := jsonb_build_object('job', job),
                          timeout_milliseconds := 3000);
  exception when others then
    -- A transport extension failure must not abort the canonical write.
    -- The durable job is still eligible for recovery.
    raise log 'Kebab direct-alert enqueue failed (SQLSTATE %)', sqlstate;
  end;
  return null;
end;
$$;

create or replace trigger notification_queue_direct_139
  after insert on kebab_private.notification_groups_135
  for each row execute function kebab_private.queue_direct_job_139();

-- The same due receipt emits a content-free Realtime invalidation
-- to its owner. The client rereads the authorized inbox and badge.
alter table public.multiplayer_realtime_signals
  add column if not exists reminder_only_139 boolean not null default false;
alter table public.multiplayer_realtime_signals drop constraint if exists multiplayer_reaction_signal_context_127;
alter table public.multiplayer_realtime_signals add constraint multiplayer_reaction_signal_context_127
  check (context_id is not null or (reaction_only and kind = 'content_changed' and subject_id is not null)
    or (reminder_only_139 and kind = 'content_changed' and subject_id is null and not reaction_only));
alter policy multiplayer_realtime_signal_select on public.multiplayer_realtime_signals
using (
  user_id = (select auth.uid()) and expires_at > now()
  and case when reminder_only_139 then public.multiplayer_account_active()
           when reaction_only then public.multiplayer_can_read_entry(subject_id)
           else kind = 'membership_changed' or public.multiplayer_is_active_member(context_id)
      end
);

create or replace function kebab_private.queue_reminder_alert_139()
returns trigger language plpgsql security definer set search_path = '' as $$
declare reminder_group uuid;
begin
  if new.fire_at is null or new.read_at is not null or new.dismissed_at is not null
    or new.fire_at > now() or new.fire_at < now() - interval '5 minutes' then return null; end if;
  insert into public.multiplayer_realtime_signals(user_id, kind, reminder_only_139)
  values (new.user_id, 'content_changed', true);
  if not exists (
    select 1 from kebab_private.notification_devices_135 d
    where d.user_id = new.user_id and d.direct_binding_139 is not null
      and d.updated_at > now() - interval '30 days'
  ) then return null; end if;
  -- A reminder occurrence stands on its own. Reuse the authorized
  -- occurrence receipt created by the existing due-materialization code.
  insert into kebab_private.notification_groups_135(user_id, family, thread_id, closes_at, expires_at)
  values (new.user_id, 'reminder', new.entry_id, clock_timestamp(), new.fire_at + interval '5 minutes')
  returning id into reminder_group;
  insert into kebab_private.notification_group_items_135(group_id, receipt_id)
  values (reminder_group, new.id);
  return null;
end;
$$;

create or replace trigger notification_queue_reminder_139
  after insert on kebab_private.activity_receipts_127
  for each row execute function kebab_private.queue_reminder_alert_139();

create or replace function kebab_private.direct_receipt_139(p_user uuid, p_receipt uuid)
returns table(id uuid, event_id uuid, kind text, entry_id uuid, root_id uuid, happened_at timestamptz,
  read_at timestamptz, dismissed_at timestamptz, snoozed_until timestamptz, fire_at timestamptz,
  reminder_created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, coalesce(n.event_id, r.id), r.kind, r.entry_id, r.root_id, r.created_at, r.read_at,
    r.dismissed_at, r.snoozed_until, null::timestamptz, null::timestamptz
  from kebab_private.notification_receipt_135(p_user, p_receipt) r
  left join public.multiplayer_notifications n on n.id = r.id
  union all
  select r.id, r.id, 'reminder_due', e.id, coalesce(e.root_id, e.id), r.created_at, r.read_at,
    r.dismissed_at, r.snoozed_until, r.fire_at, r.reminder_created_at
  from kebab_private.activity_receipts_127 r join public.entries e on e.id = r.entry_id
  where r.id = p_receipt and r.user_id = p_user and r.fire_at <= now()
    and r.fire_at > kebab_private.reminder_activity_cutover_128()
    and kebab_private.activity_receipt_visible_127(e.id, null, p_user)
    and not coalesce(e.is_content_hidden, false);
$$;

create or replace function public.notification_job_due_139(p_job uuid)
returns timestamptz language sql security definer set search_path = '' as $$
  update kebab_private.notification_jobs_139 j set wakeup_at = clock_timestamp()
  from kebab_private.notification_groups_135 g
  where j.id = p_job and g.id = j.group_id and j.wakeup_at is null
    and j.claimed_at is null and g.expires_at > now()
  returning g.closes_at;
$$;

create or replace function public.notification_pending_jobs_139()
returns table(job_id uuid) language sql security definer set search_path = '' as $$
  select j.id from kebab_private.notification_jobs_139 j
  join kebab_private.notification_groups_135 g on g.id = j.group_id
  where g.closes_at <= now() and g.expires_at > now()
    and (j.claimed_at is null or exists (
      select 1 from kebab_private.notification_deliveries_139 d
      where d.job_id = j.id and d.state = 'ready' and d.retry_at <= now()
    ))
  order by g.closes_at limit 25;
$$;

create or replace function public.notification_take_job_139(p_job uuid)
returns table(route_id uuid, request_id uuid, token text, device_id uuid, badge_binding uuid,
  account_ref text, event_id uuid, event_kind text, enqueued_at timestamptz, expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  target record;
  recent record;
begin
  select g.*, j.enqueued_at as queued, j.claimed_at as claimed into target
  from kebab_private.notification_jobs_139 j join kebab_private.notification_groups_135 g on g.id = j.group_id
  where j.id = p_job and g.closes_at <= clock_timestamp() and g.expires_at > clock_timestamp()
  for update of j skip locked;
  if not found then return; end if;

  select r.* into recent
  from kebab_private.notification_group_items_135 i
  cross join lateral kebab_private.direct_receipt_139(target.user_id, i.receipt_id) r
  where i.group_id = target.id and r.read_at is null and r.dismissed_at is null
    and (r.snoozed_until is null or r.snoozed_until <= now())
  order by r.happened_at desc, r.id desc limit 1;

  if target.claimed is null then
    update kebab_private.notification_jobs_139 set claimed_at = clock_timestamp() where id = p_job;
    if recent.id is not null then
      insert into kebab_private.notification_deliveries_139(job_id, device_id, user_id, binding,
        receipt_id, expires_at, queued_at)
      select p_job, d.id, d.user_id, d.direct_binding_139, recent.id, target.expires_at, target.queued
      from (
        select registered.* from kebab_private.notification_devices_135 registered
        where registered.user_id = target.user_id and registered.updated_at > now() - interval '30 days'
        order by registered.updated_at desc, registered.id limit 5
      ) d
      where d.direct_binding_139 is not null
      on conflict do nothing;
    end if;
  end if;

  -- Never transfer a delivery to a new login. Stop retries for a read,
  -- removed or inaccessible group. Claim before contacting the provider;
  -- an ambiguous response must never authorize a second visible alert.
  update kebab_private.notification_deliveries_139 q set state = 'closed'
  where q.job_id = p_job and q.state = 'ready' and (
    recent.id is null or not exists (
      select 1 from kebab_private.notification_devices_135 d
      where d.id = q.device_id and d.user_id = q.user_id and d.direct_binding_139 = q.binding
        and d.updated_at > now() - interval '30 days'
    )
  );
  return query
    with sending as (
      update kebab_private.notification_deliveries_139 q
      set state = 'sending', request_id = gen_random_uuid(), attempts = attempts + 1,
        receipt_id = recent.id
      where q.job_id = p_job and q.state = 'ready' and q.retry_at <= now()
      returning q.*
    )
    select q.id, q.request_id, d.token, d.id, d.badge_binding_137,
      encode(sha256(convert_to(q.user_id::text, 'UTF8')), 'hex'),
      recent.event_id, case when recent.kind = 'reply_added' then target.family else recent.kind end,
      q.queued_at, q.expires_at
    from sending q join kebab_private.notification_devices_135 d
      on d.id = q.device_id and d.user_id = q.user_id and d.direct_binding_139 = q.binding;
end;
$$;

create or replace function public.notification_finish_attempt_139(
  p_route uuid, p_request uuid, p_state text, p_retry_after_seconds integer default 0
)
returns void language sql security definer set search_path = '' as $$
  update kebab_private.notification_deliveries_139 d
  set state = case when p_state = 'accepted' then 'accepted'
    when p_state = 'retry' and d.attempts < 3
      and d.expires_at > now() + make_interval(secs => greatest(15, p_retry_after_seconds))
      then 'ready' else 'closed' end,
    retry_at = now() + make_interval(secs => greatest(15, p_retry_after_seconds))
  where d.id = p_route and d.request_id = p_request and d.state = 'sending'
    and p_state in ('accepted', 'closed', 'retry');
$$;

create or replace function public.notification_resolve_direct_139(p_route uuid, p_device uuid, p_binding uuid)
returns table(id uuid, kind text, entry_id uuid, root_id uuid, fire_at timestamptz, reminder_created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select r.id, r.kind, r.entry_id, r.root_id, r.fire_at, r.reminder_created_at
  from kebab_private.notification_deliveries_139 q
  join kebab_private.notification_devices_135 d on d.id = q.device_id and d.user_id = q.user_id
    and d.direct_binding_139 = q.binding
  cross join lateral kebab_private.direct_receipt_139(q.user_id, q.receipt_id) r
  where q.id = p_route and q.user_id = auth.uid() and q.device_id = p_device and q.binding = p_binding
    and public.multiplayer_account_active()
    and q.queued_at > now() - interval '30 days' and q.state in ('accepted', 'sending')
    and r.dismissed_at is null and (r.snoozed_until is null or r.snoozed_until <= now());
$$;

-- Legacy claims remain independent of modern jobs and must never wake a
-- modern device for foreground presentation. No backfill of old alerts.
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
      and g.family <> 'reminder'
    order by g.closes_at limit 25 for update skip locked
  ), sent as (
    update kebab_private.notification_groups_135 g set dispatched_at = now()
    from due where g.id = due.id returning g.*
  )
  select g.id, g.expires_at, d.token from sent g
  cross join lateral (
    select device.token, device.direct_binding_139 from kebab_private.notification_devices_135 device
    where device.user_id = g.user_id and device.updated_at > now() - interval '30 days'
    order by device.updated_at desc, device.id limit 5
  ) d
  where d.direct_binding_139 is null and exists (
    select 1 from kebab_private.notification_group_items_135 i
    cross join lateral kebab_private.notification_receipt_135(g.user_id, i.receipt_id) r
    where i.group_id = g.id and r.read_at is null and r.dismissed_at is null
      and (r.snoozed_until is null or r.snoozed_until <= now())
  );
$$;

create or replace function kebab_private.materialize_direct_reminders_139()
returns void language plpgsql security definer set search_path = '' as $$
declare viewer uuid;
begin
  for viewer in
    select distinct schedules.user_id from (
      select user_id, fire_at from public.entry_reminders
      union all select user_id, fire_at from kebab_private.additional_entry_reminders_127
    ) schedules
    where schedules.fire_at between now() - interval '5 minutes' and now()
      and exists (select 1 from kebab_private.notification_devices_135 d
        where d.user_id = schedules.user_id and d.direct_binding_139 is not null
          and d.updated_at > now() - interval '30 days')
  loop
    perform kebab_private.record_due_reminders_127(viewer);
  end loop;
  delete from kebab_private.notification_deliveries_139
  where queued_at <= now() - interval '30 days';
end;
$$;

revoke all on function kebab_private.queue_direct_job_139(), kebab_private.queue_reminder_alert_139(),
  kebab_private.direct_receipt_139(uuid,uuid), kebab_private.materialize_direct_reminders_139()
  from public, anon, authenticated;
revoke all on function public.notification_job_due_139(uuid), public.notification_pending_jobs_139(),
  public.notification_take_job_139(uuid), public.notification_finish_attempt_139(uuid,uuid,text,integer)
  from public, anon, authenticated;
grant execute on function public.notification_job_due_139(uuid), public.notification_pending_jobs_139(),
  public.notification_take_job_139(uuid), public.notification_finish_attempt_139(uuid,uuid,text,integer)
  to service_role;
revoke all on function public.notification_register_device_139(uuid,text,uuid,uuid),
  public.notification_resolve_direct_139(uuid,uuid,uuid) from public, anon;
grant execute on function public.notification_register_device_139(uuid,text,uuid,uuid),
  public.notification_resolve_direct_139(uuid,uuid,uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
