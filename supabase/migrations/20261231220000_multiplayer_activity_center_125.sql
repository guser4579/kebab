begin;

alter table public.multiplayer_notifications
  add column if not exists dismissed_at timestamptz,
  add column if not exists snoozed_until timestamptz;

create index if not exists multiplayer_notifications_pending_activity_idx
  on public.multiplayer_notifications(user_id, created_at desc, id desc)
  where read_at is null and dismissed_at is null;

create or replace function public.multiplayer_activity_page_125(p_before_id uuid default null)
returns table(
  id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz,
  actor jsonb, root_id uuid, root_label text, request_id uuid,
  dismissed_at timestamptz, snoozed_until timestamptz
)
language sql stable security definer set search_path = '' as $$
  with page as materialized (
    select n.id, n.created_at, n.read_at, n.dismissed_at, n.snoozed_until,
      a.kind, a.actor_id, a.access_request_id, c.root_entry_id,
      case when public.multiplayer_can_read_entry(a.entry_id) then a.entry_id end as target
    from public.multiplayer_notifications n
    join public.multiplayer_activity_events a on a.id = n.event_id
    join public.multiplayer_share_contexts c on c.id = a.context_id
    where n.user_id = (select auth.uid()) and public.multiplayer_is_active_member(a.context_id)
      and (p_before_id is null or (n.created_at, n.id) < (
        select cursor.created_at, cursor.id
        from public.multiplayer_notifications cursor
        where cursor.id = p_before_id and cursor.user_id = (select auth.uid())
      ))
    order by n.created_at desc, n.id desc
    limit 50
  )
  select p.id, p.kind, subject.id, p.created_at, p.read_at,
    case when subject.id is not null then kebab_private.multiplayer_identity(p.actor_id) end,
    root.id,
    case when root.id is not null and not coalesce(root.is_content_hidden, false)
      then nullif(left(btrim(regexp_replace(split_part(root.content, chr(10), 1),
        '(https?://|kebab-multiplayer://)[^[:space:]]+', '[Link]', 'gi')), 90), '')
    end,
    p.access_request_id, p.dismissed_at, p.snoozed_until
  from page p
  left join public.entries subject on subject.id = p.target and subject.deleted_at is null
  left join public.entries root on root.id = p.root_entry_id and root.deleted_at is null
    and public.multiplayer_can_read_entry(root.id)
    and p.kind not in ('access_requested', 'access_request_denied')
  order by p.created_at desc, p.id desc;
$$;

create or replace function public.multiplayer_activity_reply_cues_125()
returns table(root_id uuid, notification_id uuid, entry_id uuid)
language sql stable security invoker set search_path = '' as $$
  select distinct on (reply.root_id) reply.root_id, n.id, reply.id
  from public.multiplayer_notifications n
  join public.multiplayer_activity_events a on a.id = n.event_id and a.kind = 'reply_added'
  join public.entries reply on reply.id = a.entry_id and reply.deleted_at is null
  join public.entries root on root.id = reply.root_id and root.deleted_at is null
  join public.multiplayer_share_members m on m.context_id = a.context_id and m.user_id = n.user_id
  where n.user_id = (select auth.uid()) and n.read_at is null and n.dismissed_at is null
    and (n.snoozed_until is null or n.snoozed_until <= now())
    and m.state = 'active' and m.hidden_at is null
    and public.multiplayer_is_active_member(a.context_id)
  order by reply.root_id, n.created_at desc, n.id desc;
$$;

create or replace function public.multiplayer_set_activity_state_125(
  p_notification_ids uuid[], p_action text, p_mutation_id uuid, p_snoozed_until timestamptz default null
)
returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_user uuid := auth.uid();
  v_hash bytea;
  v_changed integer;
begin
  if v_user is null or p_mutation_id is null or p_action is null
      or p_action not in ('read','dismiss','restore','snooze','unsnooze')
      or coalesce(cardinality(p_notification_ids), 0) not between 1 and 500
      or (p_action = 'snooze') <> (p_snoozed_until is not null)
      or p_snoozed_until > now() + interval '3 days' then
    raise exception 'Invalid activity action' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text || p_mutation_id::text, 125));
  v_hash := kebab_private.multiplayer_request_fingerprint(jsonb_build_object(
    'ids', p_notification_ids, 'action', p_action, 'snoozed_until', p_snoozed_until
  ));
  if kebab_private.multiplayer_replay(v_user, p_mutation_id, 'activity_state_125', v_hash) is not null then
    return true;
  end if;

  update public.multiplayer_notifications n
  set read_at = case when p_action = 'read' then coalesce(n.read_at, now()) else n.read_at end,
    dismissed_at = case p_action when 'dismiss' then coalesce(n.dismissed_at, now())
      when 'restore' then null else n.dismissed_at end,
    snoozed_until = case p_action when 'snooze' then p_snoozed_until
      when 'unsnooze' then null else n.snoozed_until end
  from public.multiplayer_activity_events a
  where a.id = n.event_id and n.user_id = v_user and n.id = any(p_notification_ids)
    and public.multiplayer_is_active_member(a.context_id);
  get diagnostics v_changed = row_count;
  if v_changed <> cardinality(p_notification_ids) then
    raise exception 'Activity is no longer available' using errcode = 'PT404';
  end if;

  perform kebab_private.multiplayer_record(v_user, p_mutation_id, 'activity_state_125', v_hash, '{"saved":true}');
  return true;
end;
$$;

create or replace function public.multiplayer_activity_has_unread_125()
returns boolean language sql stable security invoker set search_path = '' as $$
  select exists (
    select 1 from public.multiplayer_notifications n
    where n.user_id = (select auth.uid()) and n.read_at is null and n.dismissed_at is null
      and (n.snoozed_until is null or n.snoozed_until <= now())
  ) or exists (select 1 from public.multiplayer_entry_link_requests())
    or exists (select 1 from public.multiplayer_incoming_access_requests());
$$;

revoke all on function public.multiplayer_activity_page_125(uuid),
  public.multiplayer_activity_reply_cues_125(),
  public.multiplayer_activity_has_unread_125(),
  public.multiplayer_set_activity_state_125(uuid[], text, uuid, timestamptz) from public, anon;
grant execute on function public.multiplayer_activity_page_125(uuid),
  public.multiplayer_activity_reply_cues_125(),
  public.multiplayer_activity_has_unread_125(),
  public.multiplayer_set_activity_state_125(uuid[], text, uuid, timestamptz) to authenticated;

commit;
