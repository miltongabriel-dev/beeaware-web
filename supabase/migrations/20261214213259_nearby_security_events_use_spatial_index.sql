alter function public.nearby_security_events(double precision, double precision, double precision, integer, integer)
  rename to nearby_security_events_legacy;

create or replace function public.nearby_security_events(
  center_lat double precision,
  center_lng double precision,
  radius_meters double precision,
  max_results integer default 300,
  max_age_days integer default 90
)
returns table(
  id uuid, country_code text, state_code text, city_ibge_code text, source_id uuid,
  source_record_id text, source_type text, event_category security_event_category,
  event_type text, event_subtype text, original_category text,
  occurred_at timestamp with time zone, reported_at timestamp with time zone,
  published_at timestamp with time zone, location geometry, geo_precision geo_precision,
  location_confidence numeric, neighborhood text, district text, city text, state text,
  occurrence_count integer, victim_count integer, severity text, confidence_score numeric,
  canonical_event_id uuid, raw_payload jsonb, created_at timestamp with time zone,
  updated_at timestamp with time zone, source_organisation text
)
language sql stable
as $$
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
  order by se.location::geography <-> st_setsrid(st_makepoint(center_lng, center_lat), 4326)::geography
  limit max_results;
$$;
