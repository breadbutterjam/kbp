-- Run once in the Supabase SQL Editor, after upgrade-places.sql. Adds "ask for more beans".
begin;

alter table public.players add column asked_at timestamptz;

create or replace function public.admin_gift(p_nickname text, p_amount integer) returns void
language plpgsql security definer set search_path = '' as $$
declare pid uuid;
begin
  perform public.require_admin();
  if p_amount is null or p_amount <= 0 then raise exception 'Gift must be more than zero'; end if;
  update public.players set beans = beans + p_amount, asked_at = null where nickname = lower(trim(p_nickname)) returning id into pid;
  if pid is null then raise exception 'No player with that nickname'; end if;
  insert into public.ledger (player_id, amount, reason) values (pid, p_amount, 'gift');
end $$;

-- A player asking the admin for more beans. One open request at a time.
create function public.request_beans() returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.players set asked_at = now() where id = auth.uid() and asked_at is null;
  if not found then raise exception 'You have already asked'; end if;
end $$;

create function public.admin_dismiss_request(p_nickname text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  update public.players set asked_at = null where nickname = lower(trim(p_nickname));
end $$;

revoke execute on function public.request_beans(), public.admin_dismiss_request(text)
  from public, anon, authenticated;
grant execute on function public.request_beans(), public.admin_dismiss_request(text) to authenticated;

commit;
