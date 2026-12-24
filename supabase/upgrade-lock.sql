-- Run once in the Supabase SQL Editor, after upgrade-beans.sql. Adds "Lock now".
begin;

-- Lock a game by hand, ahead of its set time. There is no unlock.
create function public.admin_lock_game(p_game bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  -- a few seconds back, so a phone with a slightly slow clock shows it locked too
  update public.games set locks_at = now() - interval '5 seconds' where id = p_game and locks_at > now();
  if not found then raise exception 'Already locked or not found'; end if;
end $$;

revoke execute on function public.admin_lock_game(bigint) from public, anon, authenticated;
grant execute on function public.admin_lock_game(bigint) to authenticated;

commit;
