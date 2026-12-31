-- Preserve the approved 45-second grouping window. Run the existing due
-- check every five seconds so less time is spent waiting after it closes.
begin;
do $$
declare job bigint;
begin
  select jobid into job from cron.job
  where jobname = 'kebab-notification-dispatch-135' and active;
  if job is null then
    raise exception 'Active Kebab notification dispatch is unavailable';
  end if;
  perform cron.alter_job(job, schedule := '5 seconds');
end $$;

select jobname, schedule, active from cron.job
where jobname in ('kebab-notification-dispatch-135', 'kebab-notification-badge-137') order by jobname;
commit;
