-- Area choropleths (UK police forces, NI LGDs, PT concelhos, ES municipios,
-- FR departements, DE Bundeslaender) counted the last N months back from
-- now(). Annual sources (PT/ES/FR/DE publish once a year) would drop out of
-- that window and the map would go blank until the next release. Anchor the
-- window on each source's latest month instead, as municipality_crime_summary
-- already does for Brazil.
create or replace function public._area_crime_summary(
  p_area_type text, p_months integer, p_cats text[], p_pubsafety text[])
 returns table(area_id uuid, area_name text, country_code text, geometry geometry,
               violence_count bigint, property_count bigint,
               public_safety_count bigint, total_count bigint)
 language sql
 stable
as $function$
  with rows_t as (
    select r.*
    from public.mv_security_event_monthly r
    join public.geo_areas ga on ga.id = r.geo_area_id
    where ga.area_type = p_area_type::geo_area_type
      and (p_cats is null or r.event_category::text = any (p_cats))
  ),
  latest as (
    select source_id, max(month) as last_month
    from rows_t
    group by source_id
  )
  select
    ga.id, ga.name, ga.country_code, ga.geometry,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'VIOLENCE'), 0)::bigint,
    coalesce(sum(r.cnt) filter (where r.event_category::text = 'PROPERTY'), 0)::bigint,
    coalesce(sum(r.cnt) filter (where r.event_category::text = any (p_pubsafety)), 0)::bigint,
    coalesce(sum(r.cnt), 0)::bigint
  from rows_t r
  join latest l on l.source_id is not distinct from r.source_id
  join public.geo_areas ga on ga.id = r.geo_area_id
  where r.month > l.last_month - (p_months || ' months')::interval
  group by ga.id;
$function$;
