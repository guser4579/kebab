begin;

-- Keep activation server-side and private. Hosted Postgres restricts
-- custom configuration parameters for managed roles.
create table if not exists kebab_private.notification_settings_139 (
  singleton boolean primary key default true check (singleton),
  direct_event_url text not null
);
alter table kebab_private.notification_settings_139 enable row level security;
revoke all on kebab_private.notification_settings_139 from public, anon, authenticated;

create or replace function kebab_private.queue_direct_job_139()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  job uuid;
  endpoint text;
begin
  if not exists (select 1 from kebab_private.notification_devices_135 d
    where d.user_id = new.user_id and d.direct_binding_139 is not null
      and d.updated_at > new.closes_at - interval '30 days') then return null; end if;

  insert into kebab_private.notification_jobs_139(group_id) values (new.id)
    on conflict (group_id) do nothing returning id into job;
  if job is null then return null; end if;
  select direct_event_url into endpoint from kebab_private.notification_settings_139 where singleton;
  if endpoint is null then return null; end if;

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

commit;
