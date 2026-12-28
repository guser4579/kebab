begin;

-- Keep delivery receipts separate from the existing recipient-bound link.
-- Neither the raw token nor the email address is copied into this table.
create table if not exists kebab_private.multiplayer_email_deliveries (
  link_id uuid primary key references public.multiplayer_onboarding_links(id) on delete cascade,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
alter table kebab_private.multiplayer_email_deliveries enable row level security;
revoke all on kebab_private.multiplayer_email_deliveries from public, anon, authenticated;

create or replace function public.multiplayer_prepare_email_share(
  p_entry_id uuid, p_email text, p_opaque_token text, p_mutation_id uuid
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_share jsonb;
  v_link uuid;
  v_delivery kebab_private.multiplayer_email_deliveries%rowtype;
begin
  v_share := public.multiplayer_share_with_email(p_entry_id, p_email, p_opaque_token, p_mutation_id);
  if v_share->>'outcome' = 'shared' then return null; end if;

  select link.id into v_link from public.multiplayer_onboarding_links link
  where link.context_id = (v_share->>'context_id')::uuid
    and link.recipient_email = lower(btrim(p_email))
    and link.token_hash = extensions.digest(convert_to(p_opaque_token, 'UTF8'), 'sha256');
  if not found then raise exception 'Share unavailable' using errcode = '42501'; end if;

  insert into kebab_private.multiplayer_email_deliveries(link_id) values (v_link)
  on conflict (link_id) do nothing;
  select * into strict v_delivery from kebab_private.multiplayer_email_deliveries where link_id = v_link;
  if v_delivery.sent_at is not null then return null; end if;

  -- Stay within the mail provider's idempotency window after any ambiguous
  -- response. A superseded, expired or already claimed token cannot send.
  if v_delivery.created_at < now() - interval '20 hours' or not exists (
    select 1 from public.multiplayer_onboarding_links link
    join public.multiplayer_share_contexts context on context.id = link.context_id
    where link.id = v_link and link.revoked_at is null and link.claimed_by is null
      and link.expires_at > now() and context.state = 'active'
      and context.created_by = auth.uid()
  ) then
    raise exception 'Share unavailable' using errcode = '42501';
  end if;
  return v_link;
end;
$$;

create or replace function public.multiplayer_record_email_share_sent(p_link_id uuid)
returns boolean language sql security definer set search_path = '' as $$
  with marked as (
    update kebab_private.multiplayer_email_deliveries
    set sent_at = coalesce(sent_at, now()) where link_id = p_link_id returning link_id
  ) select exists (select 1 from marked);
$$;

revoke all on function public.multiplayer_prepare_email_share(uuid,text,text,uuid) from public, anon;
grant execute on function public.multiplayer_prepare_email_share(uuid,text,text,uuid) to authenticated;
revoke all on function public.multiplayer_record_email_share_sent(uuid) from public, anon, authenticated;
grant execute on function public.multiplayer_record_email_share_sent(uuid) to service_role;

commit;
