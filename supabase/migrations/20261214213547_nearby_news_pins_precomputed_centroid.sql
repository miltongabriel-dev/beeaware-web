alter table public.geo_areas add column if not exists centroid geometry;
update public.geo_areas set centroid = st_centroid(geometry) where geometry is not null and centroid is null;

alter function public.nearby_news_pins(double precision, double precision, double precision, integer, integer)
  rename to nearby_news_pins_legacy;

create or replace function public.nearby_news_pins(
  center_lat double precision,
  center_lng double precision,
  radius_meters double precision,
  max_results integer default 200,
  max_age_days integer default 60
)
returns table(
  id uuid, country_code text, state_code text, city text, state text,
  event_category security_event_category, event_type text, original_category text,
  severity text, occurred_at timestamp with time zone, title text, subtitle text,
  article_url text, source_organisation text, lat double precision, lng double precision
)
language sql stable
as $$
  select
    se.id, se.country_code, se.state_code, se.city, se.state,
    se.event_category, se.event_type, se.original_category, se.severity, se.occurred_at,
    se.raw_payload ->> 'title' as title,
    se.raw_payload ->> 'subtitle' as subtitle,
    se.raw_payload ->> 'link' as article_url,
    ss.organisation as source_organisation,
    coalesce(st_y(se.location), st_y(coalesce(ga.centroid, st_centroid(ga.geometry)))) as lat,
    coalesce(st_x(se.location), st_x(coalesce(ga.centroid, st_centroid(ga.geometry)))) as lng
  from security_events se
  left join geo_areas ga
    on se.location is null
   and (
        (ga.area_type = 'MUNICIPALITY' and ga.country_code = se.country_code
          and ga.city_ibge_code = se.city_ibge_code)
        or (se.geo_area_id is not null and ga.id = se.geo_area_id)
       )
  left join security_sources ss on ss.id = se.source_id
  where se.source_type = 'news'
    and (
      se.location is not null
      or (se.geo_precision = 'MUNICIPALITY' and se.city_ibge_code is not null)
      or se.geo_area_id is not null
    )
    and se.occurred_at >= (now() - (max_age_days || ' days')::interval)
    and st_dwithin(
      coalesce(se.location, ga.centroid, st_centroid(ga.geometry))::geography,
      st_setsrid(st_makepoint(center_lng, center_lat), 4326)::geography,
      radius_meters
    )
  order by coalesce(se.location, ga.centroid, st_centroid(ga.geometry))::geography
    <-> st_setsrid(st_makepoint(center_lng, center_lat), 4326)::geography
  limit max_results;
$$;
