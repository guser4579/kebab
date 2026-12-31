-- Run after the badge migration and dispatcher deployment. Keep the alert
-- job on its established 15-second schedule and payload.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';

do $$
begin
  if (select count(*) from vault.secrets where name = 'kebab_notification_dispatch_secret_135') <> 1
     or to_regprocedure('public.notification_badge_wakes_137()') is null then
    raise exception 'Kebab badge dispatch prerequisites unavailable';
  end if;

  perform cron.schedule('kebab-notification-badge-137', '* * * * *', $job$
    select extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '12000');
    with due as materialized (
      select decrypted_secret from vault.decrypted_secrets
      where name = 'kebab_notification_dispatch_secret_135'
        and exists (
          select 1 from kebab_private.notification_devices_135
          where badge_binding_137 is not null and updated_at > now() - interval '30 days'
        )
    )
    select response.status
    from due
    cross join lateral extensions.http((
      'POST',
      'https://bjhyaqjimicxtgulvnrl.supabase.co/functions/v1/notification-dispatch/badge',
      array[extensions.http_header('Authorization', 'Bearer ' || due.decrypted_secret)],
      'application/json',
      '{}'
    )::extensions.http_request) response;
  $job$);
end $$;

select jobname, schedule, active from cron.job where jobname = 'kebab-notification-badge-137';
commit;
