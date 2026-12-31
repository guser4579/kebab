begin;
set local lock_timeout = '5s';

-- Keep claiming one-use and separate. The last request before presentation
-- checks the exact receipt and loads authorized context in one snapshot.
create or replace function public.notification_presentation_138(p_receipt uuid)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'receipt', to_jsonb(receipt),
    'entries', case when parent.id is null then jsonb_build_array(to_jsonb(subject))
                else jsonb_build_array(to_jsonb(subject), to_jsonb(parent)) end
  )
  from public.notification_resolve_receipt_135(p_receipt) receipt
  join public.multiplayer_entries_102 subject on subject.id = receipt.entry_id
  left join public.multiplayer_entries_102 parent on parent.id = subject.parent_id
  where receipt.read_at is null and receipt.dismissed_at is null
    and (receipt.snoozed_until is null or receipt.snoozed_until <= now());
$$;

revoke all on function public.notification_presentation_138(uuid) from public, anon;
grant execute on function public.notification_presentation_138(uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
