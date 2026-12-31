-- Stage for Kebab after the 135 migration and dispatcher secret are
-- present. Keep the job inactive until the physical delivery pilot passes.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '30s';

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists http with schema extensions;

do $$
declare
  job bigint;
begin
  if (select count(*) from vault.secrets where name = 'kebab_notification_dispatch_secret_135') <> 1 then
    raise exception 'Missing or ambiguous Kebab dispatcher credential';
  end if;

  select jobid into job from cron.job where jobname = 'kebab-notification-dispatch-135';
  if job is null then
    job := cron.schedule('kebab-notification-dispatch-135', '15 seconds', $job$
      delete from kebab_private.notification_groups_135 where id in (
        select id from kebab_private.notification_groups_135
        where expires_at <= now() order by expires_at limit 500
      );

      select extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS', '12000');

      -- Use a bounded database-to-worker call so the dispatcher credential
      -- is never persisted in an HTTP request queue.
      with due as materialized (
        select decrypted_secret from vault.decrypted_secrets
        where name = 'kebab_notification_dispatch_secret_135'
          and exists (
            select 1 from kebab_private.notification_groups_135
            where closes_at <= now() and expires_at > now() and dispatched_at is null
          )
      )
      select response.status
      from due
      cross join lateral extensions.http((
        'POST',
        'https://bjhyaqjimicxtgulvnrl.supabase.co/functions/v1/notification-dispatch',
        array[extensions.http_header('Authorization', 'Bearer ' || due.decrypted_secret)],
        'application/json',
        '{}'
      )::extensions.http_request) response;
    $job$);
    perform cron.alter_job(job, active := false);
  end if;
end $$;

select jobname, schedule, active
from cron.job
where jobname = 'kebab-notification-dispatch-135';
commit;
