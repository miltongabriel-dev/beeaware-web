create materialized view public.mv_security_event_monthly as
select
  se.geo_area_id,
  se.city_ibge_code,
  se.country_code,
  date_trunc('month', se.occurred_at) as month,
  se.event_category,
  sum(se.occurrence_count)::bigint as cnt
from public.security_events se
group by 1, 2, 3, 4, 5;

create index mv_sem_area_month_idx on public.mv_security_event_monthly (geo_area_id, month);
create index mv_sem_city_month_idx on public.mv_security_event_monthly (country_code, city_ibge_code, month);

revoke all on public.mv_security_event_monthly from public, anon, authenticated;
grant select on public.mv_security_event_monthly to anon, authenticated, service_role;
analyze public.mv_security_event_monthly;

alter function public.municipality_crime_summary(integer)    rename to municipality_crime_summary_legacy;
alter function public.concelho_crime_summary(integer)        rename to concelho_crime_summary_legacy;
alter function public.police_force_crime_summary(integer)    rename to police_force_crime_summary_legacy;
alter function public.lgd_crime_summary(integer)             rename to lgd_crime_summary_legacy;
alter function public.bundesland_de_crime_summary(integer)   rename to bundesland_de_crime_summary_legacy;
alter function public.departement_fr_crime_summary(integer)  rename to departement_fr_crime_summary_legacy;
alter function public.municipio_es_crime_summary(integer)    rename to municipio_es_crime_summary_legacy;

create or replace function public._area_crime_summary(
  p_area_type text, p_months integer, p_cats text[], p_pubsafety text[]
)
returns table(
  area_id uuid, area_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint
)
language sql stable
as $$
  select
    ga.id, ga.name, ga.country_code, ga.geometry,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'VIOLENCE'), 0)::bigint,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'PROPERTY'), 0)::bigint,
    coalesce(sum(r.cnt) filter (where r.event_category::text = any (p_pubsafety)), 0)::bigint,
    coalesce(sum(r.cnt), 0)::bigint
  from public.geo_areas ga
  join public.mv_security_event_monthly r on r.geo_area_id = ga.id
  where ga.area_type::text = p_area_type
    and (p_cats is null or r.event_category::text = any (p_cats))
    and r.month >= date_trunc('month', now() - (p_months || ' months')::interval)
  group by ga.id;
$$;

create or replace function public.concelho_crime_summary(months_back integer default 24)
returns table(concelho_id uuid, concelho_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select * from public._area_crime_summary('CONCELHO', months_back,
    array['VIOLENCE','PROPERTY','PUBLIC_SAFETY','ROAD_SAFETY'], array['PUBLIC_SAFETY','ROAD_SAFETY']);
$$;

create or replace function public.police_force_crime_summary(months_back integer default 6)
returns table(force_area_id uuid, force_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select * from public._area_crime_summary('POLICE_FORCE', months_back,
    array['VIOLENCE','PROPERTY','PUBLIC_SAFETY'], array['PUBLIC_SAFETY']);
$$;

create or replace function public.lgd_crime_summary(months_back integer default 6)
returns table(lgd_id uuid, lgd_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select * from public._area_crime_summary('LGD', months_back, null, array['PUBLIC_SAFETY']);
$$;

create or replace function public.bundesland_de_crime_summary(months_back integer default 24)
returns table(bundesland_id uuid, bundesland_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select * from public._area_crime_summary('BUNDESLAND', months_back,
    array['VIOLENCE','PROPERTY','PUBLIC_SAFETY','COMMUNITY'], array['PUBLIC_SAFETY','COMMUNITY']);
$$;

create or replace function public.departement_fr_crime_summary(months_back integer default 24)
returns table(departement_id uuid, departement_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select * from public._area_crime_summary('DEPARTEMENT', months_back,
    array['VIOLENCE','PROPERTY','PUBLIC_SAFETY','COMMUNITY'], array['PUBLIC_SAFETY','COMMUNITY']);
$$;

create or replace function public.municipio_es_crime_summary(months_back integer default 24)
returns table(municipio_id uuid, municipio_name text, country_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select * from public._area_crime_summary('MUNICIPIO', months_back,
    array['VIOLENCE','PROPERTY','PUBLIC_SAFETY','COMMUNITY'], array['PUBLIC_SAFETY','COMMUNITY']);
$$;

-- NOTE: municipality_crime_summary was rewritten here too, then reverted in
-- 20261214213407 (the rewrite was slower and counted whole months).
create or replace function public.municipality_crime_summary(months_back integer default 3)
returns table(city_ibge_code text, city_name text, state_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint)
language sql stable as $$
  select
    ga.city_ibge_code, ga.name, ga.state_code, ga.geometry,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'VIOLENCE'), 0)::bigint,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'PROPERTY'), 0)::bigint,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'PUBLIC_SAFETY'), 0)::bigint,
    coalesce(sum(r.cnt), 0)::bigint
  from public.geo_areas ga
  join public.mv_security_event_monthly r
    on r.city_ibge_code = ga.city_ibge_code and r.country_code = ga.country_code
  where ga.area_type::text = 'MUNICIPALITY'
    and ga.geometry is not null
    and r.event_category::text in ('VIOLENCE','PROPERTY','PUBLIC_SAFETY')
    and r.month >= date_trunc('month', now() - (months_back || ' months')::interval)
  group by ga.id;
$$;

select cron.schedule(
  'refresh-mv-security-event-monthly',
  '40 */6 * * *',
  $job$refresh materialized view public.mv_security_event_monthly$job$
);
