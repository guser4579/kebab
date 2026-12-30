begin;

-- This function also runs from the identity wrapper under its definer role.
-- Check the original authenticated caller before ordering or limiting rows.
create or replace function public.multiplayer_activity_inbox()
returns table(id uuid, kind text, entry_id uuid, created_at timestamptz, read_at timestamptz)
language sql stable security invoker set search_path = '' as $$
  select n.id, a.kind,
    case when public.multiplayer_can_read_entry(a.entry_id) then a.entry_id end,
    n.created_at, n.read_at
  from public.multiplayer_notifications n
  join public.multiplayer_activity_events a on a.id = n.event_id
  where n.user_id = (select auth.uid())
    and public.multiplayer_is_active_member(a.context_id)
  order by n.created_at desc, n.id desc
  limit 100;
$$;

-- Past content/activity hints are also sensitive after access ends. A
-- membership invalidation may still tell a former viewer to discard a cache.
alter policy multiplayer_realtime_signal_select on public.multiplayer_realtime_signals
using (
  user_id = (select auth.uid()) and expires_at > now()
  and (kind = 'membership_changed' or public.multiplayer_is_active_member(context_id))
);

create or replace function kebab_private.multiplayer_signal_membership()
returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_context uuid;
  v_member uuid;
  v_lost_access boolean := false;
begin
  if tg_op = 'DELETE' then
    v_context := old.context_id;
    v_member := old.user_id;
    v_lost_access := old.state = 'active';
  else
    v_context := new.context_id;
    v_member := new.user_id;
    if tg_op = 'UPDATE' then
      v_lost_access := old.state = 'active' and new.state <> 'active';
    end if;
  end if;

  insert into public.multiplayer_realtime_signals(user_id, context_id, kind, subject_id)
  select target.user_id, c.id, 'membership_changed',
    case when v_lost_access and target.user_id = v_member then c.root_entry_id end
  from public.multiplayer_share_contexts c
  cross join lateral (
    select m.user_id from public.multiplayer_share_members m
    where m.context_id = c.id and m.state = 'active'
    union select v_member
  ) target
  join auth.users u on u.id = target.user_id and u.deleted_at is null
  where c.id = v_context;

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

commit;
