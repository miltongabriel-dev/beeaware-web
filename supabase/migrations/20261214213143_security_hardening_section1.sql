drop policy if exists "Permitir leitura pública" on public.incidents;
drop policy if exists block_anon_deletes on public.incidents;
drop policy if exists public_block_delete on public.incidents;
drop policy if exists block_anon_updates on public.incidents;
drop policy if exists public_block_update on public.incidents;

alter view public.incidents_public set (security_invoker = true);
revoke insert, update, delete, truncate, references, trigger on public.incidents_public from anon, authenticated;

revoke insert, update, delete, truncate, references, trigger on public.security_events, public.geo_areas, public.travel_advisories, public.security_sources from anon, authenticated;
revoke all on public.raw_events from anon, authenticated;
revoke update, delete, truncate, references, trigger on public.incidents from anon, authenticated;

revoke execute on function public.update_user_token_balance() from public, anon, authenticated;

create or replace function public.grant_onboarding_bonus(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is distinct from p_user and coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'not allowed';
  end if;

  update public.user_tokens
     set balance = balance + 100,
         onboarding_bonus_granted = true,
         updated_at = now()
   where user_id = p_user
     and onboarding_bonus_granted = false;

  insert into public.user_tokens (user_id, balance, onboarding_bonus_granted)
  select p_user, 100, true
  where not exists (select 1 from public.user_tokens where user_id = p_user);
end;
$$;
revoke execute on function public.grant_onboarding_bonus(uuid) from public, anon;
grant execute on function public.grant_onboarding_bonus(uuid) to authenticated, service_role;
