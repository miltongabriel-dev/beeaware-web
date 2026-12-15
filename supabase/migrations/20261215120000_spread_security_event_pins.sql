-- Spread map pins over the whole radius instead of the 300 nearest.
-- SSP-SP's per-occurrence pins are so dense that the 300 nearest all
-- landed within ~300m of the viewport centre, stacked on ~17 points.

create or replace function public.nearby_security_events_core(center_lat double precision, center_lng double precision, radius_meters double precision, max_results integer default 300, max_age_days integer default 90)
 returns table(id uuid, country_code text, state_code text, city_ibge_code text, source_id uuid, source_record_id text, source_type text, event_category security_event_category, event_type text, event_subtype text, original_category text, occurred_at timestamp with time zone, reported_at timestamp with time zone, published_at timestamp with time zone, location geometry, geo_precision geo_precision, location_confidence numeric, neighborhood text, district text, city text, state text, occurrence_count integer, victim_count integer, severity text, confidence_score numeric, canonical_event_id uuid, raw_payload jsonb, created_at timestamp with time zone, updated_at timestamp with time zone, source_organisation text)
 language sql
 stable
as $function$
  -- One pin per distinct point (the most recent event there, with
  -- occurrence_count summed over every event at that point), spread over
  -- the whole radius: the area is cut into a 20x20 grid and pins are
  -- taken one per grid cell first (nearest cells first), then a second
  -- per cell, and so on. Where an area has max_results points or fewer,
  -- every point is returned, as the plain nearest-first query did; the
  -- spreading only matters where data is denser than max_results (e.g.
  -- SSP-SP's per-occurrence pins, which otherwise all landed within
  -- ~300m of the viewport centre). The selection runs on narrow columns
  -- only; the full rows are fetched for the chosen ids at the end.
  with params as (
    select st_setsrid(st_makepoint(center_lng, center_lat), 4326) as center,
           radius_meters / (111320.0 * greatest(cos(radians(center_lat)), 0.01)) as dlng,
           radius_meters / 111320.0 as dlat
  ),
  hits as (
    select se.id, se.location, se.occurred_at, se.occurrence_count
    from security_events se, params p
    where se.location is not null
      and se.geo_precision in ('EXACT', 'STREET')
      and se.occurred_at >= (now() - (max_age_days || ' days')::interval)
      and se.location && st_makeenvelope(
            center_lng - p.dlng, center_lat - p.dlat,
            center_lng + p.dlng, center_lat + p.dlat, 4326)
      and st_dwithin(se.location::geography, p.center::geography, radius_meters)
  ),
  points as (
    select distinct on (h.location)
           h.id, h.location, h.occurred_at,
           sum(h.occurrence_count) over (partition by h.location) as point_total
    from hits h
    order by h.location, h.occurred_at desc, h.id
  ),
  ranked as (
    select pt.id, pt.point_total,
           pt.location <-> p.center as dist,
           row_number() over (
             partition by floor((st_x(pt.location) - center_lng + p.dlng) / (p.dlng / 10.0)),
                          floor((st_y(pt.location) - center_lat + p.dlat) / (p.dlat / 10.0))
             order by pt.occurred_at desc, pt.location <-> p.center) as rn_cell
    from points pt, params p
  ),
  chosen as (
    select r.id, r.point_total, r.rn_cell, r.dist
    from ranked r
    order by r.rn_cell, r.dist
    limit max_results
  )
  select
    se.id, se.country_code, se.state_code, se.city_ibge_code, se.source_id,
    se.source_record_id, se.source_type, se.event_category, se.event_type,
    se.event_subtype, se.original_category, se.occurred_at, se.reported_at,
    se.published_at, se.location, se.geo_precision, se.location_confidence,
    se.neighborhood, se.district, se.city, se.state,
    coalesce(c.point_total, se.occurrence_count)::integer as occurrence_count,
    se.victim_count, se.severity, se.confidence_score, se.canonical_event_id,
    se.raw_payload, se.created_at, se.updated_at,
    ss.organisation as source_organisation
  from chosen c
  join security_events se on se.id = c.id
  left join security_sources ss on ss.id = se.source_id
  order by c.rn_cell, c.dist;
$function$;

-- The fallback check only needs to know whether at least 30 recent pins
-- exist; running the full (spreading) core for it would scan the whole
-- radius twice, so it uses a plain limited scan instead.
create or replace function public.nearby_security_events(center_lat double precision, center_lng double precision, radius_meters double precision, max_results integer default 300, max_age_days integer default 90)
 returns table(id uuid, country_code text, state_code text, city_ibge_code text, source_id uuid, source_record_id text, source_type text, event_category security_event_category, event_type text, event_subtype text, original_category text, occurred_at timestamp with time zone, reported_at timestamp with time zone, published_at timestamp with time zone, location geometry, geo_precision geo_precision, location_confidence numeric, neighborhood text, district text, city text, state text, occurrence_count integer, victim_count integer, severity text, confidence_score numeric, canonical_event_id uuid, raw_payload jsonb, created_at timestamp with time zone, updated_at timestamp with time zone, source_organisation text)
 language plpgsql
 stable
as $function$
declare
  v_n int;
  v_eff int := max_age_days;
begin
  select count(*) into v_n
  from (
    select 1
    from security_events se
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
            radius_meters)
    limit 30
  ) s;
  if v_n < 30 and max_age_days < 365 then
    v_eff := 365;
  end if;
  return query
    select * from public.nearby_security_events_core(center_lat, center_lng, radius_meters, max_results, v_eff);
end;
$function$;
