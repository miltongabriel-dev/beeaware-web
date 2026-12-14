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
  where ga.area_type = p_area_type::geo_area_type
    and (p_cats is null or r.event_category::text = any (p_cats))
    and r.month >= date_trunc('month', now() - (p_months || ' months')::interval)
  group by ga.id;
$$;
