-- Apply after the additive direct-alert migration and Edge deployment.
-- To pause direct delivery, remove its private configuration row and
-- deactivate its recovery job. Older alert and badge schedules are separate.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';

create extension if not exists pg_net with schema extensions;

do $$
begin
  if (select count(*) from vault.secrets where name = 'kebab_notification_dispatch_secret_135') <> 1
     or to_regprocedure('public.notification_take_job_139(uuid)') is null then
    raise exception 'Kebab direct-alert prerequisites unavailable';
  end if;
end $$;

insert into kebab_private.notification_settings_139(singleton, direct_event_url)
values (true, 'https://bjhyaqjimicxtgulvnrl.supabase.co/functions/v1/notification-dispatch/direct-event')
on conflict (singleton) do update set direct_event_url = excluded.direct_event_url;

select cron.schedule('kebab-direct-recovery-139', '* * * * *', $job$
  select kebab_private.materialize_direct_reminders_139();
  select extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '5000');
  with due as materialized (
    select decrypted_secret from vault.decrypted_secrets
    where name = 'kebab_notification_dispatch_secret_135'
      and exists (select 1 from public.notification_pending_jobs_139())
  )
  select response.status from due cross join lateral extensions.http((
    'POST',
    'https://bjhyaqjimicxtgulvnrl.supabase.co/functions/v1/notification-dispatch/direct-recovery',
    array[extensions.http_header('Authorization', 'Bearer ' || due.decrypted_secret)],
    'application/json',
    '{}'
  )::extensions.http_request) response;
$job$);

select jobname, schedule, active from cron.job where jobname = 'kebab-direct-recovery-139';
commit;
