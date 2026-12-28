begin;

create schema if not exists kebab_private;

-- Set this once to a verified X billing-cycle start (UTC) before enabling paid
-- lookups. NULL intentionally pauses enrichment. Month ends clamp in UTC.
create table kebab_private.x_preview_budget (
    singleton boolean primary key check (singleton),
    billing_anchor timestamptz
);
insert into kebab_private.x_preview_budget (singleton) values (true);

create table kebab_private.x_preview_attempt (
    attempt_id uuid primary key,
    user_id uuid references auth.users(id) on delete set null,
    reserved_at timestamptz not null
);

-- A positive result is the number of seconds until all exhausted windows
-- permit another attempt. Zero reserves one outbound request.
create function public.reserve_x_preview(p_user_id uuid, p_attempt_id uuid)
returns integer
language plpgsql volatile security definer
set search_path = ''
set timezone = 'UTC'
as $$
declare
    anchor timestamptz;
    at_time timestamptz;
    day_start timestamptz;
    cycle_start timestamptz;
    months_since_anchor integer;
    retry_at timestamptz;
begin
    -- All workers take the same lock before reading the clock and counts.
    select billing_anchor into strict anchor from kebab_private.x_preview_budget
        where singleton for update;
    at_time := clock_timestamp();
    if anchor is null or anchor > at_time or p_user_id is null or p_attempt_id is null then
        raise exception 'X preview budget unavailable';
    end if;

    if exists (select from kebab_private.x_preview_attempt
               where attempt_id = p_attempt_id and user_id = p_user_id) then
        return 0;
    end if;

    day_start := date_trunc('day', at_time);
    months_since_anchor := (extract(year from at_time) - extract(year from anchor)) * 12
                         + extract(month from at_time) - extract(month from anchor);
    if anchor + make_interval(months => months_since_anchor) > at_time then
        months_since_anchor := months_since_anchor - 1;
    end if;
    cycle_start := anchor + make_interval(months => months_since_anchor);
    delete from kebab_private.x_preview_attempt
        where reserved_at < least(cycle_start, day_start, at_time - interval '1 minute');

    select greatest(
        case when count(*) filter (where user_id = p_user_id and reserved_at > at_time - interval '1 minute') >= 5
             then min(reserved_at) filter (where user_id = p_user_id and reserved_at > at_time - interval '1 minute') + interval '1 minute' end,
        case when count(*) filter (where user_id = p_user_id and reserved_at >= day_start) >= 25
             then day_start + interval '1 day' end,
        case when count(*) filter (where reserved_at >= day_start) >= 250
             then day_start + interval '1 day' end,
        case when count(*) filter (where reserved_at >= cycle_start) >= 2500
             then anchor + make_interval(months => months_since_anchor + 1) end
    ) into retry_at from kebab_private.x_preview_attempt;

    if retry_at is not null then
        return greatest(1, ceil(extract(epoch from retry_at - at_time))::integer);
    end if;
    insert into kebab_private.x_preview_attempt values (p_attempt_id, p_user_id, at_time);
    return 0;
end;
$$;

revoke all on kebab_private.x_preview_budget, kebab_private.x_preview_attempt from public, anon, authenticated;
revoke all on function public.reserve_x_preview(uuid, uuid) from public, anon, authenticated;
grant execute on function public.reserve_x_preview(uuid, uuid) to service_role;
commit;
