begin;

create or replace function public.multiplayer_incoming_access_requests()
returns table(request_id uuid, target_entry_id uuid, requester_name text, created_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select r.id, target.id, nullif(left(btrim(profile.display_name), 80), ''), r.created_at
  from public.multiplayer_access_requests r
  join public.multiplayer_entry_references ref on ref.id = r.reference_id
  join public.entries target on target.id = ref.target_entry_id
  join public.entries source on source.id = ref.source_entry_id
  left join public.profiles profile on profile.id = r.requester_id
  where r.owner_id = auth.uid() and target.user_id = auth.uid()
    and r.expires_at > now() and r.state = 'pending'
    and target.deleted_at is null and target.share_context_id is null
    and source.deleted_at is null and source.share_context_id is not null
    and kebab_private.multiplayer_can_read_entry_as(source.id, r.requester_id)
  order by r.created_at desc, r.id desc
  limit 100;
$$;

create or replace function public.multiplayer_tombstone_author(p_entry_id uuid)
returns text
language sql stable security definer set search_path = ''
as $$
  select nullif(left(btrim(profile.display_name), 80), '')
  from public.entries entry
  join public.profiles profile on profile.id = entry.deleted_by
  where entry.id = p_entry_id and entry.deleted_at is not null
    and entry.share_context_id is not null
    and kebab_private.multiplayer_can_read_entry_as(entry.id, auth.uid());
$$;

create or replace function public.multiplayer_list_media(p_entry_id uuid)
returns table(attachment_id uuid, mime_type text, byte_size bigint)
language sql stable security definer set search_path = ''
as $$
  select attachment.id, attachment.mime_type, attachment.byte_size
  from public.multiplayer_attachments attachment
  join public.entries entry on entry.id = attachment.entry_id
  join public.multiplayer_media_transfers transfer on transfer.attachment_id = attachment.id
  where entry.id = p_entry_id and entry.deleted_at is null
    and attachment.deleted_at is null and transfer.state = 'complete'
    and kebab_private.multiplayer_can_read_entry_as(entry.id, auth.uid())
  order by attachment.created_at, attachment.id;
$$;

create or replace function public.multiplayer_pending_retirement_finalizations()
returns table(user_id uuid)
language sql stable security definer set search_path = ''
as $$
  select retirement.user_id
  from public.multiplayer_account_retirements retirement
  join auth.users account on account.id = retirement.user_id
  where retirement.finalized_at is null and account.deleted_at is not null
  order by retirement.prepared_at, retirement.user_id
  limit 5;
$$;

revoke all on function public.multiplayer_pending_retirement_finalizations()
from public, anon, authenticated;
grant execute on function public.multiplayer_pending_retirement_finalizations() to service_role;

revoke all on function public.multiplayer_incoming_access_requests(),
  public.multiplayer_tombstone_author(uuid),
  public.multiplayer_list_media(uuid)
from public, anon, authenticated;

grant execute on function public.multiplayer_incoming_access_requests(),
  public.multiplayer_tombstone_author(uuid),
  public.multiplayer_list_media(uuid)
to authenticated;

-- The app uses projections and authorization predicates for grants. Raw
-- records would expose other grantees to someone allowed to read one entry.
revoke select on public.multiplayer_entry_grants from authenticated;
revoke execute on function public.multiplayer_revoke_invite(uuid, uuid) from authenticated;

commit;
