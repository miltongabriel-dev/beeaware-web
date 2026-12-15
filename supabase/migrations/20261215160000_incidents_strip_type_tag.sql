-- Some incident descriptions arrive with the reporter pipeline's internal
-- type tag in front ("[Commercial building fire] Incêndio atinge ..."),
-- which the app shows as-is in lists and sheets. Strip a leading
-- "[...]" tag on every insert/update, whoever writes the row, and clean
-- the rows already stored.
create or replace function public.incidents_strip_type_tag()
 returns trigger
 language plpgsql
as $function$
begin
  if new.description is not null then
    new.description := regexp_replace(new.description, '^\s*\[[^\]\n]{1,80}\]\s*', '');
  end if;
  return new;
end;
$function$;

drop trigger if exists incidents_strip_type_tag on public.incidents;
create trigger incidents_strip_type_tag
  before insert or update of description on public.incidents
  for each row execute function public.incidents_strip_type_tag();

update public.incidents
   set description = regexp_replace(description, '^\s*\[[^\]\n]{1,80}\]\s*', '')
 where description ~ '^\s*\[[^\]\n]{1,80}\]';
