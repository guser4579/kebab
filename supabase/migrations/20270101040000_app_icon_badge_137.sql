begin;
set local lock_timeout = '5s';

-- One projection of the existing unread inbox for native clients and badge
-- delivery. No counts are persisted as inbox state.
create or replace function kebab_private.activity_unread_count_137(viewer uuid)
returns integer language plpgsql volatile security definer set search_path = '' as $$
begin
  if viewer is null or not exists (
    select 1 from auth.users u where u.id = viewer and u.deleted_at is null
      and u.email_confirmed_at is not null and not coalesce(u.is_anonymous, false)
      and not exists (select 1 from public.multiplayer_account_retirements t where t.user_id = u.id)
  ) then return 0; end if;

  perform kebab_private.record_due_reminders_127(viewer);
  return (
    with pending_references as materialized (
      select r.id
      from public.multiplayer_access_requests r
      join public.multiplayer_entry_references ref on ref.id = r.reference_id
      join public.entries target on target.id = ref.target_entry_id
      join public.entries source on source.id = ref.source_entry_id
      where r.owner_id = viewer and target.user_id = viewer
        and r.expires_at > now() and r.state = 'pending'
        and target.deleted_at is null and target.share_context_id is null
        and source.deleted_at is null and source.share_context_id is not null
        and kebab_private.multiplayer_can_read_entry_as(source.id, r.requester_id)
    ), pending_links as (
      select r.id from kebab_private.multiplayer_copy_requests r
      join kebab_private.multiplayer_copy_links link on link.entry_id = r.entry_id
        and link.token_hash = r.token_hash and link.revoked_at is null
      join public.entries e on e.id = r.entry_id and e.user_id = viewer and e.deleted_at is null
      join auth.users requester on requester.id = r.requester_id and requester.deleted_at is null
      where r.approved is null and r.requester_id <> viewer
        and not exists (select 1 from public.multiplayer_account_retirements a where a.user_id = r.requester_id)
    ), eligible as (
      select a.id, 'shared' as family
      from public.multiplayer_notifications n
      join public.multiplayer_activity_events a on a.id = n.event_id
      join public.multiplayer_share_contexts c on c.id = a.context_id
      where n.user_id = viewer and n.read_at is null and n.dismissed_at is null
        and (n.snoozed_until is null or n.snoozed_until <= now())
        and a.actor_id is distinct from viewer
        and a.kind not in ('invite_sent', 'invite_revoked')
        and kebab_private.multiplayer_is_active_member_as(a.context_id, viewer)
        and kebab_private.activity_target_allowed_127(c.root_entry_id, viewer)
        and (a.entry_id is null or kebab_private.activity_target_allowed_127(a.entry_id, viewer))
        and (a.kind <> 'reply_added' or kebab_private.feed_reply_visible_130(a.entry_id, a.context_id, viewer))
        and (a.kind <> 'access_requested' or not exists (
          select 1 from pending_references req where req.id = a.access_request_id
        ))
      union
      select n.id,'personal' from kebab_private.activity_receipts_127 n
      where n.user_id = viewer and n.read_at is null and n.dismissed_at is null
        and (n.snoozed_until is null or n.snoozed_until <= now())
        and (n.fire_at is null or n.fire_at > kebab_private.reminder_activity_cutover_128())
        and kebab_private.activity_receipt_visible_127(n.entry_id,n.reaction_id,viewer)
      union all select id, 'reference request' from pending_references
      union all select id, 'link request' from pending_links
    )
    select count(*)::integer from eligible
  );
end;
$$;

create or replace function public.multiplayer_activity_unread_count_137()
returns integer language sql volatile security definer set search_path = '' as $$
  select kebab_private.activity_unread_count_137(auth.uid());
$$;

-- A random local account-session binding fences delayed wakeups. These
-- columns are transport bookkeeping on the existing private device row.
alter table kebab_private.notification_devices_135
  add column if not exists badge_binding_137 uuid,
  add column if not exists badge_checked_at_137 timestamptz,
  add column if not exists badge_signaled_count_137 integer;
create index if not exists notification_devices_badge_137
  on kebab_private.notification_devices_135 (badge_checked_at_137 nulls first, id)
  where badge_binding_137 is not null;

create or replace function public.notification_register_device_137(
  p_device uuid, p_token text, p_badge_binding uuid
)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.notification_register_device_135(p_device, p_token);
  update kebab_private.notification_devices_135 d
  set badge_binding_137 = p_badge_binding, badge_checked_at_137 = null, badge_signaled_count_137 = null
  where d.id = p_device and d.user_id = auth.uid() and d.token = p_token
    and d.badge_binding_137 is distinct from p_badge_binding;
end;
$$;

-- Check a bounded batch of current installations and deduplicate the count
-- calculation per account. Timed reminders and expired snoozes need no cron
-- per receipt and schedule changes need no badge-specific hooks.
create or replace function public.notification_badge_wakes_137()
returns table(device_id uuid, token text, badge_binding uuid, scan_at timestamptz, badge_count integer)
language sql volatile security definer set search_path = '' as $$
  with due as (
    select d.id from kebab_private.notification_devices_135 d
    where d.badge_binding_137 is not null and d.updated_at > now() - interval '30 days'
      and (d.badge_checked_at_137 is null or d.badge_checked_at_137 <= now() - interval '55 seconds')
    order by d.badge_checked_at_137 nulls first, d.id limit 40 for update skip locked
  ), checked as (
    update kebab_private.notification_devices_135 d set badge_checked_at_137 = clock_timestamp()
    from due where d.id = due.id returning d.*
  ), counts as materialized (
    select enrolled.user_id, kebab_private.activity_unread_count_137(enrolled.user_id) as amount
    from (select distinct c.user_id from checked c) enrolled
  )
  select c.id, c.token, c.badge_binding_137, c.badge_checked_at_137, counts.amount
  from checked c join counts on counts.user_id = c.user_id
  where c.badge_signaled_count_137 is distinct from counts.amount;
$$;

create or replace function public.notification_badge_signaled_137(
  p_device uuid, p_binding uuid, p_scan timestamptz, p_count integer
)
returns void language sql security definer set search_path = '' as $$
  update kebab_private.notification_devices_135
  set badge_signaled_count_137 = p_count
  where id = p_device and badge_binding_137 = p_binding and badge_checked_at_137 = p_scan;
$$;

revoke all on function kebab_private.activity_unread_count_137(uuid) from public, anon, authenticated;
revoke all on function public.multiplayer_activity_unread_count_137(),
  public.notification_register_device_137(uuid,text,uuid) from public, anon;
grant execute on function public.multiplayer_activity_unread_count_137(),
  public.notification_register_device_137(uuid,text,uuid) to authenticated;
revoke all on function public.notification_badge_wakes_137(),
  public.notification_badge_signaled_137(uuid,uuid,timestamptz,integer) from public, anon, authenticated;
grant execute on function public.notification_badge_wakes_137(),
  public.notification_badge_signaled_137(uuid,uuid,timestamptz,integer) to service_role;
notify pgrst, 'reload schema';
commit;
