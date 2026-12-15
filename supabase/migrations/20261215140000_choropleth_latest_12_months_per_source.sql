-- Brazil's coloured areas showed only the last 3 calendar months, so every
-- state whose police publishes with a lag (MG and RS stop at July 2026, DF,
-- MS, AL, MT, RR, ES earlier) vanished from the map. Each source now counts
-- its own latest 12 published months instead, and the monthly retention
-- job keeps each source's latest 12 months rather than deleting everything
-- older than 12 months from today (which also wiped yearly sources such as
-- the PR deaths report within weeks of importing them).

-- 1. Monthly totals also keep the source, so each source can be windowed
--    from its own latest month.
drop materialized view if exists public.mv_security_event_monthly;
create materialized view public.mv_security_event_monthly as
  select se.source_id,
         se.geo_area_id,
         se.city_ibge_code,
         se.country_code,
         date_trunc('month', se.occurred_at) as month,
         se.event_category,
         sum(se.occurrence_count) as cnt
  from public.security_events se
  group by se.source_id, se.geo_area_id, se.city_ibge_code, se.country_code,
           date_trunc('month', se.occurred_at), se.event_category;

create index mv_sem_area_month_idx on public.mv_security_event_monthly (geo_area_id, month);
create index mv_sem_city_month_idx on public.mv_security_event_monthly (country_code, city_ibge_code, month);
create index mv_sem_source_month_idx on public.mv_security_event_monthly (source_id, month);
grant select on public.mv_security_event_monthly to anon, authenticated;
grant all on public.mv_security_event_monthly to service_role;

-- 2. Brazil's municipality choropleth: per source, the 12 months up to that
--    source's latest month (months_back still widens it, never narrows it,
--    so the app's existing months_back=3 call gets the 12-month window).
create or replace function public.municipality_crime_summary(months_back integer default 3)
 returns table(city_ibge_code text, city_name text, state_code text, geometry geometry, violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
 language sql
 stable
as $function$
  with latest as (
    select m.source_id, max(m.month) as last_month
    from public.mv_security_event_monthly m
    where m.city_ibge_code is not null
    group by m.source_id
  ),
  r as (
    select
      m.city_ibge_code,
      m.country_code,
      coalesce(sum(m.cnt) filter (where m.event_category = 'VIOLENCE'), 0)::bigint as violence_count,
      coalesce(sum(m.cnt) filter (where m.event_category = 'PROPERTY'), 0)::bigint as property_count,
      coalesce(sum(m.cnt) filter (where m.event_category = 'PUBLIC_SAFETY'), 0)::bigint as public_safety_count,
      coalesce(sum(m.cnt), 0)::bigint as total_count
    from public.mv_security_event_monthly m
    join latest l on l.source_id is not distinct from m.source_id
    where m.event_category in ('VIOLENCE', 'PROPERTY', 'PUBLIC_SAFETY')
      and m.city_ibge_code is not null
      and m.month > l.last_month - (greatest(months_back, 12) || ' months')::interval
    group by m.city_ibge_code, m.country_code
  )
  select ga.city_ibge_code, ga.name, ga.state_code, ga.geometry,
         r.violence_count, r.property_count, r.public_safety_count, r.total_count
  from r
  join public.geo_areas ga
    on ga.city_ibge_code = r.city_ibge_code
   and ga.country_code = r.country_code
  where ga.area_type = 'MUNICIPALITY'
    and ga.geometry is not null;
$function$;

-- 3. Retention: keep each source's latest 12 months (anchored on its latest
--    month in the monthly totals), instead of the last 12 months from today.
create or replace function public.prune_security_events()
 returns bigint
 language plpgsql
as $function$
declare
  v_deleted bigint;
begin
  refresh materialized view public.mv_security_event_monthly;
  with latest as (
    select source_id, max(month) + interval '1 month' as end_month
    from public.mv_security_event_monthly
    group by source_id
  )
  delete from public.security_events se
  using latest l
  where l.source_id is not distinct from se.source_id
    and se.occurred_at < l.end_month - interval '12 months';
  get diagnostics v_deleted = row_count;
  refresh materialized view public.mv_security_event_monthly;
  return v_deleted;
end;
$function$;

-- Deletes data: never callable through the public API.
revoke all on function public.prune_security_events() from public, anon, authenticated;

select cron.alter_job(
  (select jobid from cron.job where jobname = 'security-events-retention-cleanup'),
  command := 'select public.prune_security_events();'
);
