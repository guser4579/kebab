begin;

-- Hosted Build 127 feature rollout, recorded as migration 20261230134822.
-- Due times at or before this instant remain available on their entries.
create or replace function kebab_private.reminder_activity_cutover_128()
returns timestamptz language sql immutable set search_path = '' as $$
  select '2026-12-30 13:48:22+00'::timestamptz;
$$;
revoke all on function kebab_private.reminder_activity_cutover_128() from public,anon,authenticated;

create or replace function kebab_private.record_due_reminders_127(p_viewer uuid)
returns void language sql volatile security definer set search_path = '' as $$
  insert into kebab_private.activity_receipts_127(user_id,entry_id,fire_at,reminder_created_at,note,created_at,read_at)
    select p_viewer,r.entry_id,r.fire_at,r.created_at,r.note,r.fire_at,r.acknowledged_at
    from kebab_private.reminders_for_viewer_127(p_viewer) r where r.fire_at <= now() and r.fire_at > kebab_private.reminder_activity_cutover_128()
    on conflict (user_id,entry_id,fire_at,reminder_created_at) do nothing;
$$;

create or replace function kebab_private.reminder_schedule_change_127()
returns trigger language plpgsql security definer set search_path = '' as $$
declare changed_at timestamptz := coalesce(
  nullif(current_setting('kebab.reminder_change_at',true),'')::timestamptz,now());
begin
  if tg_op = 'UPDATE' and old.fire_at = new.fire_at and old.created_at = new.created_at then
    return new;
  end if;
  if old.fire_at <= kebab_private.reminder_activity_cutover_128() then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if old.fire_at <= changed_at then
    if kebab_private.activity_target_allowed_127(old.entry_id,old.user_id) then
      insert into kebab_private.activity_receipts_127(user_id,entry_id,fire_at,reminder_created_at,note,created_at,read_at)
        values(old.user_id,old.entry_id,old.fire_at,old.created_at,old.note,old.fire_at,old.acknowledged_at)
        on conflict (user_id,entry_id,fire_at,reminder_created_at) do nothing;
    end if;
  else
    delete from kebab_private.activity_receipts_127 where user_id = old.user_id and entry_id = old.entry_id
      and fire_at = old.fire_at and reminder_created_at = old.created_at;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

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

create or replace function public.multiplayer_set_activity_state_127(
  p_notification_ids uuid[], p_action text, p_mutation_id uuid, p_snoozed_until timestamptz default null
)
returns boolean language plpgsql volatile security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
declare fingerprint bytea;
declare modern_ids uuid[];
declare legacy_ids uuid[];
declare changed integer;
begin
  if viewer is null or p_mutation_id is null or p_action is null
      or p_action not in ('read','dismiss','restore','snooze','unsnooze')
      or coalesce(cardinality(p_notification_ids),0) not between 1 and 500
      or (p_action = 'snooze') <> (p_snoozed_until is not null)
      or p_snoozed_until > now() + interval '3 days' then
    raise exception 'Invalid activity action' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(viewer::text || p_mutation_id::text,127));
  fingerprint := kebab_private.multiplayer_request_fingerprint(jsonb_build_array(p_notification_ids,p_action,p_snoozed_until));
  if kebab_private.multiplayer_replay(viewer,p_mutation_id,'activity_state_127',fingerprint) is not null then
    return true;
  end if;

  select array_agg(id) into modern_ids from kebab_private.activity_receipts_127
    where user_id = viewer and id = any(p_notification_ids);
  select array_agg(id) into legacy_ids from unnest(p_notification_ids) as t(id)
    where not (id = any(coalesce(modern_ids,'{}'::uuid[])));
  if cardinality(legacy_ids) > 0 then
    -- Keep the legacy authorization and snapshot validation. Use a
    -- transaction-local fresh replay key for the delegated subset.
    perform public.multiplayer_set_activity_state_125(legacy_ids,p_action,gen_random_uuid(),p_snoozed_until);
  end if;
  if cardinality(modern_ids) > 0 then
    update kebab_private.activity_receipts_127 n
    set read_at = case when p_action = 'read' then coalesce(n.read_at,now()) else n.read_at end,
      dismissed_at = case p_action when 'dismiss' then coalesce(n.dismissed_at,now()) when 'restore' then null else n.dismissed_at end,
      snoozed_until = case p_action when 'snooze' then p_snoozed_until when 'unsnooze' then null else n.snoozed_until end
    where n.user_id = viewer and n.id = any(modern_ids)
      and (n.fire_at is null or n.fire_at > kebab_private.reminder_activity_cutover_128())
      and kebab_private.activity_receipt_visible_127(n.entry_id,n.reaction_id,viewer);
    get diagnostics changed = row_count;
    if changed <> cardinality(modern_ids) then
      raise exception 'Activity is no longer available' using errcode = 'PT404';
    end if;
  end if;
  perform kebab_private.multiplayer_record(viewer,p_mutation_id,'activity_state_127',fingerprint,'{"saved":true}');
  return true;
end;
$$;

-- Notification payloads use the schedule fields already used to deduplicate
-- the receipt. The client sends dates to millisecond precision. Reject an
-- ambiguous match instead of marking a replacement schedule read.
create or replace function public.mark_reminder_activity_read_128(
  p_entry_id uuid, p_schedule_created_at timestamptz, p_fire_at timestamptz, p_expected_user uuid
)
returns uuid language plpgsql volatile security definer set search_path = '' as $$
declare viewer uuid := auth.uid();
declare matching uuid[];
begin
  if viewer is null or viewer is distinct from p_expected_user
      or not kebab_private.activity_target_allowed_127(p_entry_id, viewer) then
    raise exception 'Reminder is no longer available' using errcode = 'PT404';
  end if;
  if p_fire_at <= kebab_private.reminder_activity_cutover_128() then
    return null;
  end if;
  if p_fire_at > now() then
    raise exception 'Reminder occurrence is not due' using errcode = 'PT409';
  end if;
  perform kebab_private.record_due_reminders_127(viewer);
  select array_agg(n.id) into matching
  from kebab_private.activity_receipts_127 n
  where n.user_id = viewer and n.entry_id = p_entry_id
    and n.fire_at > kebab_private.reminder_activity_cutover_128()
    and date_trunc('milliseconds', n.fire_at) = date_trunc('milliseconds', p_fire_at)
    and date_trunc('milliseconds', n.reminder_created_at) = date_trunc('milliseconds', p_schedule_created_at);
  if cardinality(matching) is distinct from 1 then return null; end if;
  update kebab_private.activity_receipts_127 n set read_at = coalesce(n.read_at, now()) where n.id = matching[1];
  return matching[1];
end;
$$;
revoke all on function public.mark_reminder_activity_read_128(uuid,timestamptz,timestamptz,uuid) from public,anon;
grant execute on function public.mark_reminder_activity_read_128(uuid,timestamptz,timestamptz,uuid) to authenticated;

commit;
