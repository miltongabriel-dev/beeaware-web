-- Rename current (bbox-optimised) version to core; wrapper widens window to 365d when the requested window has < 30 rows.
alter function public.nearby_security_events(double precision, double precision, double precision, integer, integer)
  rename to nearby_security_events_core;

create or replace function public.nearby_security_events(
  center_lat double precision,
  center_lng double precision,
  radius_meters double precision,
  max_results integer default 300,
  max_age_days integer default 90)
returns table(id uuid, country_code text, state_code text, city_ibge_code text, source_id uuid, source_record_id text, source_type text, event_category security_event_category, event_type text, event_subtype text, original_category text, occurred_at timestamp with time zone, reported_at timestamp with time zone, published_at timestamp with time zone, location geometry, geo_precision geo_precision, location_confidence numeric, neighborhood text, district text, city text, state text, occurrence_count integer, victim_count integer, severity text, confidence_score numeric, canonical_event_id uuid, raw_payload jsonb, created_at timestamp with time zone, updated_at timestamp with time zone, source_organisation text)
language plpgsql
stable
as $$
declare
  v_n int;
  v_eff int := max_age_days;
begin
  select count(*) into v_n
  from public.nearby_security_events_core(center_lat, center_lng, radius_meters, 30, max_age_days);
  if v_n < 30 and max_age_days < 365 then
    v_eff := 365;
  end if;
  return query
    select * from public.nearby_security_events_core(center_lat, center_lng, radius_meters, max_results, v_eff);
end;
$$;

grant execute on function public.nearby_security_events(double precision, double precision, double precision, integer, integer) to anon, authenticated, service_role;
grant execute on function public.nearby_security_events_core(double precision, double precision, double precision, integer, integer) to anon, authenticated, service_role;
