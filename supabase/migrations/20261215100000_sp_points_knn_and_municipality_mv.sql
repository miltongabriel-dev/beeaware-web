-- SSP-SP per-occurrence pins (tools/sp_ssp_points/import_sp_points.py) add
-- ~120k pinned rows, ~60k of them within 15 km of central São Paulo. Two
-- read paths would have scaled with that:

-- 1) Pins for the map viewport ordered every candidate by geography
--    distance and sorted them (a bitmap scan of all rows in the envelope
--    for the last N days). Ordering by the geometry KNN operator lets the
--    gist index return nearest-first and stop at max_results. The planar
--    degree distance only orders the candidates; the radius filter is
--    still the exact geography st_dwithin.
create or replace function public.nearby_security_events_core(
  center_lat double precision,
  center_lng double precision,
  radius_meters double precision,
  max_results integer default 300,
  max_age_days integer default 90
)
returns table(
  id uuid, country_code text, state_code text, city_ibge_code text, source_id uuid,
  source_record_id text, source_type text, event_category security_event_category,
  event_type text, event_subtype text, original_category text, occurred_at timestamptz,
  reported_at timestamptz, published_at timestamptz, location geometry,
  geo_precision geo_precision, location_confidence numeric, neighborhood text,
  district text, city text, state text, occurrence_count integer, victim_count integer,
  severity text, confidence_score numeric, canonical_event_id uuid, raw_payload jsonb,
  created_at timestamptz, updated_at timestamptz, source_organisation text
)
language sql
stable
as $function$
  select
    se.id, se.country_code, se.state_code, se.city_ibge_code, se.source_id,
    se.source_record_id, se.source_type, se.event_category, se.event_type,
    se.event_subtype, se.original_category, se.occurred_at, se.reported_at,
    se.published_at, se.location, se.geo_precision, se.location_confidence,
    se.neighborhood, se.district, se.city, se.state, se.occurrence_count,
    se.victim_count, se.severity, se.confidence_score, se.canonical_event_id,
    se.raw_payload, se.created_at, se.updated_at,
    ss.organisation as source_organisation
  from security_events se
  left join security_sources ss on ss.id = se.source_id
  where se.location is not null
    and se.geo_precision in ('EXACT', 'STREET')
    and se.occurred_at >= (now() - (max_age_days || ' days')::interval)
    and se.location && st_makeenvelope(
          center_lng - radius_meters / (111320.0 * greatest(cos(radians(center_lat)), 0.01)),
          center_lat - radius_meters / 111320.0,
          center_lng + radius_meters / (111320.0 * greatest(cos(radians(center_lat)), 0.01)),
          center_lat + radius_meters / 111320.0,
          4326)
    and st_dwithin(
      se.location::geography,
      st_setsrid(st_makepoint(center_lng, center_lat), 4326)::geography,
      radius_meters
    )
  order by se.location <-> st_setsrid(st_makepoint(center_lng, center_lat), 4326)
  limit max_results;
$function$;

-- 2) The Brazil municipality choropleth was the one summary still joining
--    raw security_events (and grouping by geometry); the others already
--    read mv_security_event_monthly. Same output, aggregated from the MV
--    first, then joined to the polygons. Month granularity, like the rest.
create or replace function public.municipality_crime_summary(months_back integer default 3)
returns table(
  city_ibge_code text, city_name text, state_code text, geometry geometry,
  violence_count bigint, property_count bigint, public_safety_count bigint, total_count bigint
)
language sql
stable
as $function$
  with r as (
    select
      m.city_ibge_code,
      m.country_code,
      coalesce(sum(m.cnt) filter (where m.event_category = 'VIOLENCE'), 0)::bigint as violence_count,
      coalesce(sum(m.cnt) filter (where m.event_category = 'PROPERTY'), 0)::bigint as property_count,
      coalesce(sum(m.cnt) filter (where m.event_category = 'PUBLIC_SAFETY'), 0)::bigint as public_safety_count,
      coalesce(sum(m.cnt), 0)::bigint as total_count
    from public.mv_security_event_monthly m
    where m.event_category in ('VIOLENCE', 'PROPERTY', 'PUBLIC_SAFETY')
      and m.month >= date_trunc('month', now() - (months_back || ' months')::interval)
      and m.city_ibge_code is not null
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
